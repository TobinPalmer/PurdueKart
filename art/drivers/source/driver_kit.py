"""Procedural character toolkit for the Campus Circuit drivers (Blender 5.2+).

Shapes are authored in driver space with Godot axes: +X is the driver's left,
+Y is up and +Z is forward. Every part starts as a quad cage that is smoothed
with a Catmull-Clark subdivision surface before export, so the GLBs ship
smooth meshes without live modifiers. Colours live in a per-corner colour
attribute and each face uses one of a few shared finishes, which keeps every
driver at six materials or fewer (five finishes plus skin). The meshes carry no
UVs; the only image texture is the knit normal map that driver_matte.tres
projects triplanar onto cloth.
"""
from math import pi, sin, cos, sqrt
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

HEAD = np.array((0.0, .545, .055))
WHEEL_SHOULDER = np.array((-.17, .214, .020))  # WheelArm pivot, the driver's right shoulder.
CARRY_SHOULDER = np.array((.17, .214, .020))  # CarryArm pivot, the driver's left shoulder.
CARRY_SOCKET = np.array((.137, .162, .456))
WHEEL_CENTER = np.array((0.0, .088, .497))
WHEEL_TILT = .31 * pi
RIM = .141
UP = np.array((0.0, 1.0, 0.0))

FINISHES = {
    "matte": {"roughness": .8, "metallic": 0.0},
    "satin": {"roughness": .5, "metallic": 0.0},
    # Skull, nose, ears, neck and bare hands; driver_skin.tres adds rim light and a
    # little subsurface scattering in Godot.
    "skin": {"roughness": .55, "metallic": 0.0},
    "gloss": {"roughness": .26, "metallic": 0.0},
    "eye": {"roughness": .08, "metallic": 0.0},
    "metal": {"roughness": .3, "metallic": .85},
}


# ---------------------------------------------------------------------------
# Small math helpers


def rgb(code):
    """Hex sRGB string to a linear RGB numpy triple."""
    if not isinstance(code, str):
        return np.asarray(code, float)
    code = code.lstrip("#")
    c = np.array([int(code[i:i + 2], 16) / 255 for i in (0, 2, 4)])
    return np.where(c < .04045, c / 12.92, ((c + .055) / 1.055) ** 2.4)


def norm(v):
    v = np.asarray(v, float)
    n = np.linalg.norm(v, axis=-1, keepdims=True)
    return v / np.maximum(n, 1e-12)


def Rx(a):
    c, s = cos(a), sin(a)
    return np.array(((1, 0, 0), (0, c, -s), (0, s, c)))


def Ry(a):
    c, s = cos(a), sin(a)
    return np.array(((c, 0, s), (0, 1, 0), (-s, 0, c)))


def Rz(a):
    c, s = cos(a), sin(a)
    return np.array(((c, -s, 0), (s, c, 0), (0, 0, 1)))


def rot(yaw=0.0, pitch=0.0, roll=0.0):
    """Yaw about +Y, then pitch about +X (positive tips +Y toward +Z), then roll about +Z."""
    return Ry(yaw) @ Rx(pitch) @ Rz(roll)


def basis(forward, up=UP):
    """Rotation whose local +Z is `forward` and local +Y is as close to `up` as possible."""
    z = norm(forward)
    x = norm(np.cross(up, z))
    y = np.cross(z, x)
    return np.column_stack((x, y, z))


