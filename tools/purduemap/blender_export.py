"""Blender side of the PurdueMap building exporter (run by tools/purduemap/export.py).

	blender --background --factory-startup --python blender_export.py -- JOB.json

JOB.json holds {"out_dir": ..., "budget": 40000, "keep_site": false, "roads": [[[x, y,
half_width], ...], ...] (every raced course's closed route in campus metres),
"road_reach_m": ..., "buildings": [{"id", "blend", "collection", "placement_xy" (or null
for campus-frame massing assets), "drop_objects" (object name prefixes to leave out)},
...]}. Every path is in the form this Blender understands (Windows paths for blender.exe).

For each building the library is opened read-only (never saved) and reduced to one
exterior-only mesh:
  1. Keep render-visible geometry of the Asset_<id> collection; drop lights, text,
     helpers, objects or collections named as interior (Int_, *_Int, Interior...)
     and objects matching the job's drop_objects prefixes.
  2. Merge everything into one mesh in metres and drop ground-level slabs (loose
     parts lower than 50 cm, such as entrance landings, paths and low steps) that
     reach out beyond the walls, columns and canopies standing on the ground and
     come within road_reach_m of a road's edge, where they could lie on the road,
     z-fight with it or bump karts; whatever stood on such a slab is extended down
     into the ground. Slabs away from every road stay. Then weld coincident vertices.
  3. Ray-cast visibility: a face survives only if a ray from either side of it can
     reach open sky or open ground outside the building. Glass counts as opaque, as
     it does in the game, so rooms behind windows disappear too.
  4. Cut away everything below ground (15 cm down), then drop site paving at ground
     level, specks smaller than 10 cm and (unless keep_site) loose site props
     standing clear of the building, which would otherwise stand on campus paths
     and tracks.
  5. Dissolve coplanar faces, triangulate, then shed small parts and decimate until
     the triangle budget holds.
  6. Bake each source material to one colour (with the game's landmark treatment for
     glass, brick and stone) stored as a vertex colour, and group faces into at most
     six palette materials named pm_<category> that map to campus shader finishes.
  7. Export <id>.glb (Y up, normals and COLOR_0 only) with the mesh centred on its
     placement, plus <id>.json with the footprint, bounds and statistics.
"""

import colorsys
import json
import math
import os
import re
import sys
import time

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

# Palette categories in export order; the game maps pm_<category> to a campus finish.
CATEGORIES = ("brick", "stone", "glass", "metal", "paint", "light")
# Landmark treatment from map/campus.gd _finish_landmarks, applied in sRGB:
# colour.lerp(target, weight).darkened(amount).
TREATMENT = {
	"glass": ((0x36 / 255.0, 0x62 / 255.0, 0x73 / 255.0), 0.29, 0.19),
	"brick": ((0xA0 / 255.0, 0x5C / 255.0, 0x45 / 255.0), 0.34, 0.19),
	"stone": ((0xBA / 255.0, 0xA7 / 255.0, 0x8C / 255.0), 0.43, 0.13),
}
INTERIOR_TOKENS = {"int", "interior", "interiors", "inside", "indoor", "indoors"}
TEXT_TOKENS = {"text", "texts", "inscription", "inscriptions", "quote", "lettering", "letters", "directory"}
HELPER_TOKENS = {"footprint", "helper", "helpers", "proxy", "collider", "collision", "guide", "guides",
	"bbox", "bounds", "marker", "markers", "gizmo", "reference", "ref", "placeholder", "cutter", "boolean"}
BRICK_WORDS = ("brick", "terracotta", "terra_cotta", "terra cotta")
STONE_WORDS = ("limestone", "stone", "concrete", "precast", "marble", "granite", "plaster", "stucco",
	"terrazzo", "paver", "paving", "cmu", "sandstone", "cement", "mortar", "masonry")
METAL_WORDS = ("metal", "steel", "iron", "alumin", "copper", "bronze", "brass", "zinc", "chrome",
	"galvan", "stainless")
GLASS_WORDS = ("glass", "glazing", "glazed")
# Per-category roughness and metallic written to the GLB palette materials.
CATEGORY_SURFACE = {
	"brick": (0.86, 0.0), "stone": (0.8, 0.0), "glass": (0.16, 0.0),
	"metal": (0.42, 0.6), "paint": (0.72, 0.0), "light": (0.5, 0.0),
}

GROUND_Z = 0.0
BELOW_GROUND = -0.15  # faces whose top is below this are underground
SITE_Z = 0.15  # flat upward faces whose top is below this are site paving
SLAB_TOP = 0.5  # loose parts lower than this are ground-level slabs (landings, paths, kerbs, steps)
SLAB_COVER = 6.0  # geometry starting below this (walls, columns, canopies, not high eaves) shelters slabs
SHELTER_HEIGHT = 0.5  # sheltering geometry reaches at least this high
SPECK = 0.1  # loose parts with a smaller bounding diagonal are dropped
CORE_HEIGHT = 3.0  # geometry above this height defines the building's core footprint
CORE_MARGIN = 1.5  # loose parts entirely this far outside the core are site props
WELD = 0.0002
SMOOTH_ANGLE = math.radians(35.0)
RAY_DIRECTIONS = 48
GRID = 0.5  # footprint raster cell, metres
FOOTPRINT_HEIGHT = SITE_Z  # faces reaching this high make up the footprint, kept slabs included
FOOTPRINT_TOLERANCE = 0.5
FOOTPRINT_MIN_AREA = 8.0


def log(*parts):
	print("[purduemap]", *parts, flush=True)


def tokens(name):
	"""Split a Blender name into lower-case tokens (underscores, dots, digits, CamelCase)."""
	name = re.sub(r"\.\d+$", "", name)
	out = []
	for part in re.split(r"[^A-Za-z0-9]+", name):
		for piece in re.findall(r"[A-Z]+(?=[A-Z][a-z])|[A-Z]?[a-z]+|[A-Z]+|\d+", part):
			out.append(piece.lower())
	return out


def is_interior_name(name):
	parts = tokens(name)
	if any(p in INTERIOR_TOKENS for p in parts):
		return True
	# Int followed by a capital (IntFurn, IntWall) or a camel-case Interior prefix.
	return bool(re.search(r"(^|[^A-Za-z])Int(?=[A-Z_]|$)|Interior", name))


def is_text_name(name):
	return any(p in TEXT_TOKENS for p in tokens(name))


def is_helper_name(name):
	return any(p in HELPER_TOKENS for p in tokens(name))


# --- material baking ---------------------------------------------------------------

def srgb_to_linear(c):
	return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def linear_to_srgb(c):
	c = max(0.0, c)
	return c * 12.92 if c <= 0.0031308 else 1.055 * (c ** (1.0 / 2.4)) - 0.055


def lerp3(a, b, t):
	return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def luminance(c):
	return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]


