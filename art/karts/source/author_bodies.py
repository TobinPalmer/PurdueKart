"""Build the six original Campus Circuit bodies and export Godot-ready GLBs."""
from math import copysign, cos, pi, sin
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector

HERE = Path(__file__).resolve().parent
# Name, paint, trim, hood widths at four stations, hood heights, body style.
DESIGNS = [
    ("gold-rush", "#e9aa2e", "#f0d8aa", (.62, .57, .39, .15), (.65, .72, .56, .41), "split"),
    ("riptide", "#26bfc8", "#e0f4f1", (.55, .52, .47, .32), (.59, .60, .51, .42), "fins"),
    ("redline", "#db454e", "#f3d9ce", (.54, .59, .54, .46), (.73, .79, .72, .58), "duct"),
    ("afterglow", "#8366d5", "#e1d5fb", (.59, .51, .36, .22), (.56, .57, .47, .36), "wing"),
    ("limewire", "#83bf58", "#e4edc4", (.51, .55, .49, .37), (.68, .75, .66, .46), "hoop"),
    ("silver-arrow", "#c8ccd0", "#f1ece4", (.43, .46, .33, .13), (.66, .72, .63, .43), "twin"),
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
    def __init__(self, index, name, paint, trim):
        self.index = index
        self.name = name
        self.parts = []
        self.collection = bpy.data.collections.new(name)
        bpy.context.scene.collection.children.link(self.collection)
        self.paint = material(f"KartPaint_{index}", paint, .24, .27, .48)
        self.accent = material(f"KartAccent_{index}", trim, .32, .32)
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

    def loft(self, name, rings, mat, x=0.0, exponent=.68, sides=28):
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
        for edge in mesh.edges:
            # Keep the end-cap boundary crisp while the ring sides shade smoothly.
            edge.use_edge_sharp = all(i < sides for i in edge.vertices) or all(
                i >= len(vertices) - sides for i in edge.vertices)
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
        bevel.segments = 3
        bpy.ops.object.modifier_apply(modifier=bevel.name)
        return self.assign(obj, name, mat)

    def tube(self, name, start, end, radius, mat, sides=16, taper=1.0):
        a, b = Vector(position(*start)), Vector(position(*end))
        difference = b - a
        bpy.ops.mesh.primitive_cone_add(vertices=sides, radius1=radius, radius2=radius * taper,
                                       depth=difference.length, location=(a + b) / 2)
        obj = bpy.context.object
        obj.rotation_euler = difference.to_track_quat("Z", "Y").to_euler()
        for polygon in obj.data.polygons:
            polygon.use_smooth = len(polygon.vertices) == 4
        return self.assign(obj, name, mat)

    def line(self, name, points, radius, mat):
        """A continuous pipe so elbows have one smooth surface and no end caps."""
        curve = bpy.data.curves.new(name, "CURVE")
        curve.dimensions = "3D"
        curve.resolution_u = 12
        curve.bevel_depth = radius
        curve.bevel_resolution = 3
        curve.use_fill_caps = True
        spline = curve.splines.new("BEZIER")
        spline.bezier_points.add(len(points) - 1)
        for control, point in zip(spline.bezier_points, points):
            control.co = position(*point)
            control.handle_left_type = control.handle_right_type = "AUTO"
        obj = bpy.data.objects.new(name, curve)
        self.collection.objects.link(obj)
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.convert(target="MESH")
        return self.assign(bpy.context.object, name, mat)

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
                  [(1.38, widths[-1] * .51, .37, max(.39, heights[-1] - .035))], self.paint,
                  exponent=.5 if self.index in (2, 3, 5) else .79)
        self.nose_detail(stations, widths, heights, rear_style)
        self.loft("Rear shroud", [
            (-1.35, .30, .36, .50), (-1.24, .55, .39, .61), (-1.12, .60, .40, .69),
            (-1.04, .64, .41, .73), (-.92, .58, .41, .74), (-.79, .48, .40, .73),
            (-.66, .34, .40, .58),
        ], self.paint)
        self.box("Seat base", (0, .50, -.24), (.62, .15, .70), self.carbon, .055)
        self.box("Seat back", (0, .70, -.59), (.56, .42, .14), self.carbon, .05)
        for side in (-1, 1):
            self.loft("Bucket seat bolster", [
                (-.61, .045, .56, .78), (-.50, .075, .53, .73), (-.26, .066, .54, .63),
                (.01, .052, .54, .57),
            ], self.shade, x=side * .235, sides=16)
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
            for z in (-.43, .05, .31):
                self.tube("Flush pod fastener", (side * .632, .392, z),
                          (side * .632, .401, z), .018, self.steel, sides=8)
            self.loft("Sill brightwork", [
                (-.66, .030, .40, .428), (-.44, .050, .40, .429), (.12, .050, .418, .444),
                (.45, .019, .419, .437),
            ], self.accent, x=side * .632, sides=12)
            self.tail_light(side, rear_style)
            self.tube("Bumper stay", (side * .38, .35, -1.07), (side * .55, .36, -1.33), .037, self.steel)
        self.tube("Rear bumper", (-.56, .361, -1.34), (.56, .361, -1.34), .043, self.steel)
        self.rear_detail(rear_style)

    def nose_detail(self, stations, widths, heights, style):
        stripes = (-.13, .13) if style in ("duct", "hoop") else (0,)
        for x in stripes:
            self.loft("Nose stripe", [
                (z, width * (.25 if style == "split" else .12), h - .025 - abs(x) * .15,
                 h + .008 - abs(x) * .15)
                for z, width, h in zip(stations, widths, heights)
            ], self.accent, x=x, sides=16)
        if style == "duct":
            self.box("Rally honeycomb surround", (0, .495, 1.297), (.78, .17, .16), self.shade, .04)
            self.box("Rally intake", (0, .493, 1.373), (.63, .102, .027), self.carbon, .026)
            for z in (.462, .492, .522):
                self.box("Intake cross bar", (0, z, 1.39), (.565, .007, .012), self.steel, .003)
        if style in ("wing", "split"):
            self.loft("Air splitter", [
                (1.08, .61, .30, .36), (1.26, .65, .28, .33), (1.43, .55, .275, .319),
                (1.49, .40 if style == "split" else .51, .275, .308),
            ], self.shade if style == "split" else self.accent, exponent=.48)
        for side in (-1, 1):
            if style == "hoop":
                self.line("Brush guard", [(side * .48, .36, 1.02), (side * .52, .45, 1.29),
                          (side * .38, .48, 1.43), (side * .20, .41, 1.42)], .029, self.steel)
                for x in (.28, .43):
                    self.tube("Rally lamp shell", (side * x, .51, 1.248),
                              (side * x, .51, 1.316), .069, self.carbon, sides=24)
                    self.tube("Rally lamp lens", (side * x, .51, 1.316),
                              (side * x, .51, 1.325), .056, self.light, sides=24)
                continue
            if style in ("fins", "wing", "twin"):
                self.loft("Floating front quarter", [
                    (1.00, .14, .31, .39), (1.14, .18, .30, .48), (1.27, .15, .30, .47),
                    (1.39, .085, .29, .43), (1.46, .033, .29, .37),
                ], self.paint if style == "fins" else self.shade, x=side * .39,
                    exponent=.48 if style == "wing" else .72)
            y, width, x = {
                "duct": (.53, .155, .47), "split": (.43, .20, .38), "fins": (.435, .173, .42),
                "wing": (.438, .15, .40), "twin": (.425, .11, .40),
            }[style]
            self.box("Front lamp housing", (side * x, y, 1.22), (width + .034, .075, .16),
                     self.carbon, .028, side * .18)
            self.box("Front lamp", (side * x, y + .003, 1.301), (width, .033, .022),
                     self.light, .010, side * .18)

    def tail_light(self, side, style):
        if style in ("duct", "twin"):
            for offset in (-.066, .065):
                x, height = side * (.399 + offset), .53 + (0.025 if offset > 0 else 0.0)
                self.tube("Tail lamp surround", (x, height, -1.24), (x, height, -1.32),
                          .053, self.carbon, sides=24)
                self.tube("Circular tail lens", (x, height, -1.32), (x, height, -1.33),
                          .041, self.tail, sides=24)
        else:
            self.box("Tail lamp housing", (side * .397, .531, -1.260),
                     (.29, .111, .087), self.carbon, .035, side * .08)
            length = .235 if style in ("split", "wing") else .20
            self.box("Tail lamp", (side * .397, .534, -1.309),
                     (length, .041, .027), self.tail, .016, side * .08)
            if style == "fins":
                self.box("Tail lamp return", (side * .499, .576, -1.307),
                         (.035, .097, .022), self.tail, .010)

    def rear_detail(self, style):
        if style == "split":
            for side in (-1, 1):
                self.loft("Split ducktail", [
                    (-1.41, .13, .74, .78), (-1.31, .19, .72, .81), (-1.19, .22, .69, .79),
                    (-.98, .17, .64, .70),
                ], self.accent, x=side * .34)
        if style in ("fins", "twin"):
            for side in (-1, 1):
                if style == "fins":
                    self.loft("Swept hydrofoil", [
                        (-1.46, .021, .67, .86), (-1.28, .041, .58, .98), (-1.13, .057, .57, .94),
                        (-.97, .073, .56, .85), (-.79, .068, .54, .72), (-.61, .021, .51, .56),
                    ], self.paint, x=side * .47)
                    self.loft("Foil edge cap", [
                        (-1.43, .019, .84, .884), (-1.28, .028, .943, .997),
                        (-1.11, .022, .904, .953), (-.93, .013, .804, .855),
                    ], self.accent, x=side * .47, sides=16)
                else:
                    self.loft("Streamlined motor pod", [
                        (-1.44, .093, .55, .71), (-1.32, .141, .52, .77), (-1.12, .170, .49, .83),
                        (-.93, .124, .48, .76), (-.74, .046, .49, .63),
                    ], self.accent, x=side * .416)
                    self.tube("Motor pod outlet", (side * .416, .63, -1.36),
                              (side * .416, .63, -1.459), .077, self.steel, sides=24)
                    self.tube("Outlet bore", (side * .416, .63, -1.454),
                              (side * .416, .63, -1.464), .058, self.carbon, sides=24)
        if style == "duct":
            self.loft("Upper intake", [
                (-1.38, .19, .57, .71), (-1.23, .28, .61, .80), (-1.04, .34, .64, .86),
                (-.90, .29, .66, .87), (-.78, .235, .67, .83),
            ], self.shade, exponent=.43)
            self.box("Intake mouth", (0, .750, -.771), (.40, .10, .037), self.carbon, .032)
            for side in (-1, 1):
                for slat in range(4):
                    self.box("Engine vent", (side * .183, .818 - slat * .012, -1.048 - slat * .054),
                             (.16, .019, .028), self.carbon, .006, side * .22)
        if style == "wing":
            for side in (-1, 1):
                self.tube("Wing stay", (side * .36, .56, -1.01), (side * .47, .87, -1.20),
                          .037, self.steel, taper=.68)
                self.loft("Foil end plate", [
                    (-1.43, .020, .797, .920), (-1.35, .029, .781, .951),
                    (-1.20, .026, .800, .940), (-1.07, .016, .829, .897),
                ], self.paint, x=side * .633, exponent=.45, sides=16)
            self.loft("Low foil", [
                (-1.42, .60, .877, .890), (-1.34, .60, .851, .902), (-1.24, .63, .833, .897),
                (-1.14, .63, .834, .878), (-1.08, .59, .844, .861),
            ], self.accent, exponent=.57)
        if style == "hoop":
            self.line("Roll cage hoop", [
                (-.42, .53, -1.20), (-.36, .81, -1.15), (-.24, .99, -1.11),
                (.24, .99, -1.11), (.36, .81, -1.15), (.42, .53, -1.20),
            ], .039, self.steel)
            for side in (-1, 1):
                self.tube("Cage diagonal", (side * .39, .58, -1.28), (-side * .22, .961, -1.13),
                          .022, self.steel)
                self.box("Recovery loop", (side * .30, .404, -1.398), (.086, .071, .086),
                         self.accent, .022)

        for span in range(-2, 3):
            self.loft("Diffuser vane", [
                (-1.43, .013, .232, .341), (-1.37, .023, .208, .343), (-1.09, .022, .224, .331),
            ], self.carbon, x=span * .105, sides=12)

    def finish(self):
        bpy.ops.object.select_all(action="DESELECT")
        for part in self.parts:
            part.select_set(True)
        bpy.context.view_layer.objects.active = self.parts[0]
        # Keep the named parts editable in the .blend while batching by material in each GLB.
        bpy.ops.object.duplicate()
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
        obj.data.calc_loop_triangles()
        print(f"{self.name}: {len(obj.data.loop_triangles)} triangles, {len(obj.data.materials)} materials")
        bpy.data.objects.remove(obj, do_unlink=True)
        # Space out the editable source so the roster can be inspected at once.
        offset = Vector(((self.index % 3 - 1) * 3.2, (self.index // 3 - .5) * 4.1, 0))
        for part in self.parts:
            part.location += offset


def main():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    bpy.data.orphans_purge(do_recursive=True)
    bpy.context.scene.name = "Campus Circuit Bodywork"
    material("Graphite", "#262a34", .22, .58)
    material("Satin Alloy", "#acbac6", .74, .31)
    material("Lamps", "#c8edff", .25, .24, emission=.6)
    material("Tail Lamps", "#ff5149", .14, .29, emission=1.3)
    for index, (name, paint, trim, widths, heights, rear_style) in enumerate(DESIGNS):
        body = Body(index, name, paint, trim)
        body.make(widths, heights, rear_style)
        body.finish()
    bpy.data.orphans_purge(do_recursive=True)
    for area in bpy.context.screen.areas if bpy.context.screen else []:
        if area.type == "VIEW_3D":
            area.spaces.active.region_3d.view_distance = 15.0
            area.spaces.active.shading.color_type = "MATERIAL"
    bpy.ops.wm.save_as_mainfile(filepath=str(HERE / "kart-bodies.blend"), compress=True)


if __name__ == "__main__":
    main()