def smoothstep(a, b, x):
    t = np.clip((np.asarray(x, float) - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def mix(a, b, t):
    t = np.asarray(t, float)[..., None]
    return np.asarray(a) * (1 - t) + np.asarray(b) * t


def catmull(points, samples):
    """Uniform Catmull-Rom spline through control points, sampled evenly by parameter."""
    p = np.asarray(points, float)
    if len(p) == 2:
        t = np.linspace(0, 1, samples)[:, None]
        return p[0] * (1 - t) + p[1] * t
    ext = np.vstack((2 * p[0] - p[1], p, 2 * p[-1] - p[-2]))
    segments = len(p) - 1
    out = []
    for s in np.linspace(0, segments, samples):
        i = min(int(s), segments - 1)
        t = s - i
        p0, p1, p2, p3 = ext[i], ext[i + 1], ext[i + 2], ext[i + 3]
        out.append(.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t
                         + (-p0 + 3 * p1 - 3 * p2 + p3) * t ** 3))
    return np.array(out)


def resample(values, samples):
    """Linearly resample a list of control values to `samples` entries."""
    v = np.asarray(values, float)
    src = np.linspace(0, 1, len(v))
    dst = np.linspace(0, 1, samples)
    if v.ndim == 1:
        return np.interp(dst, src, v)
    return np.column_stack([np.interp(dst, src, v[:, k]) for k in range(v.shape[1])])


# ---------------------------------------------------------------------------
# Geometry container


class Geo:
    """Polygon mesh in driver space with an integer tag per face (palette slot)."""

    def __init__(self, V, F, tags=None):
        self.V = np.asarray(V, float).reshape(-1, 3)
        self.F = [tuple(int(i) for i in f) for f in F]
        self.tags = np.zeros(len(self.F), int) if tags is None else np.asarray(tags, int).reshape(-1)
        if len(self.tags) == 1 and len(self.F) > 1:
            self.tags = np.full(len(self.F), int(self.tags[0]))

    def copy(self):
        return Geo(self.V.copy(), list(self.F), self.tags.copy())

    def moved(self, offset):
        return Geo(self.V + np.asarray(offset, float), self.F, self.tags)

    def turned(self, matrix, pivot=(0, 0, 0)):
        pivot = np.asarray(pivot, float)
        return Geo((self.V - pivot) @ np.asarray(matrix).T + pivot, self.F, self.tags)

    def warped(self, fn):
        return Geo(fn(self.V.copy()), self.F, self.tags)

    def tagged(self, tag):
        return Geo(self.V, self.F, np.full(len(self.F), tag))

    def flipped(self):
        return Geo(self.V, [tuple(reversed(f)) for f in self.F], self.tags)

    def mirrored(self):
        """Mirror across the YZ plane (driver left/right)."""
        return Geo(self.V * (-1, 1, 1), [tuple(reversed(f)) for f in self.F], self.tags)

    def volume(self):
        total = 0.0
        V = self.V
        for f in self.F:
            a = V[f[0]]
            for i in range(1, len(f) - 1):
                total += np.dot(a, np.cross(V[f[i]], V[f[i + 1]]))
        return total / 6

    def outward(self):
        return self.flipped() if self.volume() < 0 else self

    def triangles(self):
        return sum(len(f) - 2 for f in self.F)

    def normals(self):
        """Area weighted vertex normals."""
        N = np.zeros_like(self.V)
        V = self.V
        for f in self.F:
            for i in range(1, len(f) - 1):
                n = np.cross(V[f[i]] - V[f[0]], V[f[i + 1]] - V[f[0]])
                N[f[0]] += n
                N[f[i]] += n
                N[f[i + 1]] += n
        return norm(N)

    @staticmethod
    def join(geos):
        V, F, T = [], [], []
        offset = 0
        for g in geos:
            V.append(g.V)
            F.extend(tuple(i + offset for i in f) for f in g.F)
            T.append(g.tags)
            offset += len(g.V)
        return Geo(np.vstack(V), F, np.concatenate(T))


# ---------------------------------------------------------------------------
# Primitive cages


def quad_sphere(n):
    """Unit cube-sphere with n x n quads per cube face (outward winding)."""
    index = {}
    verts = []
    faces = []

    def vid(key):
        if key not in index:
            index[key] = len(verts)
            verts.append(key)
        return index[key]

    for axis in range(3):
        u_axis, v_axis = ((1, 2), (2, 0), (0, 1))[axis]
        for side in (0, n):
            for a in range(n):
                for b in range(n):
                    quad = []
                    for da, db in ((0, 0), (1, 0), (1, 1), (0, 1)):
                        p = [0, 0, 0]
                        p[axis] = side
                        p[u_axis] = a + da
                        p[v_axis] = b + db
                        quad.append(vid(tuple(p)))
                    if side == 0:
                        quad.reverse()
                    faces.append(quad)
    V = np.array(verts, float) * 2 / n - 1
    x, y, z = V[:, 0], V[:, 1], V[:, 2]
    x2, y2, z2 = x * x, y * y, z * z
    S = np.column_stack((x * np.sqrt(1 - y2 / 2 - z2 / 2 + y2 * z2 / 3),
                         y * np.sqrt(1 - z2 / 2 - x2 / 2 + z2 * x2 / 3),
                         z * np.sqrt(1 - x2 / 2 - y2 / 2 + x2 * y2 / 3)))
    return norm(S), faces


def blob(center, radii, n=4, turn=None, exps=None, bumps=(), warp=None, tag=0):
    """Deformed (super)ellipsoid.

    bumps: (local_direction, amount, width) radial swells; width is in units of
    sqrt(1 - cos(angle)). warp(P) edits local, scaled coordinates before turning.
    """
    D, F = quad_sphere(n)
    P = D.copy()
    if exps is not None:
        e = np.asarray(exps, float)
        P = np.sign(D) * np.abs(D) ** (2 / e)
    scale = np.ones(len(D))
    for direction, amount, width in bumps:
        d = norm(direction)
        scale += amount * np.exp(-(1 - D @ d) / (width * width))
    P = P * scale[:, None] * np.asarray(radii, float)
    if warp is not None:
        P = warp(P)
    if turn is not None:
        P = P @ np.asarray(turn).T
    return Geo(P + np.asarray(center, float), F, [tag])


def ring(center, u, v, ru, rv, K, e=2.0, phase=0.0, radial=None):
    t = phase + 2 * pi * np.arange(K) / K
    c, s = np.cos(t), np.sin(t)
    cu = np.sign(c) * np.abs(c) ** (2 / e)
    sv = np.sign(s) * np.abs(s) ** (2 / e)
    r = np.ones(K) if radial is None else radial(t)
    return (np.asarray(center, float) + np.outer(cu * ru * r, u) + np.outer(sv * rv * r, v))


def loft(rings, cap_start=True, cap_end=True, tags=None, start_pole=None, end_pole=None,
         orient=True):
    """Quads between consecutive rings plus optional fan caps.

    tags: None, an int, a list per band (len(rings) - 1) or a function (band, segment).
    """
    rings = [np.asarray(r, float) for r in rings]
    K = len(rings[0])
    V = list(np.vstack(rings))
    F, T = [], []

    def tag_of(i, j):
        if tags is None:
            return 0
        if callable(tags):
            return tags(i, j)
        if isinstance(tags, (int, np.integer)):
            return int(tags)
        return tags[min(i, len(tags) - 1)]

    for i in range(len(rings) - 1):
        for j in range(K):
            a = i * K + j
            b = i * K + (j + 1) % K
            F.append((a, b, b + K, a + K))
            T.append(tag_of(i, j))
    if cap_start:
        pole = rings[0].mean(0) if start_pole is None else np.asarray(start_pole, float)
        V.append(pole)
        p = len(V) - 1
        for j in range(K):
            F.append((p, (j + 1) % K, j))
            T.append(tag_of(0, j))
    if cap_end:
        pole = rings[-1].mean(0) if end_pole is None else np.asarray(end_pole, float)
        V.append(pole)
        p = len(V) - 1
        base = (len(rings) - 1) * K
        for j in range(K):
            F.append((p, base + j, base + (j + 1) % K))
            T.append(tag_of(len(rings) - 2, j))
    geo = Geo(np.array(V), F, T)
    return geo.outward() if orient and cap_start and cap_end else geo


def frames(points, up=UP):
    """Parallel transport frames (tangent, normal, binormal) along a polyline."""
    P = np.asarray(points, float)
    T = np.gradient(P, axis=0)
    T = norm(T)
    N = np.zeros_like(P)
    n = np.asarray(up, float) - np.dot(up, T[0]) * T[0]
    if np.linalg.norm(n) < 1e-6:
        n = np.cross(T[0], (1, 0, 0))
    N[0] = norm(n)
    for i in range(1, len(P)):
        n = N[i - 1] - np.dot(N[i - 1], T[i]) * T[i]
        N[i] = norm(n)
    B = np.cross(T, N)
    return T, N, B


def tube(points, radii, K=12, up=UP, e=2.0, tags=None, ends=(True, True), dome=2, twist=None,
         normals=None):
    """Swept tube along a polyline.

    radii: scalar, (M,) or (M, 2) (radius along the transported normal, radius along
    the binormal). ends: round each end with `dome` extra rings and a pole.
    normals: optional (M, 3) directions used as the section normal instead of
    parallel transport (for straps and brows lying on a surface).
    """
    P = np.asarray(points, float)
    M = len(P)
    R = np.asarray(radii, float)
    if R.ndim == 0:
        R = np.full((M, 2), float(R))
    elif R.ndim == 1:
        R = np.column_stack((R, R))
    T, N, B = frames(P, up)
    if normals is not None:
        n = np.asarray(normals, float)
        N = norm(n - (n * T).sum(1)[:, None] * T)
        B = np.cross(T, N)
    if twist is not None:
        angles = resample(twist, M) if np.ndim(twist) else np.full(M, float(twist))
        c, s = np.cos(angles)[:, None], np.sin(angles)[:, None]
        N, B = N * c + B * s, B * c - N * s
    rings = []
    ring_tags = []
    base_tags = (np.zeros(M - 1, int) if tags is None else
                 (np.full(M - 1, tags) if np.ndim(tags) == 0 else np.asarray(tags)))
    start_pole = end_pole = None
    if ends[0]:
        for k in range(dome, 0, -1):
            a = k / (dome + 1) * pi / 2
            rings.append(ring(P[0] - T[0] * R[0].mean() * sin(a) * .9, N[0], B[0],
                              R[0, 0] * cos(a), R[0, 1] * cos(a), K, e))
            ring_tags.append(base_tags[0])
        start_pole = P[0] - T[0] * R[0].mean() * .9
    for i in range(M):
        rings.append(ring(P[i], N[i], B[i], R[i, 0], R[i, 1], K, e))
        ring_tags.append(base_tags[min(i, M - 2)])
    if ends[1]:
        for k in range(1, dome + 1):
            a = k / (dome + 1) * pi / 2
            rings.append(ring(P[-1] + T[-1] * R[-1].mean() * sin(a) * .9, N[-1], B[-1],
                              R[-1, 0] * cos(a), R[-1, 1] * cos(a), K, e))
            ring_tags.append(base_tags[-1])
        end_pole = P[-1] + T[-1] * R[-1].mean() * .9
    return loft(rings, True, True, ring_tags[:-1], start_pole, end_pole)


def lathe(profile, K=24, center=(0, 0, 0), sx=1.0, sz=1.0, turn=None, tags=None, phase=0.0,
          radial=None, cap_bottom=True, cap_top=True):
    """Surface of revolution about local +Y; profile is [(radius, height), ...] bottom to top."""
    rings = []
    for r, h in profile:
        rings.append(ring((0, h, 0), (sx, 0, 0), (0, 0, sz), r, r, K, 2.0, phase, radial))
    geo = loft(rings, cap_bottom, cap_top, tags)
    if turn is not None:
        geo = geo.turned(turn)
    return geo.moved(center)


# ---------------------------------------------------------------------------
# Surfaces and decals


class Surface:
    """Ray-castable final surface used to seat decals and accessories."""

    def __init__(self, geo):
        self.geo = geo
        self.normals = geo.normals()
        self.tree = BVHTree.FromPolygons([Vector(v) for v in geo.V], geo.F)

    def _smooth_normal(self, index, location):
        face = self.geo.F[index]
        pts = self.geo.V[list(face)]
        w = 1 / (np.linalg.norm(pts - location, axis=1) + 1e-5)
        return norm((self.normals[list(face)] * w[:, None]).sum(0))

    def cast(self, origin, direction, far=1.0):
        """First hit along direction from origin: (point, smooth normal) or (None, None)."""
        o = Vector(np.asarray(origin, float))
        d = Vector(norm(direction))
        hit, _normal, index, _dist = self.tree.ray_cast(o, d, far)
        if hit is None:
            return None, None
        p = np.array(hit)
        return p, self._smooth_normal(index, p)

    def nearest(self, point):
        hit, _normal, index, _dist = self.tree.find_nearest(Vector(np.asarray(point, float)))
        p = np.array(hit)
        return p, self._smooth_normal(index, p)

    def seat(self, point, direction):
        """Project a point onto the surface by casting from outside along -direction."""
        direction = norm(direction)
        p, n = self.cast(np.asarray(point) + direction * .5, -direction, 1.5)
        if p is None:
            return self.nearest(point)
        return p, n

    def inside(self, points, margin=0.0):
        out = []
        for p in np.asarray(points, float):
            hit, normal, _index, _dist = self.tree.find_nearest(Vector(p))
            out.append(np.dot(p - np.array(hit), np.array(normal)) < -margin)
        return np.array(out)


def disk(rings, segments, boundary, center_tag=0):
    """Polar 2D grid: returns (uv (N,2), faces, ring_fraction (N,)).

    boundary(t) -> (x, y) point on the outline for angle t in [0, 2pi).
    """
    t = 2 * pi * np.arange(segments) / segments
    outline = np.array([boundary(a) for a in t])
    uv = [np.zeros(2)]
    frac = [0.0]
    for k in range(1, rings + 1):
        f = k / rings
        for j in range(segments):
            uv.append(outline[j] * f)
            frac.append(f)
    faces = []
    for j in range(segments):
        faces.append((0, 1 + j, 1 + (j + 1) % segments))
    for k in range(1, rings):
        a0 = 1 + (k - 1) * segments
        a1 = 1 + k * segments
        for j in range(segments):
            j1 = (j + 1) % segments
            faces.append((a0 + j, a1 + j, a1 + j1, a0 + j1))
    return np.array(uv), faces, np.array(frac)


def ellipse(rx, ry, cx=0.0, cy=0.0, squash_low=1.0, power=2.0):
    """Outline function for disk(); squash_low < 1 flattens the lower half."""
    def boundary(t):
        c, s = cos(t), sin(t)
        x = np.sign(c) * abs(c) ** (2 / power) * rx
        y = np.sign(s) * abs(s) ** (2 / power) * ry * (squash_low if s < 0 else 1.0)
        return np.array((cx + x, cy + y))
    return boundary


def strip(curve, widths, across=2):
    """2D ribbon along a polyline: returns (uv, faces); widths per curve point."""
    C = np.asarray(curve, float)
    W = np.asarray(widths, float)
    tangent = np.gradient(C, axis=0)
    tangent /= np.maximum(np.linalg.norm(tangent, axis=1, keepdims=True), 1e-9)
    normal = np.column_stack((-tangent[:, 1], tangent[:, 0]))
    uv = []
    for i in range(len(C)):
        for k in range(across + 1):
            f = k / across - .5
            uv.append(C[i] + normal[i] * W[i] * f)
    faces = []
    for i in range(len(C) - 1):
        for k in range(across):
            a = i * (across + 1) + k
            faces.append((a, a + 1, a + across + 2, a + across + 1))
    return np.array(uv), faces


class Decal:
    """Local tangent frame on a surface for wrapping flat 2D shapes."""

    def __init__(self, surface, point, direction, up=UP, spin=0.0):
        self.surface = surface
        self.center, n = surface.seat(point, direction)
        self.n = norm(np.asarray(direction, float) * .5 + n * .5)
        u = norm(np.cross(up, self.n))
        v = np.cross(self.n, u)
        c, s = cos(spin), sin(spin)
        self.u, self.v = u * c + v * s, v * c - u * s

    def wrap(self, uv, lift):
        """uv (N,2) in metres; lift scalar or (N,) offset along the surface normal."""
        uv = np.asarray(uv, float)
        lift = np.broadcast_to(np.asarray(lift, float), (len(uv),))
        out = []
        for (a, b), h in zip(uv, lift):
            seed = self.center + self.u * a + self.v * b
            p, n = self.surface.cast(seed + self.n * .3, -self.n, .6)
            if p is None:
                p, n = self.surface.nearest(seed)
            out.append(p + n * h)
        return np.array(out)

    def point(self, a, b, lift=0.0):
        return self.wrap([(a, b)], lift)[0]


# ---------------------------------------------------------------------------
# Subdivision through Blender


def to_blender(V):
    V = np.asarray(V, float)
    return np.column_stack((V[:, 0], -V[:, 2], V[:, 1]))


def from_blender(V):
    V = np.asarray(V, float)
    return np.column_stack((V[:, 0], V[:, 2], -V[:, 1]))


def _mesh_from_geo(name, geo):
    me = bpy.data.meshes.new(name)
    me.from_pydata(to_blender(geo.V).tolist(), [], [list(f) for f in geo.F])
    attr = me.attributes.new("tag", "INT", "FACE")
    attr.data.foreach_set("value", geo.tags.astype(np.int32))
    me.update()
    return me


def _geo_from_mesh(me):
    V = np.empty(len(me.vertices) * 3)
    me.vertices.foreach_get("co", V)
    starts = np.empty(len(me.polygons), np.int32)
    totals = np.empty(len(me.polygons), np.int32)
    me.polygons.foreach_get("loop_start", starts)
    me.polygons.foreach_get("loop_total", totals)
    loops = np.empty(len(me.loops), np.int32)
    me.loops.foreach_get("vertex_index", loops)
    F = [tuple(loops[s:s + t]) for s, t in zip(starts, totals)]
    tags = np.zeros(len(F), np.int32)
    if "tag" in me.attributes:
        me.attributes["tag"].data.foreach_get("value", tags)
    return Geo(from_blender(V.reshape(-1, 3)), F, tags)


def subdivide(geo, levels=1, creases=None):
    """Catmull-Clark smooth a cage; face tags follow their parent faces."""
    if levels <= 0:
        return geo
    me = _mesh_from_geo("cage", geo)
    if creases:
        lookup = {tuple(sorted((e.vertices[0], e.vertices[1]))): e.index for e in me.edges}
        values = np.zeros(len(me.edges), np.float32)
        for (a, b), w in creases:
            idx = lookup.get(tuple(sorted((a, b))))
            if idx is not None:
                values[idx] = w
        attr = me.attributes.new("crease_edge", "FLOAT", "EDGE")
        attr.data.foreach_set("value", values)
    obj = bpy.data.objects.new("cage", me)
    bpy.context.scene.collection.objects.link(obj)
    mod = obj.modifiers.new("smooth", "SUBSURF")
    mod.levels = levels
    mod.render_levels = levels
    mod.quality = 4
    mod.boundary_smooth = "ALL"
    mod.use_limit_surface = True
    depsgraph = bpy.context.evaluated_depsgraph_get()
    smooth = bpy.data.meshes.new_from_object(obj.evaluated_get(depsgraph))
    out = _geo_from_mesh(smooth)
    bpy.data.objects.remove(obj, do_unlink=True)
    bpy.data.meshes.remove(me)
    bpy.data.meshes.remove(smooth)
    return out


# ---------------------------------------------------------------------------
# Character assembly and export


class Part:
    def __init__(self, pivot, geo, colors, finishes, name, vertex_colors=None):
        self.pivot = pivot
        self.geo = geo
        self.colors = colors
        self.finishes = finishes
        self.name = name
        self.vertex_colors = vertex_colors


class Character:
    """Collects smoothed parts per rig pivot and writes the runtime GLB."""

    def __init__(self, slug, title, eyes_center=None, head=HEAD):
        self.slug = slug
        self.title = title
        self.parts = []
        self.head = np.asarray(head, float)
        self.eyes_center = None if eyes_center is None else np.asarray(eyes_center, float)
        self.extra_nodes = {}
        # Per-character rig pivots (e.g. shoulders moved to the visual shoulder); the
        # defaults keep the shared contract.
        self.pivots = {}
        # Parts that receive baked occlusion but do not cast it (see bake_occlusion).
        self.ao_cast_skip = {"nose"}
        # Per-part occlusion strength (the rest use bake_occlusion's default): skin stays
        # light so faces and necks do not go muddy under the skin material's scattering.
        self.ao_strength = {"skull": .15, "nose": .15, "ear": .15, "neck": .15}

    def add(self, pivot, cage, colors, finishes="satin", levels=1, name="part", creases=None):
        """Smooth a cage and store it. colors/finishes: one entry or a list indexed by tag."""
        geo = subdivide(cage, levels, creases)
        if not isinstance(colors, (list, tuple)):
            colors = [colors]
        if isinstance(finishes, str):
            finishes = [finishes]
        part = Part(pivot, geo, list(colors), list(finishes), name)
        self.parts.append(part)
        return geo

    def add_final(self, pivot, geo, colors, finishes="satin", name="part", vertex_colors=None):
        """Store geometry that is already final (decals, small accessories)."""
        if not isinstance(colors, (list, tuple)):
            colors = [colors]
        if isinstance(finishes, str):
            finishes = [finishes]
        self.parts.append(Part(pivot, geo, list(colors), list(finishes), name, vertex_colors))
        return geo

    def mirror_add(self, pivot_for_side, cage, colors, finishes="satin", levels=1, name="part"):
        """Add a cage authored on the driver's left (+X) and its mirror on the right."""
        left = self.add(pivot_for_side(1), cage, colors, finishes, levels, name)
        right = self.parts[-1].geo.mirrored()
        self.add_final(pivot_for_side(-1), right, colors, finishes, name)
        return left, right

    def cull(self, part_names, occluder, margin=.003):
        """Drop faces of named parts that are fully hidden inside an occluder surface."""
        for part in self.parts:
            if part.name not in part_names:
                continue
            hidden = occluder.inside(part.geo.V, margin)
            keep = [i for i, f in enumerate(part.geo.F) if not all(hidden[list(f)])]
            if len(keep) == len(part.geo.F):
                continue
            used = sorted({v for i in keep for v in part.geo.F[i]})
            remap = {v: k for k, v in enumerate(used)}
            part.geo = Geo(part.geo.V[used], [tuple(remap[v] for v in part.geo.F[i]) for i in keep],
                           part.geo.tags[keep])
            if part.vertex_colors is not None:
                part.vertex_colors = part.vertex_colors[used]

    def scale_parts(self, factor, about, lift=(0.0, 0.0, 0.0), pivots=None, names=None):
        """Scale the selected parts about a point, then move them by `lift`.

        Parts are selected by pivot and/or part name (None matches all). Lets a character
        be authored at a common size and then pushed to its own chibi proportion. Callable
        colours keep sampling their authored positions. When selecting whole pivots, the
        Eyes node and extra nodes parented to them follow.
        """
        about = np.asarray(about, float)
        factor = np.broadcast_to(np.asarray(factor, float), (3,))
        lift = np.asarray(lift, float)

        def moved(P):
            return about + (np.asarray(P, float) - about) * factor + lift

        def authored(spec):
            if not callable(spec):
                return spec
            return lambda P: spec(about + (np.asarray(P, float) - lift - about) / factor)

        for part in self.parts:
            if (pivots is None or part.pivot in pivots) and (names is None or part.name in names):
                part.geo = Geo(moved(part.geo.V), part.geo.F, part.geo.tags)
                part.colors = [authored(c) for c in part.colors]
        if names is not None or pivots is None:
            return
        if self.eyes_center is not None and "Eyes" in pivots:
            self.eyes_center = moved(self.eyes_center)
        for name, (parent, point) in list(self.extra_nodes.items()):
            if parent in pivots:
                self.extra_nodes[name] = (parent, moved(point))

    def scale_pivots(self, factor, pivots=("Head", "Eyes"), about=None, lift=(0.0, 0.0, 0.0)):
        """Scale every part on `pivots` about a point (default: the Head pivot), then lift."""
        self.scale_parts(factor, self.head if about is None else about, lift, pivots=pivots)

    def bounds(self, name, pivot=None):
        """Axis-aligned bounds (min, max) of every part called `name`."""
        V = [p.geo.V for p in self.parts if p.name == name and (pivot is None or p.pivot == pivot)]
        if not V:
            return None
        V = np.vstack(V)
        return V.min(0), V.max(0)

    def triangles(self):
        return sum(p.geo.triangles() for p in self.parts)

    def report(self):
        groups = {}
        for p in self.parts:
            groups[p.pivot] = groups.get(p.pivot, 0) + p.geo.triangles()
        finishes = sorted({f for p in self.parts for f in p.finishes})
        return groups, finishes

    # -- export -------------------------------------------------------------

    def _pivot_points(self):
        points = {
            "Body": np.zeros(3),
            "Head": HEAD.copy(),
            "WheelArm": WHEEL_SHOULDER.copy(),
            "CarryArm": CARRY_SHOULDER.copy(),
        }
        points.update({name: np.asarray(p, float).copy() for name, p in self.pivots.items()})
        if self.eyes_center is not None:
            points["Eyes"] = self.eyes_center.copy()
        return points

    def build(self, collection, materials, ao=None):
        """Create the Blender rig and meshes inside `collection`; returns the root object."""
        points = self._pivot_points()

        def empty(name, point, parent=None, parent_point=np.zeros(3)):
            obj = bpy.data.objects.new(name, None)
            collection.objects.link(obj)
            obj.empty_display_size = .06
            local = np.asarray(point, float) - parent_point
            obj.location = Vector(to_blender(local[None])[0])
            if parent is not None:
                obj.parent = parent
            return obj

        root = empty("DriverRig", np.zeros(3))
        nodes = {
            "Body": empty("Body", points["Body"], root),
            "Head": empty("Head", points["Head"], root),
            "WheelArm": empty("WheelArm", points["WheelArm"], root),
            "CarryArm": empty("CarryArm", points["CarryArm"], root),
        }
        if "Eyes" in points:
            nodes["Eyes"] = empty("Eyes", points["Eyes"], nodes["Head"], points["Head"])
        empty("CarrySocket", CARRY_SOCKET, nodes["CarryArm"], points["CarryArm"])
        for name, (parent, point) in self.extra_nodes.items():
            parent_point = points[parent]
            nodes[name] = empty(name, point, nodes[parent], parent_point)
            points[name] = np.asarray(point, float)

        for pivot in ("Body", "Head", "Eyes", "WheelArm", "CarryArm", *self.extra_nodes):
            parts = [p for p in self.parts if p.pivot == pivot]
            if not parts:
                continue
            V, F, colors, finish_names, strengths = [], [], [], [], []
            offset = 0
            for part in parts:
                geo = part.geo
                V.append(geo.V)
                strengths.append(np.full(len(geo.V), self.ao_strength.get(part.name, np.nan)))
                for fi, f in enumerate(geo.F):
                    F.append([i + offset for i in f])
                    tag = int(geo.tags[fi])
                    spec = part.colors[min(tag, len(part.colors) - 1)]
                    finish = part.finishes[min(tag, len(part.finishes) - 1)]
                    finish_names.append(finish)
                    if part.vertex_colors is not None:
                        colors.append(part.vertex_colors[list(f)])
                    elif callable(spec):
                        colors.append(spec(geo.V[list(f)]))
                    else:
                        colors.append(np.tile(rgb(spec), (len(f), 1)))
                offset += len(geo.V)
            V = np.vstack(V)
            corner_colors = np.vstack(colors)
            if ao is not None:
                shade = ao(pivot, V, F, np.concatenate(strengths))
                corner_colors = corner_colors * (shade if shade.ndim == 2 else shade[:, None])
            local = V - points[pivot]
            me = bpy.data.meshes.new(f"{pivot}Geometry")
            me.from_pydata(to_blender(local).tolist(), [], F)
            used = sorted(set(finish_names), key=list(FINISHES).index)
            for name in used:
                me.materials.append(materials[name])
            me.polygons.foreach_set("material_index", np.array([used.index(n) for n in finish_names], np.int32))
            me.polygons.foreach_set("use_smooth", np.ones(len(F), bool))
            attr = me.color_attributes.new("Color", "FLOAT_COLOR", "CORNER")
            rgba = np.column_stack((corner_colors, np.ones(len(corner_colors))))
            attr.data.foreach_set("color", rgba.astype(np.float32).ravel())
            me.color_attributes.active_color = attr
            me.update()
            obj = bpy.data.objects.new(f"{pivot}Geometry", me)
            collection.objects.link(obj)
            obj.parent = nodes[pivot]
        return root


def shared_materials():
    materials = {}
    for name, spec in FINISHES.items():
        mat = bpy.data.materials.get(f"Driver {name}") or bpy.data.materials.new(f"Driver {name}")
        mat.use_nodes = True
        tree = mat.node_tree
        shader = tree.nodes.get("Principled BSDF")
        shader.inputs["Base Color"].default_value = (1, 1, 1, 1)
        shader.inputs["Roughness"].default_value = spec["roughness"]
        shader.inputs["Metallic"].default_value = spec["metallic"]
        attribute = next((n for n in tree.nodes if n.bl_idname == "ShaderNodeVertexColor"), None)
        attribute = attribute or tree.nodes.new("ShaderNodeVertexColor")
        attribute.layer_name = "Color"
        attribute.location = (-320, 260)
        tree.links.new(attribute.outputs["Color"], shader.inputs["Base Color"])
        mat.diffuse_color = (.8, .8, .8, 1)
        mat.roughness = spec["roughness"]
        mat.metallic = spec["metallic"]
        # Every part is a closed or outward-facing shell, so ship single-sided materials.
        mat.use_backface_culling = True
        mat.use_fake_user = True
        materials[name] = mat
    return materials


def export_glb(collection, root, path):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in collection.objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = root
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", use_selection=True,
                              export_cameras=False, export_lights=False, export_apply=False,
                              export_vertex_color="MATERIAL", export_all_vertex_colors=False,
                              export_normals=True, export_tangents=False, export_yup=True)