class NodeEval:
	"""Estimates the average albedo, roughness, metallic, emission and glass weight of a
	node material by walking its links. Procedural textures count as their average."""

	def __init__(self):
		self.image_means = {}

	def image_mean(self, image):
		if image is None:
			return (0.5, 0.5, 0.5)
		key = image.name
		if key not in self.image_means:
			try:
				pixels = np.empty(len(image.pixels), dtype=np.float32)
				image.pixels.foreach_get(pixels)
				pixels = pixels.reshape(-1, image.channels)
				rgb = pixels[:, :3].mean(axis=0) if image.channels >= 3 else np.repeat(pixels[:, 0].mean(), 3)
				mean = tuple(float(v) for v in rgb)
				if image.colorspace_settings.name.lower().startswith("srgb") and not image.is_float:
					mean = tuple(srgb_to_linear(v) for v in mean)
			except Exception as error:  # unreadable or missing image data
				log("  image", key, "unreadable:", error)
				mean = (0.5, 0.5, 0.5)
			self.image_means[key] = mean
		return self.image_means[key]

	def color(self, socket, stack=()):
		"""Linear RGB of an input socket."""
		if socket is None:
			return (0.5, 0.5, 0.5)
		if not socket.is_linked:
			value = getattr(socket, "default_value", None)
			if value is None:
				return (0.5, 0.5, 0.5)
			try:
				return (float(value[0]), float(value[1]), float(value[2]))
			except TypeError:
				return (float(value),) * 3
		link = socket.links[0]
		if not link.is_valid or link.is_muted:
			return (0.5, 0.5, 0.5)
		return self.output_color(link.from_node, link.from_socket, stack)

	def value(self, socket, stack=(), fallback=0.5):
		if socket is None:
			return fallback
		if not socket.is_linked:
			value = getattr(socket, "default_value", fallback)
			try:
				return float(value)
			except TypeError:
				return float(luminance(value))
		link = socket.links[0]
		if not link.is_valid or link.is_muted:
			return fallback
		return luminance(self.output_color(link.from_node, link.from_socket, stack, fallback))

	def output_color(self, node, socket, stack, fallback=0.5):
		kind = node.type
		grey = (fallback,) * 3
		if kind == "REROUTE":
			return self.color(node.inputs[0], stack)
		if kind == "RGB":
			v = node.outputs[0].default_value
			return (v[0], v[1], v[2])
		if kind == "VALUE":
			return (node.outputs[0].default_value,) * 3
		if kind == "VALTORGB":
			return self.ramp_mean(node.color_ramp)
		if kind == "MIX" or kind == "MIX_RGB":
			return self.mix(node, stack)
		if kind == "TEX_BRICK":
			c1 = self.color(node.inputs.get("Color1"), stack)
			c2 = self.color(node.inputs.get("Color2"), stack)
			mortar = self.color(node.inputs.get("Mortar"), stack)
			size = self.value(node.inputs.get("Mortar Size"), stack, 0.02)
			width = max(self.value(node.inputs.get("Brick Width"), stack, 0.5), 1e-3)
			height = max(self.value(node.inputs.get("Row Height"), stack, 0.25), 1e-3)
			frac = min(max(size / width + size / height, 0.0), 0.5)
			if socket.name == "Fac":
				return (1.0 - frac,) * 3
			return lerp3(lerp3(c1, c2, 0.5), mortar, frac)
		if kind == "TEX_CHECKER":
			if socket.name == "Fac":
				return (0.5,) * 3
			return lerp3(self.color(node.inputs.get("Color1"), stack), self.color(node.inputs.get("Color2"), stack), 0.5)
		if kind == "TEX_IMAGE":
			if socket.name == "Alpha":
				return (1.0,) * 3
			return self.image_mean(node.image)
		if kind.startswith("TEX_"):
			return (0.5,) * 3
		if kind == "HUE_SAT":
			base = self.color(node.inputs.get("Color"), stack)
			fac = self.value(node.inputs.get("Fac"), stack, 1.0)
			h, s, v = colorsys.rgb_to_hsv(*base)
			h = (h + self.value(node.inputs.get("Hue"), stack, 0.5) - 0.5) % 1.0
			s = min(max(s * self.value(node.inputs.get("Saturation"), stack, 1.0), 0.0), 1.0)
			v = v * self.value(node.inputs.get("Value"), stack, 1.0)
			return lerp3(base, colorsys.hsv_to_rgb(h, s, v), fac)
		if kind == "BRIGHTCONTRAST":
			base = self.color(node.inputs.get("Color"), stack)
			bright = self.value(node.inputs.get("Bright"), stack, 0.0)
			contrast = self.value(node.inputs.get("Contrast"), stack, 0.0)
			return tuple(max((1.0 + contrast) * c + bright - contrast * 0.5, 0.0) for c in base)
		if kind == "GAMMA":
			base = self.color(node.inputs.get("Color"), stack)
			gamma = self.value(node.inputs.get("Gamma"), stack, 1.0)
			return tuple(max(c, 0.0) ** gamma for c in base)
		if kind == "INVERT":
			base = self.color(node.inputs.get("Color"), stack)
			fac = self.value(node.inputs.get("Fac"), stack, 1.0)
			return lerp3(base, tuple(1.0 - c for c in base), fac)
		if kind == "RGBTOBW":
			return (luminance(self.color(node.inputs[0], stack)),) * 3
		if kind == "MATH":
			return (self.math(node, stack),) * 3
		if kind == "CLAMP":
			return (min(max(self.value(node.inputs.get("Value"), stack), self.value(node.inputs.get("Min"), stack, 0.0)),
				self.value(node.inputs.get("Max"), stack, 1.0)),) * 3
		if kind == "MAP_RANGE":
			lo = self.value(node.inputs.get("To Min"), stack, 0.0)
			hi = self.value(node.inputs.get("To Max"), stack, 1.0)
			return ((lo + hi) * 0.5,) * 3
		if kind == "GROUP" and node.node_tree is not None and len(stack) < 8:
			out = next((n for n in node.node_tree.nodes if n.type == "GROUP_OUTPUT" and n.is_active_output), None)
			if out is None:
				out = next((n for n in node.node_tree.nodes if n.type == "GROUP_OUTPUT"), None)
			if out is not None:
				inner = out.inputs.get(socket.name)
				if inner is not None:
					return self.color(inner, stack + (node,))
			return grey
		if kind == "GROUP_INPUT" and stack:
			outer = stack[-1].inputs.get(socket.name)
			return self.color(outer, stack[:-1])
		if kind in ("COMBINE_COLOR", "COMBRGB"):
			ins = [s for s in node.inputs]
			return tuple(self.value(ins[i], stack) for i in range(3))
		if kind in ("SEPARATE_COLOR", "SEPRGB"):
			base = self.color(node.inputs[0], stack)
			index = {"Red": 0, "R": 0, "Green": 1, "G": 1, "Blue": 2, "B": 2}.get(socket.name, 0)
			return (base[index],) * 3
		return grey

	def ramp_mean(self, ramp):
		elements = sorted(ramp.elements, key=lambda e: e.position)
		if not elements:
			return (0.5, 0.5, 0.5)
		if len(elements) == 1:
			c = elements[0].color
			return (c[0], c[1], c[2])
		total = [0.0, 0.0, 0.0]
		first, last = elements[0], elements[-1]
		for i in range(3):
			total[i] += first.color[i] * first.position + last.color[i] * (1.0 - last.position)
		for a, b in zip(elements, elements[1:]):
			span = b.position - a.position
			for i in range(3):
				if ramp.interpolation == "CONSTANT":
					total[i] += a.color[i] * span
				else:
					total[i] += (a.color[i] + b.color[i]) * 0.5 * span
		return tuple(total)

	def mix(self, node, stack):
		if node.type == "MIX":
			if node.data_type not in ("RGBA", "FLOAT", "VECTOR"):
				return (0.5, 0.5, 0.5)
			suffix = {"RGBA": "Color", "FLOAT": "Float", "VECTOR": "Vector"}[node.data_type]
			by_id = {s.identifier: s for s in node.inputs}
			fac_socket = by_id.get("Factor_Float") if node.data_type != "VECTOR" or node.factor_mode == "UNIFORM" else by_id.get("Factor_Vector")
			a = self.color(by_id.get("A_" + suffix), stack)
			b = self.color(by_id.get("B_" + suffix), stack)
			blend = node.blend_type if node.data_type == "RGBA" else "MIX"
		else:
			fac_socket = node.inputs.get("Fac")
			a = self.color(node.inputs.get("Color1"), stack)
			b = self.color(node.inputs.get("Color2"), stack)
			blend = node.blend_type
		fac = self.value(fac_socket, stack, 0.5)
		fac = min(max(fac, 0.0), 1.0)
		if blend == "MULTIPLY":
			return tuple(a[i] * (1.0 - fac + fac * b[i]) for i in range(3))
		if blend == "ADD":
			return tuple(a[i] + fac * b[i] for i in range(3))
		if blend == "SUBTRACT":
			return tuple(max(a[i] - fac * b[i], 0.0) for i in range(3))
		if blend == "SCREEN":
			return tuple(1.0 - (1.0 - fac + fac * (1.0 - b[i])) * (1.0 - a[i]) for i in range(3))
		if blend == "DARKEN":
			return tuple(a[i] + (min(a[i], b[i]) - a[i]) * fac for i in range(3))
		if blend == "LIGHTEN":
			return tuple(a[i] + (max(a[i], b[i]) - a[i]) * fac for i in range(3))
		return lerp3(a, b, fac)

	def math(self, node, stack):
		a = self.value(node.inputs[0], stack)
		b = self.value(node.inputs[1], stack) if len(node.inputs) > 1 else 0.0
		op = node.operation
		try:
			result = {
				"ADD": lambda: a + b, "SUBTRACT": lambda: a - b, "MULTIPLY": lambda: a * b,
				"DIVIDE": lambda: a / b if b else 0.0, "POWER": lambda: a ** b if a >= 0 else 0.0,
				"MINIMUM": lambda: min(a, b), "MAXIMUM": lambda: max(a, b),
			}.get(op, lambda: a)()
		except (OverflowError, ValueError, ZeroDivisionError):
			result = a
		if node.use_clamp:
			result = min(max(result, 0.0), 1.0)
		return result

	def shader(self, socket, stack=()):
		"""Returns dict(color, rough, metal, emit, glass) for a shader socket."""
		empty = {"color": (0.5, 0.5, 0.5), "rough": 0.7, "metal": 0.0, "emit": (0.0, 0.0, 0.0), "glass": 0.0}
		if socket is None or not socket.is_linked:
			return empty
		link = socket.links[0]
		if not link.is_valid or link.is_muted:
			return empty
		node = link.from_node
		kind = node.type
		get = node.inputs.get
		if kind == "REROUTE":
			return self.shader(node.inputs[0], stack)
		if kind == "BSDF_PRINCIPLED":
			strength = self.value(get("Emission Strength"), stack, 0.0)
			emit = self.color(get("Emission Color") or get("Emission"), stack)
			transmission = self.value(get("Transmission Weight") or get("Transmission"), stack, 0.0)
			alpha = self.value(get("Alpha"), stack, 1.0)
			return {
				"color": self.color(get("Base Color"), stack),
				"rough": self.value(get("Roughness"), stack, 0.5),
				"metal": self.value(get("Metallic"), stack, 0.0),
				"emit": tuple(c * strength for c in emit),
				"glass": max(transmission, 1.0 - alpha),
			}
		if kind == "BSDF_DIFFUSE":
			return dict(empty, color=self.color(get("Color"), stack), rough=0.9)
		if kind in ("BSDF_GLOSSY", "BSDF_ANISOTROPIC"):
			return dict(empty, color=self.color(get("Color"), stack), rough=self.value(get("Roughness"), stack, 0.3), metal=1.0)
		if kind in ("BSDF_GLASS", "BSDF_REFRACTION", "BSDF_TRANSPARENT"):
			return dict(empty, color=self.color(get("Color"), stack), rough=0.1, glass=1.0)
		if kind == "EMISSION":
			color = self.color(get("Color"), stack)
			strength = self.value(get("Strength"), stack, 1.0)
			return dict(empty, color=color, emit=tuple(c * strength for c in color))
		if kind == "EEVEE_SPECULAR":
			return dict(empty, color=self.color(get("Base Color"), stack), rough=self.value(get("Roughness"), stack, 0.5))
		if kind == "MIX_SHADER":
			fac = min(max(self.value(node.inputs[0], stack, 0.5), 0.0), 1.0)
			a = self.shader(node.inputs[1], stack)
			b = self.shader(node.inputs[2], stack)
			return self.blend(a, b, fac)
		if kind == "ADD_SHADER":
			a = self.shader(node.inputs[0], stack)
			b = self.shader(node.inputs[1], stack)
			mixed = self.blend(a, b, 0.5)
			mixed["emit"] = tuple(a["emit"][i] + b["emit"][i] for i in range(3))
			mixed["glass"] = max(a["glass"], b["glass"])
			return mixed
		if kind == "GROUP" and node.node_tree is not None and len(stack) < 8:
			out = next((n for n in node.node_tree.nodes if n.type == "GROUP_OUTPUT" and n.is_active_output), None)
			if out is not None:
				inner = out.inputs.get(link.from_socket.name)
				if inner is not None:
					return self.shader(inner, stack + (node,))
		if kind == "GROUP_INPUT" and stack:
			return self.shader(stack[-1].inputs.get(link.from_socket.name), stack[:-1])
		color_input = get("Color") or get("Base Color")
		if color_input is not None:
			return dict(empty, color=self.color(color_input, stack))
		return empty

	@staticmethod
	def blend(a, b, fac):
		return {
			"color": lerp3(a["color"], b["color"], fac),
			"rough": a["rough"] + (b["rough"] - a["rough"]) * fac,
			"metal": a["metal"] + (b["metal"] - a["metal"]) * fac,
			"emit": lerp3(a["emit"], b["emit"], fac),
			"glass": a["glass"] + (b["glass"] - a["glass"]) * fac,
		}

	def material(self, mat):
		if mat is None:
			return {"color": (0.6, 0.6, 0.6), "rough": 0.7, "metal": 0.0, "emit": (0.0, 0.0, 0.0), "glass": 0.0}
		fallback = {"color": tuple(mat.diffuse_color[:3]), "rough": mat.roughness, "metal": mat.metallic,
			"emit": (0.0, 0.0, 0.0), "glass": 1.0 - mat.diffuse_color[3]}
		if not mat.use_nodes or mat.node_tree is None:
			return fallback
		outputs = [n for n in mat.node_tree.nodes if n.type == "OUTPUT_MATERIAL"]
		active = [n for n in outputs if n.is_active_output and n.target in ("ALL", "EEVEE")] or outputs
		if not active:
			return fallback
		result = self.shader(active[0].inputs.get("Surface"))
		if mat.blend_method == "BLEND" if hasattr(mat, "blend_method") else False:
			result["glass"] = max(result["glass"], 0.5)
		return result


