"""Build the original Boilermaker Xtra Special and export its Godot bodywork."""
from math import cos, pi, sin
from pathlib import Path
from runpy import run_path

import bpy
from mathutils import Matrix, Quaternion, Vector

HERE = Path(__file__).resolve().parent
BASE = run_path(str(HERE / "author_bodies.py"))
Body, material, position = (BASE[key] for key in ("Body", "material", "position"))
legacy_exhausts = BASE["legacy_exhausts"]
Finish = BASE["Finish"]
NAME = "boilermaker-xtra-special"


class Boilermaker(Body):
    def __init__(self):
        super().__init__(6, NAME, "#ba9049", "#ede3ca")
        self.enamel = material("Obsidian enamel", "#242627", .42, .28, .64)
        self.brass = material("Satin locomotive brass", "#cda866", .67, .32, .28)
        self.copper = material("Heat-aged copper", "#a35d36", .64, .43)
        self.dark = material("Black hide and molded rubber", "#14191d", .03, .68)

    def mark(self, name, label, center, size, mat, basis=None):
        curve = bpy.data.curves.new(name, "FONT")
        curve.body = label
        curve.size = size
        curve.align_x = "CENTER"
        curve.align_y = "CENTER"
        curve.space_character = 1.10
        curve.resolution_u = 4
        obj = bpy.data.objects.new(name, curve)
        self.collection.objects.link(obj)
        obj.location = position(*center)
        if basis is not None:
            obj.rotation_euler = basis.to_euler()
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.convert(target="MESH")
        return self.assign(bpy.context.object, name, mat)

    def build(self):
        self.loft("Graphite monocoque", [
            (-1.38, .30, .245, .34), (-1.22, .59, .224, .435), (-.51, .62, .221, .45),
            (.10, .62, .221, .45), (.71, .56, .23, .42), (1.16, .60, .235, .40),
            (1.36, .47, .25, .36), (1.45, .20, .255, .34),
        ], self.carbon, exponent=.58)
        self.loft("Dropped pilot splitter", [
            (1.03, .58, .256, .345), (1.21, .63, .238, .335),
            (1.43, .52, .225, .295), (1.49, .30, .23, .27),
        ], self.enamel, exponent=.39)
        self.loft("Tapered boiler shell", [
            (.29, .39, .38, .66), (.40, .44, .36, .78), (.54, .44, .36, .825),
            (.76, .405, .365, .806), (1.02, .365, .367, .742),
            (1.23, .306, .374, .676), (1.31, .28, .384, .646),
        ], self.enamel, exponent=.76)
        self.loft("Boiler crown in team livery", [
            (.38, .22, .710, .761), (.50, .238, .775, .832), (.64, .224, .778, .827),
            (.85, .19, .735, .793), (1.08, .161, .696, .736), (1.22, .12, .646, .690),
        ], self.paint, exponent=.57, sides=24)
        self.loft("Brass smokebox collar", [
            (1.250, .302, .372, .670), (1.267, .304, .37, .673),
            (1.290, .287, .374, .660), (1.311, .285, .383, .647),
        ], self.brass, exponent=.74)
        self.loft("Recessed smokebox grille", [
            (1.299, .268, .398, .631), (1.333, .256, .404, .627), (1.366, .239, .414, .613),
        ], self.dark, exponent=.77)
        for index in range(-4, 5):
            x = index * .046
            length = .151 - abs(index) * .013
            self.tube("Radiator vertical slat", (x, .513 - length / 2, 1.367),
                      (x, .513 + length / 2, 1.367), .009, self.steel, sides=8)
        self.tube("Old brass radiator medallion", (0, .530, 1.372), (0, .530, 1.395),
                  .042, self.brass, sides=16)
        self.tube("Steel medallion center", (0, .530, 1.394), (0, .530, 1.401),
                  .025, self.enamel, sides=16)
        for index in range(-3, 4):
            x = index * .077
            setback = abs(index) * .014
            self.tube("Pilot guard strake", (x, .351, 1.28 - setback), (x, .268, 1.49 - setback),
                      .013, self.brass, sides=10, taper=.72)
        self.box("Bonnet number plate", (0, .825, .665), (.151, .009, .140), self.enamel, .004)
        self.mark("Number 01 engraved on bonnet", "01", (0, .831, .665), .083, self.brass)

        self.box("Cockpit cushion", (0, .49, -.255), (.60, .16, .68), self.dark, .045)
        self.box("Cockpit backrest", (0, .706, -.586), (.53, .42, .143), self.dark, .057)
        for index in (-2, -1, 0, 1, 2):
            self.tube("Cockpit fluting", (index * .078, .567, -.509), (index * .078, .855, -.509),
                      .012, self.carbon, sides=8)

        for side in (-1, 1):
            self.loft("Black boiler running board", [
                (-.72, .10, .313, .452), (-.51, .156, .304, .516), (-.24, .169, .304, .563),
                (.18, .151, .31, .531), (.47, .089, .34, .442),
            ], self.enamel, x=side * .525, exponent=.53)
            self.loft("Pinstriped running board edge", [
                (-.70, .022, .393, .439), (-.51, .022, .412, .455), (-.17, .023, .427, .451),
                (.19, .023, .412, .438), (.43, .019, .388, .414),
            ], self.brass, x=side * .661, sides=12)
            self.loft("Cockpit bolsters", [
                (-.61, .051, .55, .75), (-.49, .080, .55, .73),
                (-.25, .065, .55, .63), (.08, .045, .55, .591), (.29, .032, .54, .59),
            ], self.shade, x=side * .28, sides=16)
            self.loft("Floating pilot fender", [
                (.97, .076, .31, .392), (1.12, .166, .322, .52), (1.25, .172, .324, .544),
                (1.38, .137, .30, .478), (1.46, .080, .278, .39),
            ], self.paint, x=side * .405, exponent=.65, sides=22)
            lamp_x = side * .424
            self.tube("Pilot lamp shell", (lamp_x, .475, 1.294), (lamp_x, .489, 1.408),
                      .071, self.enamel, sides=24, taper=.95)
            self.tube("Pilot lamp bezel", (lamp_x, .488, 1.403), (lamp_x, .490, 1.427),
                      .066, self.brass, sides=24)
            self.tube("Ivory pilot lamp lens", (lamp_x, .490, 1.423), (lamp_x, .491, 1.435),
                      .050, self.light, sides=24, taper=.90)
            self.line("External steam line", [
                (side * .39, .585, .325), (side * .447, .636, .498), (side * .415, .637, .755),
                (side * .354, .596, 1.008), (side * .366, .548, 1.13),
            ], .016, self.copper)
            for forward, x, height in [(.51, .437, .631), (.75, .408, .634), (1.00, .361, .596)]:
                self.tube("Steam line collar", (side * x, height, forward - .012),
                          (side * x, height, forward + .012), .025, self.brass, sides=10)
            for forward in (-.51, -.36, -.21, -.06, .09, .24):
                self.tube("Running-board rivet", (side * .667, .432, forward),
                          (side * .684, .432, forward), .013, self.steel, sides=8, taper=.75)
            name_x = side * .692
            self.box("Black side maker plate", (name_x, .489, -.198), (.030, .100, .365), self.enamel, .014)
            self.box("Inset brass side maker plate", (side * .709, .489, -.198),
                     (.009, .085, .330), self.brass, .006)
            orientation = Matrix(((0, 0, side), (side, 0, 0), (0, 1, 0)))
            self.mark("Side maker plate lettering", "XTRA SPECIAL", (side * .715, .489, -.198),
                      .038, self.enamel, orientation)
            self.loft("Oil tank and rear fender", [
                (-1.389, .082, .465, .560), (-1.31, .16, .446, .691), (-1.17, .191, .423, .761),
                (-1.02, .170, .438, .776), (-.85, .102, .438, .639), (-.76, .052, .45, .541),
            ], self.enamel, x=side * .431, exponent=.73)
            self.loft("Rear fender brightwork", [
                (-1.366, .086, .568, .581), (-1.28, .121, .662, .681),
                (-1.16, .13, .740, .769), (-1.043, .11, .757, .784),
                (-.92, .068, .651, .683), (-.83, .034, .580, .602),
            ], self.accent, x=side * .457, sides=16)
            self.box("Rear lamp bezel", (side * .43, .53, -1.372), (.154, .085, .064), self.brass, .015)
            self.box("Rear lamp lens", (side * .43, .535, -1.409), (.121, .048, .015), self.tail, .011)
            for row in range(4):
                self.box("Copper rear louver", (side * .263, .662 + row * .018, -1.207 + row * .062),
                         (.12, .010, .03), self.copper, .003, yaw=side * .22)

        self.loft("Saddle-shaped rear engine shroud", [
            (-1.38, .26, .453, .56), (-1.27, .328, .437, .664), (-1.12, .324, .438, .751),
            (-.98, .31, .443, .775), (-.86, .273, .447, .735), (-.67, .248, .45, .59),
        ], self.paint, exponent=.57)
        self.tube("Rear filler base", (0, .756, -1.038), (0, .794, -1.038), .091, self.enamel, sides=22)
        self.tube("Railway brass filler cap", (0, .794, -1.038), (0, .820, -1.038),
                  .066, self.brass, sides=24, taper=.86)
        self.tube("Filler cap grip", (-.039, .823, -1.038), (.039, .823, -1.038), .009, self.enamel, sides=8)
        self.box("Twin jet diffuser crossbar", (0, .283, -1.361), (.91, .076, .134), self.enamel, .020)
        for span in (-2, -1, 0, 1, 2):
            self.loft("Twin jet diffuser vane", [
                (-1.424, .013, .216, .292), (-1.31, .019, .222, .318), (-1.08, .016, .246, .335),
            ], self.carbon, x=span * .108, sides=12)

    def export(self):
        bpy.ops.object.select_all(action="DESELECT")
        for part in self.parts:
            part.select_set(True)
        bpy.context.view_layer.objects.active = self.parts[0]
        bpy.ops.object.duplicate()
        bpy.ops.object.join()
        kart = bpy.context.object
        kart.name = "Boilermaker Xtra Special"
        bpy.context.scene.cursor.location = (0, 0, 0)
        bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
        bpy.ops.export_scene.gltf(filepath=str(HERE.parent / f"{NAME}.glb"),
                                  export_format="GLB", use_selection=True)
        kart.data.calc_loop_triangles()
        print(f"{NAME}: {len(kart.data.loop_triangles)} triangles, {len(kart.data.materials)} materials")
        bpy.data.objects.remove(kart, do_unlink=True)


def main():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    bpy.data.orphans_purge(do_recursive=True)
    bpy.context.scene.name = "Boilermaker Xtra Special"
    material("Graphite", "#262a34", .22, .58)
    material("Satin Alloy", "#acbac6", .74, .31)
    material("Lamps", "#fbdb9f", .21, .24, emission=.6)
    material("Tail Lamps", "#ff5149", .14, .29, emission=1.3)
    kart = Boilermaker()
    kart.build()
    legacy_exhausts(kart, Finish(NAME, "#ba9049", "#ede3ca"))
    kart.export()
    for area in bpy.context.screen.areas if bpy.context.screen else []:
        if area.type == "VIEW_3D":
            view = area.spaces.active.region_3d
            view.view_distance = 5.0
            view.view_location = (0, 0, .46)
            view.view_rotation = Quaternion((.901, .366, .090, .213)).normalized()
            area.spaces.active.shading.color_type = "MATERIAL"
    bpy.ops.wm.save_as_mainfile(filepath=str(HERE / f"{NAME}.blend"), compress=True)


if __name__ == "__main__":
    main()