def reset_scene():
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for collection in list(bpy.data.collections):
        bpy.data.collections.remove(collection)
    for mesh in list(bpy.data.meshes):
        bpy.data.meshes.remove(mesh)
    bpy.data.orphans_purge(do_recursive=True)


# ---------------------------------------------------------------------------
# Ambient occlusion baked into vertex colours


def bake_occlusion(character, strength=.45, rays=14, distance=.09, skip=("Eyes",), cast_skip=None,
                   tint=(.8, 1.0, 1.12)):
    """Return an ao(pivot, V, F) callback that darkens creases using all parts.

    Parts named in cast_skip (default: the character's ao_cast_skip, e.g. a nose that
    would smudge the lip) receive occlusion but do not cast it. tint scales the darkening
    per channel so creases fall off warm instead of grey.
    """
    cast_skip = set(getattr(character, "ao_cast_skip", ()) if cast_skip is None else cast_skip)
    everything = Geo.join([p.geo for p in character.parts
                           if p.pivot not in skip and p.name not in cast_skip])
    tree = BVHTree.FromPolygons([Vector(v) for v in everything.V], everything.F)
    rng = np.random.default_rng(7)
    dirs = norm(rng.normal(size=(rays, 3)))
    tint = np.asarray(tint, float)

    def ao(pivot, V, F, strengths=None):
        if pivot in skip:
            return np.ones((sum(len(f) for f in F), 3))
        geo = Geo(V, F)
        N = geo.normals()
        occlusion = np.zeros(len(V))
        for i, (p, n) in enumerate(zip(V, N)):
            hits = 0
            weight = 0
            for d in dirs:
                cosine = np.dot(d, n)
                if cosine < 0:
                    d = -d
                    cosine = -cosine
                origin = Vector(p + n * .0025)
                hit = tree.ray_cast(origin, Vector(d), distance)
                if hit[0] is not None:
                    hits += cosine * (1 - hit[3] / distance) ** .5
                weight += cosine
            occlusion[i] = hits / max(weight, 1e-6)
        if strengths is None:
            strengths = np.full(len(V), strength)
        strengths = np.where(np.isnan(strengths), strength, strengths)
        dark = strengths * np.clip(occlusion * 1.4, 0, 1)
        shade = np.clip(1 - dark[:, None] * tint, 0, 1)
        return np.concatenate([shade[list(f)] for f in F])

    return ao