def categorize(mat, props):
	name = (mat.name if mat else "").lower()
	if props["glass"] >= 0.5 or any(w in name for w in GLASS_WORDS):
		return "glass"
	if luminance(props["emit"]) > 0.3:
		return "light"
	if any(w in name for w in BRICK_WORDS):
		return "brick"
	if any(w in name for w in STONE_WORDS):
		return "stone"
	if props["metal"] >= 0.5 or any(w in name for w in METAL_WORDS):
		return "metal"
	return "paint"


def bake_color(category, props):
	"""Linear vertex colour for a source material, with the landmark treatment."""
	if category == "light":
		base = props["emit"]
		peak = max(max(base), 1e-6)
		linear = tuple(min(c / peak, 1.0) for c in base)
	else:
		linear = tuple(min(max(c, 0.0), 1.0) for c in props["color"])
	srgb = tuple(linear_to_srgb(c) for c in linear)
	if category in TREATMENT:
		target, weight, darken = TREATMENT[category]
		srgb = tuple((srgb[i] + (target[i] - srgb[i]) * weight) * (1.0 - darken) for i in range(3))
	return tuple(srgb_to_linear(min(max(c, 0.0), 1.0)) for c in srgb)


# --- geometry ----------------------------------------------------------------------

def collection_paths(root):
	"""Maps each collection under root to the names of itself and its ancestors."""
	paths = {root.name: [root.name]}
	stack = [root]
	while stack:
		col = stack.pop()
		for child in col.children:
			paths[child.name] = paths[col.name] + [child.name]
			stack.append(child)
	return paths


