"""Build the six original Campus Circuit bodies and export Godot-ready GLBs."""
from math import copysign, cos, pi, sin
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector

HERE = Path(__file__).resolve().parent
# Name, paint color, hood ring widths at four stations, hood heights, rear style.
DESIGNS = [
    ("gold-rush", "#e9aa2e", (.62, .55, .38, .20), (.65, .73, .62, .43), "split"),
    ("riptide", "#26bfc8", (.65, .54, .46, .27), (.62, .66, .56, .44), "fins"),
    ("redline", "#db454e", (.53, .58, .51, .40), (.72, .77, .67, .54), "duct"),
    ("afterglow", "#8366d5", (.67, .53, .42, .31), (.57, .57, .49, .38), "wing"),
    ("limewire", "#83bf58", (.61, .59, .52, .33), (.71, .73, .65, .46), "hoop"),
    ("silver-arrow", "#c8ccd0", (.48, .55, .38, .17), (.64, .69, .62, .43), "twin"),
]


def position(x, height, forward):
    return (x, -forward, height)


def linear_color(code):
    rgb = [int(code[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    return tuple(c / 12.92 if c < .04045 else ((c + .055) / 1.055) ** 2.4 for c in rgb)


def material(name, code, metallic=.0, roughness=.4, coat=.0, emission=.0):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*linear_color(code), 1.0)
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = mat.diffuse_color
    shader.inputs["Metallic"].default_value = metallic
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Coat Weight"].default_value = coat
    shader.inputs["Coat Roughness"].default_value = .22
    shader.inputs["Emission Color"].default_value = mat.diffuse_color
    shader.inputs["Emission Strength"].default_value = emission
    return mat


class Body:
    def __init__(self, index, name, paint):
        self.index = index
        self.name = name
        self.parts = []
        self.collection = bpy.data.collections.new(name)
        bpy.context.scene.collection.children.link(self.collection)
        self.paint = material(f"KartPaint_{index}", paint, .24, .27, .48)
        self.accent = material(f"KartAccent_{index}", "#e5d6b4", .32, .32)
        self.shade = material(f"KartShade_{index}", paint, .35, .43)
        self.shade.node_tree.nodes.get("Principled BSDF").inputs["Base Color"].default_value = (
            *(v * .37 for v in linear_color(paint)), 1.0)
        self.carbon = bpy.data.materials["Graphite"]
        self.steel = bpy.data.materials["Satin Alloy"]
        self.light = bpy.data.materials["Lamps"]
        self.tail = bpy.data.materials["Tail Lamps"]

    def assign(self, obj, name, mat):
        obj.name = name
        obj.data.materials.append(mat)
        for collection in list(obj.users_collection):
            collection.objects.unlink(obj)
        self.collection.objects.link(obj)
        self.parts.append(obj)
        return obj

    def loft(self, name, rings, mat, x=0.0, exponent=.68, sides=16):
        vertices = []
        for forward, half_width, base, crown in rings:
            for side in range(sides):
                angle = side * 2 * pi / sides
                cx, sy = cos(angle), sin(angle)
                vertices.append(position(
                    x + half_width * copysign(abs(cx) ** exponent, cx),
                    (base + crown) * .5 + (crown - base) * .5 * copysign(abs(sy) ** exponent, sy),
                    forward,
                ))
        faces = [tuple(range(sides - 1, -1, -1))]
        for ring in range(len(rings) - 1):
            for side in range(sides):
                at = ring * sides + side
                nxt = ring * sides + (side + 1) % sides
                faces.append((at, nxt, nxt + sides, at + sides))
        faces.append(tuple(range(len(vertices) - sides, len(vertices))))
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(vertices, [], faces)
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        bm.to_mesh(mesh)
        bm.free()
        for polygon in mesh.polygons:
            polygon.use_smooth = len(polygon.vertices) == 4
        obj = bpy.data.objects.new(name, mesh)
        return self.assign(obj, name, mat)

    def box(self, name, center, dimensions, mat, roundness=.02, yaw=0):
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=position(*center))
        obj = bpy.context.object
        obj.dimensions = position(dimensions[0], dimensions[1], -dimensions[2])
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        obj.rotation_euler.z = yaw
        bevel = obj.modifiers.new("Filleted edges", "BEVEL")
        bevel.width = roundness
        bevel.segments = 2
        bpy.ops.object.modifier_apply(modifier=bevel.name)
        return self.assign(obj, name, mat)

    def tube(self, name, start, end, radius, mat):
        a, b = Vector(position(*start)), Vector(position(*end))
        difference = b - a
        bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=radius, depth=difference.length, location=(a + b) / 2)
        obj = bpy.context.object
        obj.rotation_euler = difference.to_track_quat("Z", "Y").to_euler()
        for polygon in obj.data.polygons:
            polygon.use_smooth = len(polygon.vertices) == 4
        return self.assign(obj, name, mat)

    def make(self, widths, heights, rear_style):
        self.loft("Undertray", [
            (-1.36, .30, .25, .34), (-1.22, .67, .23, .43), (-.74, .72, .23, .45),
            (.13, .64, .23, .43), (.92, .65, .24, .41), (1.39, .39, .25, .37),
            (1.44, .14, .26, .34),
        ], self.carbon)
        stations = (.16, .44, .85, 1.26)
        self.loft("Front fairing", [(.07, widths[0] * .82, .36, heights[0] - .04)] +
                  [(z, width, .34 if i < 3 else .37, h)
                   for i, (z, width, h) in enumerate(zip(stations, widths, heights))] +
                  [(1.38, widths[-1] * .51, .37, .40)], self.paint,
                  exponent=.5 if self.index in (2, 3, 5) else .79)
        self.loft("Nose stripe", [
            (z, width * (.24 if self.index == 0 else .17), h - .021, h + .012)
            for z, width, h in zip(stations, widths, heights)
        ], self.accent, sides=12)
        self.loft("Rear shroud", [
            (-1.35, .30, .36, .50), (-1.24, .55, .39, .61), (-1.04, .64, .41, .73),
            (-.79, .48, .40, .73), (-.66, .34, .40, .58),
        ], self.paint)
        self.box("Seat base", (0, .50, -.24), (.62, .15, .70), self.carbon, .055)
        self.box("Seat back", (0, .70, -.59), (.56, .42, .14), self.carbon, .05)
        self.box("Rear grille", (0, .46, -1.31), (.55, .18, .08), self.carbon, .025)
        for line in range(5):
            self.box("Grille slat", (0, .402 + line * .024, -1.357), (.39, .009, .016), self.steel, .003)
        for side in (-1, 1):
            x = side * (.52 if self.index in (0, 3) else .55)
            pod_width = (.19, .23, .17, .19, .24, .18)[self.index]
            self.loft("Side pod", [
                (-.80, pod_width * .4, .36, .47), (-.64, pod_width, .32, .61),
                (-.37, pod_width, .33, .63), (.19, pod_width * .90, .34, .56),
                (.51, pod_width * .34, .37, .47),
            ], self.paint, x=x, exponent=.52 if self.index == 2 else .72)
            self.box("Sill runner", (side * .63, .343, -.08), (.119, .09, 1.01), self.shade, .028)
            self.box("Radiator inlet", (side * .655, .513, -.40), (.085, .119, .35), self.carbon, .025)
            for fin in range(3):
                self.box("Intake fin", (side * .701, .515, -.51 + fin * .10), (.018, .086, .012), self.steel, .004)
            self.box("Front lamp housing", (side * .41, .465, 1.11), (.245, .12, .22), self.carbon, .032, side * .22)
            self.box("Front lamp", (side * .42, .48, 1.20), (.180, .060, .075), self.light, .022, side * .22)
            self.box("Tail lamp housing", (side * .40, .53, -1.260), (.28, .13, .085), self.carbon, .035)
            self.box("Tail lamp", (side * .402, .538, -1.309), (.22, .055, .025), self.tail, .013)
            self.tube("Bumper stay", (side * .38, .35, -1.07), (side * .55, .36, -1.33), .037, self.steel)
        self.tube("Rear bumper", (-.56, .361, -1.34), (.56, .361, -1.34), .043, self.steel)
        self.rear_detail(rear_style)

    def rear_detail(self, style):
        if style == "split":
            for side in (-1, 1):
                self.loft("Split ducktail", [
                    (-1.31, .16, .71, .77), (-1.19, .22, .69, .76), (-.98, .17, .64, .68),
                ], self.accent, x=side * .34, sides=12)
        if style in ("fins", "twin"):
            for side in (-1, 1):
                self.loft("Swept fin", [
                    (-1.33, .032, .58, .74), (-1.05, .074, .57, .96 if style == "fins" else .84),
                    (-.77, .080, .55, .77), (-.58, .018, .52, .58),
                ], self.paint if style == "fins" else self.accent, x=side * .49, sides=12)
        if style == "duct":
            self.box("Upper intake", (0, .738, -.985), (.57, .19, .36), self.shade, .065)
            self.box("Intake mouth", (0, .761, -.794), (.42, .112, .06), self.carbon, .032)
        if style == "wing":
            for side in (-1, 1):
                self.tube("Wing stay", (side * .36, .55, -1.01), (side * .46, .87, -1.19), .032, self.steel)
            self.loft("Low foil", [
                (-1.38, .58, .869, .892), (-1.24, .65, .842, .900), (-1.10, .63, .838, .872),
            ], self.accent, sides=12)
        if style == "hoop":
            for side in (-1, 1):
                self.tube("Hoop upright", (side * .34, .63, -.93), (side * .24, .92, -1.02), .045, self.steel)
            self.tube("Hoop crossbar", (-.25, .921, -1.022), (.25, .921, -1.022), .045, self.steel)

    def finish(self):
        bpy.ops.object.select_all(action="DESELECT")
        for part in self.parts:
            part.select_set(True)
        bpy.context.view_layer.objects.active = self.parts[0]
        bpy.ops.object.join()
        obj = bpy.context.object
        obj.name = self.name
        bpy.context.scene.cursor.location = (0, 0, 0)
        bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
        for material_index in reversed(range(len(obj.data.materials))):
            if not any(face.material_index == material_index for face in obj.data.polygons):
                obj.data.materials.pop(index=material_index)
        bpy.ops.export_scene.gltf(filepath=str(HERE.parent / f"{self.name}.glb"),
                                  export_format="GLB", use_selection=True)
        # Space out the editable source so the roster can be inspected at once.
        obj.location = ((self.index % 3 - 1) * 3.2, (self.index // 3 - .5) * 4.1, 0)
        print(f"{self.name}: {len(obj.data.polygons)} faces, {len(obj.data.materials)} materials")


def main():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    bpy.data.orphans_purge(do_recursive=True)
    bpy.context.scene.name = "Campus Circuit Bodywork"
    material("Graphite", "#262a34", .22, .58)
    material("Satin Alloy", "#acbac6", .74, .31)
    material("Lamps", "#c8edff", .25, .24, emission=.6)
    material("Tail Lamps", "#ff5149", .14, .29, emission=1.3)
    for index, (name, paint, widths, heights, rear_style) in enumerate(DESIGNS):
        body = Body(index, name, paint)
        body.make(widths, heights, rear_style)
        body.finish()
    for area in bpy.context.screen.areas if bpy.context.screen else []:
        if area.type == "VIEW_3D":
            area.spaces.active.region_3d.view_distance = 15.0
            area.spaces.active.shading.color_type = "MATERIAL"
    bpy.ops.wm.save_as_mainfile(filepath=str(HERE / "kart-bodies.blend"), compress=True)


if __name__ == "__main__":
    main()