def excluded_collections():
	names = set()
	for scene in bpy.data.scenes:
		for layer in scene.view_layers:
			stack = [layer.layer_collection]
			while stack:
				lc = stack.pop()
				if lc.exclude:
					names.add(lc.collection.name)
				stack.extend(lc.children)
	return names


def gather(collection, stats, drop_prefixes=()):
	"""Yields (object, matrix) for render-visible exterior geometry in the asset.
	Objects whose names start with one of drop_prefixes are left out."""
	paths = collection_paths(collection)
	hidden_cols = {name for name in paths if bpy.data.collections[name].hide_render}
	excluded = excluded_collections() & set(paths)
	dropped = stats.setdefault("dropped_objects", {})

	def reason(obj, chain):
		if obj.type not in ("MESH", "CURVE", "SURFACE", "META"):
			return None if obj.type == "EMPTY" else "type_" + obj.type.lower()
		if obj.hide_render or any(name in hidden_cols for name in chain):
			return "hidden"
		if any(name in excluded for name in chain):
			return "excluded"
		if obj.display_type in ("WIRE", "BOUNDS"):
			return "helper"
		if is_helper_name(obj.name):
			return "helper"
		if is_text_name(obj.name):
			return "text"
		if is_interior_name(obj.name) or any(is_interior_name(name) for name in chain[1:]):
			return "interior"
		if obj.name.startswith(tuple(drop_prefixes)):
			return "game_override"
		return ""

	result = []
	for obj in collection.all_objects:
		chain = []
		for col in obj.users_collection:
			if col.name in paths:
				chain = paths[col.name]
				break
		why = reason(obj, chain)
		if why is None:
			if obj.instance_type == "COLLECTION" and obj.instance_collection is not None:
				offset = Matrix.Translation(-obj.instance_collection.instance_offset)
				for inner in obj.instance_collection.all_objects:
					inner_why = reason(inner, chain)
					if inner_why == "":
						result.append((inner, obj.matrix_world @ offset @ inner.matrix_world))
			continue
		if why:
			dropped.setdefault(why, []).append(obj.name)
			continue
		result.append((obj, obj.matrix_world.copy()))
	return result


def merged_bmesh(items, depsgraph, stats):
	bm = bmesh.new()
	materials = []
	index_of = {}
	source_tris = 0
	for obj, matrix in items:
		temporary = False
		if obj.type == "MESH" and not obj.modifiers:
			mesh = obj.data
		else:
			evaluated = obj.evaluated_get(depsgraph)
			try:
				mesh = evaluated.to_mesh()
			except RuntimeError:
				continue
			temporary = True
		if mesh is None or not mesh.polygons:
			if temporary:
				evaluated.to_mesh_clear()
			continue
		slots = [slot.material for slot in obj.material_slots] or [None]
		remap = []
		for mat in slots:
			key = mat.name if mat else ""
			if key not in index_of:
				index_of[key] = len(materials)
				materials.append(mat)
			remap.append(index_of[key])
		start = len(bm.faces)
		vstart = len(bm.verts)
		bm.from_mesh(mesh)
		if temporary:
			evaluated.to_mesh_clear()
		bm.verts.ensure_lookup_table()
		bm.faces.ensure_lookup_table()
		new_verts = bm.verts[vstart:]
		new_faces = bm.faces[start:]
		bmesh.ops.transform(bm, matrix=matrix, verts=new_verts)
		if matrix.determinant() < 0.0:
			bmesh.ops.reverse_faces(bm, faces=new_faces)
		for f in new_faces:
			f.material_index = remap[min(f.material_index, len(remap) - 1)]
			source_tris += len(f.verts) - 2
	bm.normal_update()
	stats["source_tris"] = source_tris
	return bm, materials


def fibonacci_directions(count):
	golden = math.pi * (3.0 - math.sqrt(5.0))
	dirs = []
	for i in range(count):
		z = 1.0 - (i + 0.5) * 2.0 / count
		r = math.sqrt(max(0.0, 1.0 - z * z))
		theta = golden * i
		dirs.append(Vector((math.cos(theta) * r, math.sin(theta) * r, z)))
	return dirs


def sample_points(face):
	center = face.calc_center_median()
	points = [center]
	area = face.calc_area()
	if area > 0.25:
		for loop in face.loops:
			points.append(loop.vert.co * 0.7 + center * 0.3)
	if area > 6.0 and len(face.verts) >= 3:
		corners = [v.co for v in face.verts]
		extra = min(int(area / 6.0), 8)
		for k in range(extra):
			a = corners[0]
			b = corners[1 + (k % (len(corners) - 2))]
			c = corners[2 + (k % (len(corners) - 2))]
			u = ((k * 0.618034) % 1.0) * 0.9 + 0.05
			w = ((k * 0.381966 + 0.5) % 1.0) * 0.9 + 0.05
			if u + w > 1.0:
				u, w = 1.0 - u, 1.0 - w
			points.append(a + (b - a) * u + (c - a) * w)
	return points


class Sky:
	"""Ray queries against the merged building: can a point see open sky or open ground?"""

	def __init__(self, bm):
		self.bvh = BVHTree.FromBMesh(bm)
		xs = [v.co.x for v in bm.verts]
		ys = [v.co.y for v in bm.verts]
		zs = [v.co.z for v in bm.verts]
		self.far = math.dist((min(xs), min(ys), min(zs)), (max(xs), max(ys), max(zs))) * 1.5 + 10.0
		self.ground = {}
		self.rays = 0
		# From a ground point: straight up plus a ring of low, slightly rising directions.
		self.ground_dirs = [Vector((0.0, 0.0, 1.0))] + [
			Vector((math.cos(a), math.sin(a), 0.06)).normalized() for a in (k * math.pi / 6.0 for k in range(12))]

	def escapes(self, origin, direction):
		self.rays += 1
		if self.bvh.ray_cast(origin, direction, self.far)[0] is not None:
			return False
		if direction.z > -0.15:
			return True
		if origin.z <= GROUND_Z + 0.01:
			return False
		# The ray lands on the ground; that spot must itself be open, not inside the
		# building, whose floor slabs were stripped with the interior.
		t = (origin.z - GROUND_Z) / -direction.z
		return self.ground_open(origin.x + direction.x * t, origin.y + direction.y * t)

	def ground_open(self, x, y):
		key = (int(math.floor(x / 0.5)), int(math.floor(y / 0.5)))
		if key not in self.ground:
			point = Vector((x, y, GROUND_Z + 0.05))
			open_ = False
			for d in self.ground_dirs:
				self.rays += 1
				if self.bvh.ray_cast(point, d, self.far)[0] is None:
					open_ = True
					break
			self.ground[key] = open_
		return self.ground[key]


def cull_hidden(bm, stats):
	"""Deletes faces that no ray from either side can see from outside the building."""
	start = time.time()
	bm.faces.ensure_lookup_table()
	bm.normal_update()
	sky = Sky(bm)
	directions = fibonacci_directions(RAY_DIRECTIONS)
	dir_array = np.array([tuple(d) for d in directions])
	faces = list(bm.faces)
	normals = np.array([tuple(f.normal) for f in faces]).reshape(-1, 3)
	lengths = np.linalg.norm(normals, axis=1)
	normals[lengths < 0.5] = (0.0, 0.0, 1.0)
	dots = normals @ dir_array.T
	up = Vector((0.0, 0.0, 1.0))
	hidden = []
	quick = 0
	for k, face in enumerate(faces):
		normal = Vector(normals[k])
		center = face.calc_center_median()
		# Quick pass: straight out of either side, or straight up.
		visible = False
		for side in (normal, -normal):
			origin = center + side * 0.003
			if sky.escapes(origin, side) or (side.z > 0.08 and sky.escapes(origin, up)):
				visible = True
				break
		if visible:
			quick += 1
			continue
		points = sample_points(face)
		for sign in (1.0, -1.0):
			row = dots[k] * sign
			order = [directions[j] for j in np.argsort(-row) if row[j] > 0.08]
			side = normal * sign
			for point in points:
				origin = point + side * 0.003
				if any(sky.escapes(origin, d) for d in order):
					visible = True
					break
			if visible:
				break
		if not visible:
			hidden.append(face)
	stats["culled_hidden_faces"] = len(hidden)
	stats["quick_visible_faces"] = quick
	stats["rays"] = sky.rays
	stats["cull_seconds"] = round(time.time() - start, 1)
	bmesh.ops.delete(bm, geom=hidden, context="FACES")


def clip_below_ground(bm, stats):
	"""Cuts every face at BELOW_GROUND and removes what lies beneath, so foundations,
	basement walls and areaways do not show in the game's road cuts and underpasses."""
	before = len(bm.faces)
	geom = list(bm.verts) + list(bm.edges) + list(bm.faces)
	bmesh.ops.bisect_plane(bm, geom=geom, dist=WELD, plane_co=Vector((0.0, 0.0, BELOW_GROUND)),
		plane_no=Vector((0.0, 0.0, 1.0)), clear_inner=True)
	stats["clipped_below_ground"] = before - len(bm.faces)


def drop_ground(bm, stats):
	doomed = []
	for face in bm.faces:
		top = max(v.co.z for v in face.verts)
		if top < BELOW_GROUND:
			doomed.append(face)
		elif top < SITE_Z and abs(face.normal.z) > 0.9:
			doomed.append(face)
	stats["ground_faces"] = len(doomed)
	bmesh.ops.delete(bm, geom=doomed, context="FACES")


def footprint_mask(faces, origin, shape, below=math.inf, height=FOOTPRINT_HEIGHT):
	"""Closed raster of the cells under faces reaching at least `height` (by default
	the footprint's own definition) that start lower than `below`. `faces` yields lists
	of (x, y, z) corners."""
	mask = np.zeros(shape, dtype=bool)
	for corners in faces:
		if max(c[2] for c in corners) < height or min(c[2] for c in corners) >= below:
			continue
		for x, y in face_xy_samples([(float(c[0]), float(c[1])) for c in corners]):
			mask[int((x - origin[0]) / GRID), int((y - origin[1]) / GRID)] = True
	return erode(dilate(mask, 2), 2)


def road_mask(roads, reach, offset, origin, shape):
	"""Raster of the cells whose centre lies within `reach` of a road's edge. `roads`
	holds closed routes of (x, y, half_width) in campus metres; `offset` is the campus
	position of the mesh origin. Without roads every cell counts."""
	if roads is None:
		return np.ones(shape, dtype=bool)
	mask = np.zeros(shape, dtype=bool)
	low = (origin[0] + offset[0], origin[1] + offset[1])
	high = (low[0] + shape[0] * GRID, low[1] + shape[1] * GRID)
	px, py = np.meshgrid(low[0] + (np.arange(shape[0]) + 0.5) * GRID,
		low[1] + (np.arange(shape[1]) + 0.5) * GRID, indexing="ij")
	for route in roads:
		for k, (ax, ay, aw) in enumerate(route):
			bx, by, bw = route[(k + 1) % len(route)]
			grow = max(aw, bw) + reach
			if min(ax, bx) - grow > high[0] or max(ax, bx) + grow < low[0] \
					or min(ay, by) - grow > high[1] or max(ay, by) + grow < low[1]:
				continue
			dx, dy = bx - ax, by - ay
			length2 = dx * dx + dy * dy
			t = np.clip(((px - ax) * dx + (py - ay) * dy) / length2, 0.0, 1.0) if length2 > 1e-9 else np.zeros(shape)
			mask |= np.hypot(px - ax - t * dx, py - ay - t * dy) <= aw + t * (bw - aw) + reach
	return mask


def drop_slabs(bm, stats, roads, reach, offset):
	"""Drops ground-level slabs (loose parts lower than SLAB_TOP: entrance landings,
	paths, kerbs, low steps) that reach more than one footprint cell beyond the walls,
	columns and canopies that stand on the ground and come within `reach` of a road's
	edge (see road_mask), where they could lie on the road, z-fight with it or bump
	karts. Slabs under porches and plinths hugging the walls stay, and so do slabs
	away from every road, such as entrance steps and terraces facing lawns; the
	footprint counts them, so the game keeps trees, props and new routes off them.
	Parts that stood on a dropped slab (door frames on a landing, walls on a terrace)
	are extended down into the ground so they do not float. Run before welding, while
	each source part is still its own island."""
	stats["dropped_slabs"] = 0
	stats["kept_slabs"] = 0
	groups = islands(bm)
	boxes = [island_box(faces) for faces in groups]
	slabs = [k for k, box in enumerate(boxes) if BELOW_GROUND <= box[5] < SLAB_TOP]
	if not slabs:
		return
	xs = [v.co.x for v in bm.verts]
	ys = [v.co.y for v in bm.verts]
	origin = (min(xs) - 2.0, min(ys) - 2.0)
	shape = (int((max(xs) - origin[0]) / GRID) + 5, int((max(ys) - origin[1]) / GRID) + 5)
	near = dilate(footprint_mask(([v.co for v in f.verts] for f in bm.faces), origin, shape, SLAB_COVER,
		SHELTER_HEIGHT), 1)
	road = road_mask(roads, reach, offset, origin, shape)
	dropped = set()
	kept = []
	for k in slabs:
		cells = {(int((x - origin[0]) / GRID), int((y - origin[1]) / GRID))
			for f in groups[k] for x, y in face_xy_samples([(v.co.x, v.co.y) for v in f.verts])}
		if all(near[c] for c in cells):
			continue
		if any(road[c] for c in cells):
			dropped.add(k)
		else:
			kept.append(k)
	kept.sort(key=lambda k: -(boxes[k][1] - boxes[k][0]) * (boxes[k][3] - boxes[k][2]))
	stats["kept_slabs"] = len(kept)
	stats["kept_slab_sample"] = [[round(c + (offset[i // 2] if i < 4 else 0.0), 2) for i, c in enumerate(boxes[k])]
		for k in kept[:16]]
	sample = []
	for k in dropped:
		x0, x1, y0, y1, z0, z1 = boxes[k]
		extended = 0
		for j, b in enumerate(boxes):
			if z1 < 0.05 or j in dropped or abs(b[4] - z1) >= 0.03 \
					or not (b[0] < x1 and b[1] > x0 and b[2] < y1 and b[3] > y0):
				continue
			for v in {v for f in groups[j] for v in f.verts}:
				if v.co.z < z1 + 0.03 and x0 <= v.co.x <= x1 and y0 <= v.co.y <= y1:
					v.co.z = BELOW_GROUND
			extended += 1
		sample.append({"box": [round(c, 2) for c in boxes[k]], "extended": extended})
	sample.sort(key=lambda s: -(s["box"][1] - s["box"][0]) * (s["box"][3] - s["box"][2]))
	stats["dropped_slabs"] = len(dropped)
	stats["extended_parts"] = sum(s["extended"] for s in sample)
	stats["slab_sample"] = sample[:16]
	bmesh.ops.delete(bm, geom=[f for k in dropped for f in groups[k]], context="FACES")
	bm.normal_update()


def islands(bm):
	"""Lists face islands connected through shared vertices."""
	bm.verts.index_update()
	bm.faces.index_update()
	bm.verts.ensure_lookup_table()
	bm.faces.ensure_lookup_table()
	parent = list(range(len(bm.verts)))

	def find(i):
		while parent[i] != i:
			parent[i] = parent[parent[i]]
			i = parent[i]
		return i

	for face in bm.faces:
		ids = [v.index for v in face.verts]
		root = find(ids[0])
		for other in ids[1:]:
			r = find(other)
			if r != root:
				parent[r] = root
	groups = {}
	for face in bm.faces:
		groups.setdefault(find(face.verts[0].index), []).append(face)
	return list(groups.values())


def island_box(faces):
	xs, ys, zs = [], [], []
	for f in faces:
		for v in f.verts:
			xs.append(v.co.x)
			ys.append(v.co.y)
			zs.append(v.co.z)
	return (min(xs), max(xs), min(ys), max(ys), min(zs), max(zs))


def core_mask(bm, origin, shape):
	"""Raster of cells under geometry taller than CORE_HEIGHT, dilated by CORE_MARGIN."""
	mask = np.zeros(shape, dtype=bool)
	for face in bm.faces:
		if max(v.co.z for v in face.verts) < CORE_HEIGHT:
			continue
		for point in face_xy_samples([(v.co.x, v.co.y) for v in face.verts]):
			i = int((point[0] - origin[0]) / GRID)
			j = int((point[1] - origin[1]) / GRID)
			if 0 <= i < shape[0] and 0 <= j < shape[1]:
				mask[i, j] = True
	return dilate(mask, int(math.ceil(CORE_MARGIN / GRID)))


def drop_loose(bm, stats, keep_site, speck):
	bm.normal_update()
	groups = islands(bm)
	xs = [v.co.x for v in bm.verts]
	ys = [v.co.y for v in bm.verts]
	origin = (min(xs) - 4.0, min(ys) - 4.0)
	shape = (int((max(xs) - origin[0]) / GRID) + 9, int((max(ys) - origin[1]) / GRID) + 9)
	core = None if keep_site else core_mask(bm, origin, shape)
	doomed = []
	specks = site = 0
	site_names = 0
	for faces in groups:
		x0, x1, y0, y1, z0, z1 = island_box(faces)
		if math.dist((x0, y0, z0), (x1, y1, z1)) < speck:
			doomed.extend(faces)
			specks += 1
			continue
		if core is not None and core.any():
			i0 = max(int((x0 - origin[0]) / GRID), 0)
			i1 = min(int((x1 - origin[0]) / GRID) + 1, shape[0])
			j0 = max(int((y0 - origin[1]) / GRID), 0)
			j1 = min(int((y1 - origin[1]) / GRID) + 1, shape[1])
			if not core[i0:i1, j0:j1].any():
				doomed.extend(faces)
				site += 1
	stats.setdefault("dropped_specks", 0)
	stats["dropped_specks"] += specks
	stats.setdefault("dropped_site_parts", 0)
	stats["dropped_site_parts"] += site
	bmesh.ops.delete(bm, geom=doomed, context="FACES")
	return len(doomed)


def tri_count(bm):
	return sum(len(f.verts) - 2 for f in bm.faces)


def simplify(bm, angle):
	bmesh.ops.dissolve_limit(bm, angle_limit=angle, use_dissolve_boundaries=False,
		verts=list(bm.verts), edges=list(bm.edges), delimit={"MATERIAL"})
	bmesh.ops.dissolve_degenerate(bm, dist=WELD, edges=list(bm.edges))
	bmesh.ops.triangulate(bm, faces=list(bm.faces), quad_method="BEAUTY", ngon_method="BEAUTY")
	loose = [v for v in bm.verts if not v.link_faces]
	bmesh.ops.delete(bm, geom=loose, context="VERTS")


# --- footprint ---------------------------------------------------------------------

def face_xy_samples(corners):
	"""XY points covering a polygon (corners, edges and interior) at half-cell spacing."""
	points = list(corners)
	n = len(corners)
	for k in range(n):
		a = corners[k]
		b = corners[(k + 1) % n]
		steps = int(math.dist(a, b) / (GRID * 0.5))
		for s in range(1, steps):
			t = s / steps
			points.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t))
	if n >= 3:
		a = corners[0]
		for k in range(1, n - 1):
			b, c = corners[k], corners[k + 1]
			area = abs((b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1])) * 0.5
			steps = int(math.sqrt(area) / (GRID * 0.5))
			for u in range(1, steps):
				for w in range(1, steps - u):
					fu, fw = u / steps, w / steps
					points.append((a[0] + (b[0] - a[0]) * fu + (c[0] - a[0]) * fw,
						a[1] + (b[1] - a[1]) * fu + (c[1] - a[1]) * fw))
	return points


def dilate(mask, radius):
	out = mask.copy()
	for _ in range(radius):
		grown = out.copy()
		grown[1:, :] |= out[:-1, :]
		grown[:-1, :] |= out[1:, :]
		grown[:, 1:] |= out[:, :-1]
		grown[:, :-1] |= out[:, 1:]
		out = grown
	return out


def erode(mask, radius):
	return ~dilate(~mask, radius)


def trace_rings(mask, origin):
	"""Outer boundary loops (CCW, campus metres) of filled cells."""
	w, h = mask.shape
	padded = np.zeros((w + 2, h + 2), dtype=bool)
	padded[1:-1, 1:-1] = mask
	edges = {}
	for i, j in zip(*np.nonzero(padded)):
		if not padded[i, j - 1]:
			edges.setdefault((i, j), []).append((i + 1, j))
		if not padded[i + 1, j]:
			edges.setdefault((i + 1, j), []).append((i + 1, j + 1))
		if not padded[i, j + 1]:
			edges.setdefault((i + 1, j + 1), []).append((i, j + 1))
		if not padded[i - 1, j]:
			edges.setdefault((i, j + 1), []).append((i, j))
	rings = []
	while edges:
		start = next(iter(edges))
		ring = [start]
		current = start
		while True:
			outs = edges.get(current)
			if not outs:
				break
			nxt = outs.pop()
			if not outs:
				del edges[current]
			if nxt == start:
				break
			ring.append(nxt)
			current = nxt
		if len(ring) >= 4:
			pts = [((p[0] - 1) * GRID + origin[0], (p[1] - 1) * GRID + origin[1]) for p in ring]
			rings.append(pts)
	return rings


def ring_area(ring):
	total = 0.0
	for k in range(len(ring)):
		x0, y0 = ring[k]
		x1, y1 = ring[(k + 1) % len(ring)]
		total += x0 * y1 - x1 * y0
	return total * 0.5


def douglas_peucker(points, tolerance):
	if len(points) < 3:
		return points
	a, b = points[0], points[-1]
	ax, ay = a
	bx, by = b
	length = math.hypot(bx - ax, by - ay)
	worst, index = -1.0, 0
	for k in range(1, len(points) - 1):
		px, py = points[k]
		if length < 1e-9:
			d = math.hypot(px - ax, py - ay)
		else:
			d = abs((bx - ax) * (ay - py) - (ax - px) * (by - ay)) / length
		if d > worst:
			worst, index = d, k
	if worst <= tolerance:
		return [a, b]
	left = douglas_peucker(points[: index + 1], tolerance)
	right = douglas_peucker(points[index:], tolerance)
	return left[:-1] + right


def simplify_ring(ring, tolerance):
	# Split the closed ring at its two farthest-apart points, simplify each half.
	far = max(range(len(ring)), key=lambda k: math.dist(ring[0], ring[k]))
	first = douglas_peucker(ring[: far + 1], tolerance)
	second = douglas_peucker(ring[far:] + [ring[0]], tolerance)
	out = first[:-1] + second[:-1]
	return [(round(x, 2), round(y, 2)) for x, y in out]


def footprint(mesh_obj, placement):
	mesh = mesh_obj.data
	coords = np.empty(len(mesh.vertices) * 3, dtype=np.float64)
	mesh.vertices.foreach_get("co", coords)
	coords = coords.reshape(-1, 3)
	coords[:, 0] += placement[0]
	coords[:, 1] += placement[1]
	origin = (float(coords[:, 0].min()) - 2.0, float(coords[:, 1].min()) - 2.0)
	shape = (int((coords[:, 0].max() - origin[0]) / GRID) + 5, int((coords[:, 1].max() - origin[1]) / GRID) + 5)
	mask = footprint_mask(([coords[i] for i in poly.vertices] for poly in mesh.polygons), origin, shape)
	rings = []
	for ring in trace_rings(mask, origin):
		if ring_area(ring) < FOOTPRINT_MIN_AREA:
			continue
		simple = simplify_ring(ring, FOOTPRINT_TOLERANCE)
		if len(simple) >= 3 and ring_area(simple) >= FOOTPRINT_MIN_AREA:
			rings.append([list(p) for p in simple])
	rings.sort(key=lambda r: -ring_area(r))
	return rings


# --- export ------------------------------------------------------------------------

def palette_material(category):
	mat = bpy.data.materials.new("pm_" + category)
	mat.use_nodes = True
	nodes = mat.node_tree.nodes
	bsdf = next(n for n in nodes if n.type == "BSDF_PRINCIPLED")
	rough, metal = CATEGORY_SURFACE[category]
	bsdf.inputs["Base Color"].default_value = (1.0, 1.0, 1.0, 1.0)
	bsdf.inputs["Roughness"].default_value = rough
	bsdf.inputs["Metallic"].default_value = metal
	if category == "light":
		bsdf.inputs["Emission Color"].default_value = (1.0, 0.86, 0.62, 1.0)
		bsdf.inputs["Emission Strength"].default_value = 1.0
	attr = nodes.new("ShaderNodeVertexColor")
	attr.layer_name = "Col"
	mat.node_tree.links.new(attr.outputs["Color"], bsdf.inputs["Base Color"])
	return mat


def decimate(obj, ratio):
	mod = obj.modifiers.new("budget", "DECIMATE")
	mod.decimate_type = "COLLAPSE"
	mod.ratio = ratio
	mod.use_collapse_triangulate = True
	depsgraph = bpy.context.evaluated_depsgraph_get()
	depsgraph.update()
	mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(depsgraph), preserve_all_data_layers=True, depsgraph=depsgraph)
	obj.modifiers.remove(mod)
	old = obj.data
	obj.data = mesh
	bpy.data.meshes.remove(old)


def export_building(job, out_dir, budget, keep_site, roads=None, reach=0.0):
	"""Exports one building of the job (see the module docstring). `roads` and `reach`
	are the job's roads and road_reach_m; without roads every ground slab reaching out
	from the building is dropped."""
	started = time.time()
	stats = {"id": job["id"]}
	bpy.ops.wm.open_mainfile(filepath=job["blend"], load_ui=False, use_scripts=False)
	collection = bpy.data.collections.get(job["collection"])
	if collection is None:
		raise RuntimeError("collection %s not found" % job["collection"])
	placement = job.get("placement_xy")
	if placement is None and "placement_origin_xy_m" in collection.keys():
		placement = list(collection["placement_origin_xy_m"])
	frame = "local" if placement is not None else "campus"

	depsgraph = bpy.context.evaluated_depsgraph_get()
	items = gather(collection, stats, job.get("drop_objects", []))
	stats["kept_objects"] = len(items)
	bm, materials = merged_bmesh(items, depsgraph, stats)
	# A "local" asset whose geometry sits far from its origin is really in campus
	# coordinates, so treat it that way.
	xs = [v.co.x for v in bm.verts]
	ys = [v.co.y for v in bm.verts]
	center = ((min(xs) + max(xs)) * 0.5, (min(ys) + max(ys)) * 0.5)
	# Wiley's local origin is 148 m east of its visible wings. Its master
	# translation still applies, as confirmed by the manifest world bounds.
	if placement is not None and math.hypot(*center) > 60.0 and job["id"] != "wiley_hall":
		log("  geometry centred at (%.1f, %.1f) despite a placement origin; using campus frame" % center)
		placement = None
		frame = "campus"
	drop_slabs(bm, stats, roads, reach,
		(float(placement[0]), float(placement[1])) if placement is not None else (0.0, 0.0))
	bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=WELD)
	stats["after_strip_tris"] = tri_count(bm)
	# Ground first, so site paving does not shade walls from the ground below.
	clip_below_ground(bm, stats)
	bm.normal_update()
	drop_ground(bm, stats)
	cull_hidden(bm, stats)
	stats["after_cull_tris"] = tri_count(bm)
	drop_loose(bm, stats, keep_site, SPECK)
	stats["after_loose_tris"] = tri_count(bm)
	simplify(bm, math.radians(1.0))
	stats["after_dissolve_tris"] = tri_count(bm)

	# Budget: shed growing small parts, then dissolve flatter, then decimate.
	steps = []
	for speck in (0.25, 0.5, 1.0):
		if tri_count(bm) <= budget:
			break
		drop_loose(bm, stats, True, speck)
		simplify(bm, math.radians(1.0))
		steps.append("speck_%.2f=%d" % (speck, tri_count(bm)))
	for angle in (3.0, 5.0):
		if tri_count(bm) <= budget:
			break
		simplify(bm, math.radians(angle))
		steps.append("dissolve_%g=%d" % (angle, tri_count(bm)))

	# Centre campus-frame assets on their bounds.
	if placement is None:
		xs = [v.co.x for v in bm.verts]
		ys = [v.co.y for v in bm.verts]
		placement = [round((min(xs) + max(xs)) * 0.5, 2), round((min(ys) + max(ys)) * 0.5, 2)]
		bmesh.ops.translate(bm, vec=Vector((-placement[0], -placement[1], 0.0)), verts=list(bm.verts))
	placement = [round(float(placement[0]), 3), round(float(placement[1]), 3)]

	mesh = bpy.data.meshes.new(job["id"])
	bm.to_mesh(mesh)
	bm.free()
	# Keep the source materials as slots so decimation preserves face material ids.
	for mat in materials:
		mesh.materials.append(mat)
	scene = bpy.context.scene
	obj = bpy.data.objects.new(job["id"], mesh)
	scene.collection.objects.link(obj)
	tris = sum(len(p.vertices) - 2 for p in mesh.polygons)
	if tris > budget:
		decimate(obj, max(budget / float(tris) * 0.98, 0.05))
		mesh = obj.data
		tris = sum(len(p.vertices) - 2 for p in mesh.polygons)
		steps.append("decimate=%d" % tris)
	stats["budget_steps"] = steps

	# Bake palette colours per source material.
	evaluator = NodeEval()
	palette = []
	categories = []
	colors = []
	for mat in materials:
		props = evaluator.material(mat)
		category = categorize(mat, props)
		color = bake_color(category, props)
		categories.append(CATEGORIES.index(category))
		colors.append(color)
		palette.append({"source": mat.name if mat else "", "category": category,
			"color_srgb": [round(linear_to_srgb(c), 3) for c in color],
			"roughness": round(props["rough"], 2), "metallic": round(props["metal"], 2)})
	source_index = np.empty(len(mesh.polygons), dtype=np.int32)
	mesh.polygons.foreach_get("material_index", source_index)
	source_index = np.clip(source_index, 0, max(len(materials) - 1, 0))
	used = sorted(set(np.asarray(categories, dtype=np.int32)[source_index].tolist())) if materials else [CATEGORIES.index("paint")]
	slot_of = {c: k for k, c in enumerate(used)}
	category_index = np.asarray([slot_of.get(categories[i], 0) for i in range(len(materials))], dtype=np.int32) if materials else np.zeros(1, np.int32)
	mesh.polygons.foreach_set("material_index", category_index[source_index])
	mesh.materials.clear()
	for c in used:
		mesh.materials.append(palette_material(CATEGORIES[c]))
	loop_totals = np.empty(len(mesh.polygons), dtype=np.int32)
	mesh.polygons.foreach_get("loop_total", loop_totals)
	color_table = np.asarray([list(c) + [1.0] for c in colors] or [[0.6, 0.6, 0.6, 1.0]], dtype=np.float32)
	loop_colors = np.repeat(color_table[source_index], loop_totals, axis=0)
	attribute = mesh.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
	attribute.data.foreach_set("color", loop_colors.ravel())
	mesh.color_attributes.active_color = attribute
	mesh.color_attributes.render_color_index = mesh.color_attributes.active_color_index

	mesh.shade_smooth()
	if hasattr(mesh, "set_sharp_from_angle"):
		mesh.set_sharp_from_angle(angle=SMOOTH_ANGLE)
	obj.location = (placement[0], placement[1], 0.0)

	rings = footprint(obj, placement)
	coords = np.empty(len(mesh.vertices) * 3, dtype=np.float64)
	mesh.vertices.foreach_get("co", coords)
	coords = coords.reshape(-1, 3)
	bounds = [[round(float(coords[:, k].min() + (placement[k] if k < 2 else 0.0)), 2),
		round(float(coords[:, k].max() + (placement[k] if k < 2 else 0.0)), 2)] for k in range(3)]

	for other in bpy.context.view_layer.objects:
		other.select_set(other == obj)
	bpy.context.view_layer.objects.active = obj
	glb = os.path.join(out_dir, job["id"] + ".glb")
	bpy.ops.export_scene.gltf(filepath=glb, export_format="GLB", use_selection=True,
		export_apply=False, export_yup=True, export_texcoords=False, export_normals=True,
		export_tangents=False, export_materials="EXPORT", export_vertex_color="ACTIVE",
		export_cameras=False, export_lights=False, export_animations=False,
		export_skins=False, export_morph=False, export_extras=False)

	stats.update({
		"frame": frame,
		"placement_m": placement,
		"triangles": tris,
		"vertices": len(mesh.vertices),
		"glb_bytes": os.path.getsize(glb),
		"bounds_m": bounds,
		"footprint_m": rings,
		"palette": palette,
		"surfaces": [CATEGORIES[c] for c in used],
		"seconds": round(time.time() - started, 1),
	})
	stats["dropped_objects"] = {k: {"count": len(v), "sample": sorted(v)[:12]}
		for k, v in stats.get("dropped_objects", {}).items()}
	with open(os.path.join(out_dir, job["id"] + ".json"), "w") as handle:
		json.dump(stats, handle, indent="\t")
	log("%s: %d tris, %d verts, %.2f MB, %s, %.1fs" % (job["id"], tris, len(mesh.vertices),
		stats["glb_bytes"] / 1048576.0, ",".join(stats["surfaces"]), stats["seconds"]))


def main():
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	if not argv:
		raise SystemExit("usage: blender --background --python blender_export.py -- JOB.json")
	with open(argv[0]) as handle:
		job = json.load(handle)
	failures = 0
	for building in job["buildings"]:
		log("exporting", building["id"])
		try:
			export_building(building, job["out_dir"], int(job.get("budget", 18000)), bool(job.get("keep_site", False)),
				job.get("roads"), float(job.get("road_reach_m", 0.0)))
		except Exception as error:
			import traceback
			traceback.print_exc()
			log("FAILED", building["id"], error)
			failures += 1
			with open(os.path.join(job["out_dir"], building["id"] + ".error"), "w") as handle:
				handle.write("%s\n" % error)
	sys.exit(1 if failures else 0)


if __name__ == "__main__":
	main()
