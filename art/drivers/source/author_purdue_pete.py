"""Build the seated Campus Circuit interpretation of Purdue Pete in Blender."""

from math import cos, sin, tau
from pathlib import Path
import sys

import bpy

SOURCE = Path(__file__).resolve().parent
sys.path.insert(0, str(SOURCE))
previous_bytecode_setting = sys.dont_write_bytecode
sys.dont_write_bytecode = True
try:
    from author_roster import HEAD, Driver, material, position
finally:
    sys.dont_write_bytecode = previous_bytecode_setting
    sys.path.pop(0)


class PurduePete(Driver):
    def __init__(self):
        shared = (
            material("Brushed hardware", "#87939d", .36, .62),
            material("Natural leather gloves", "#edddbd", .78),
        )
        super().__init__(12, ("purdue-pete", "#29272a", "#e4b44b", "#161719", "mascot", 1.0), shared)
        self.skin = material("Warm painted mascot face", "#e6a571", .53)
        self.ear = material("Ear and lower lip", "#bd7655", .58)
        self.brow = material("Dark brown hair and brow", "#351f18", .67)
        self.eye = material("Ivory eyeballs", "#fff3d7", .31)
        self.iris = material("Brown irises", "#643c22", .35)
        self.pupil = material("Pupils", "#1d1314", .29)
        self.mouth = material("Deep painted smile", "#50241c", .60)
        self.gold = material("Gold hard hat shell", "#f1be39", .28, .19)
        self.gold_edge = material("Satin gold hard hat rim", "#ce8f22", .36, .16)
        self.stitch = material("Sand stitching", "#a68247", .82)

    def mesh(self, pivot, name, vertices, faces, mat, smooth=True):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata([position(point) for point in vertices], [], faces)
        mesh.update()
        obj = bpy.data.objects.new(name, mesh)
        self.collection.objects.link(obj)
        mesh.materials.append(mat)
        for polygon in mesh.polygons:
            polygon.use_smooth = smooth
        self.groups.setdefault(pivot, []).append(obj)
        return obj

    def loft(self, pivot, name, origin, rings, mat, sections=32, subdivision=0):
        """Make an oval section that can widen and move fore/aft with height."""
        vertices = [
            (origin[0] + width * cos(tau * i / sections), origin[1] + height,
             origin[2] + center + depth * sin(tau * i / sections))
            for height, width, depth, center in rings
            for i in range(sections)
        ]
        faces = [tuple(range(sections))]
        for index in range(len(rings) - 1):
            base = index * sections
            for i in range(sections):
                a = base + i
                b = base + (i + 1) % sections
                faces.append((a, a + sections, b + sections, b))
        faces.append(tuple(reversed(range(len(vertices) - sections, len(vertices)))))
        obj = self.mesh(pivot, name, vertices, faces, mat)
        if subdivision:
            bpy.context.view_layer.objects.active = obj
            modifier = obj.modifiers.new("Smooth sculpted transitions", "SUBSURF")
            modifier.levels = subdivision
            bpy.ops.object.modifier_apply(modifier=modifier.name)

    def workwear(self):
        self.uniform(13)
        self.plate(self.body, "Workwear bib", (0, .192, .144), (.232, .202, .039), self.dark, .027)
        self.plate(self.body, "Bib pocket", (0, .180, .168), (.134, .092, .027), self.suit, .012)
        self.bar(self.body, "Pocket topstitch", (-.063, .211, .184), (.063, .211, .184), .003, self.stitch)
        self.plate(self.body, "Brass workwear label", (0, .174, .183), (.069, .026, .010), self.trim, .004)
        for side in (-1, 1):
            self.bar(self.body, "Gold shoulder webbing", (side * .135, .295, .070),
                     (side * .092, .244, .154), .028, self.trim)
            self.oval(self.body, "Polished suspender button", (side * .093, .244, .181),
                      (.018, .018, .008), self.hardware, detail=12)
            self.bar(self.body, "Hip seam", (side * .173, .099, .088), (side * .167, .026, .092),
                     .004, self.stitch)
        self.oval(self.body, "Visible neck", (0, .361, .038), (.125, .091, .104), self.skin, detail=24)

    def face(self):
        self.loft(self.head, "Sculpted cheekbones and square jaw", HEAD, [
            (-.227, .066, .083, .046),
            (-.215, .122, .109, .042),
            (-.190, .165, .138, .036),
            (-.137, .197, .159, .020),
            (-.063, .207, .168, .008),
            (.027, .194, .151, .006),
            (.086, .183, .139, -.010),
            (.140, .166, .125, -.028),
            (.172, .118, .101, -.035),
            (.190, .062, .057, -.039),
        ], self.skin, subdivision=1)
        self.helmet("Swept nape", (0, .025, -.115), (.184, .124, .079), self.brow, detail=24)
        for side in (-1, 1):
            self.helmet("Ear", (side * .193, -.046, -.001), (.040, .061, .039), self.skin,
                        roll=side * .14, detail=18)
            self.helmet("Inner ear", (side * .212, -.046, .027), (.020, .037, .013), self.ear,
                        roll=side * .14, detail=14)
            self.helmet("Sideburn", (side * .176, .015, -.033), (.028, .068, .044), self.brow,
                        roll=side * .32, detail=16)
            self.helmet("Eye", (side * .080, .025, .135), (.051, .036, .032), self.eye,
                        roll=side * .13, detail=24)
            self.helmet("Iris", (side * .075, .025, .163), (.021, .024, .010), self.iris, detail=16)
            self.helmet("Pupil", (side * .074, .025, .171), (.012, .016, .005), self.pupil, detail=12)
            self.helmet("Bright eye reflection", (side * .074 - .006, .035, .175),
                        (.006, .006, .002), self.eye, detail=10)
            self.helmet("Expressive eyebrow", (side * .081, .076, .128), (.058, .015, .027), self.brow,
                        roll=side * -.23, detail=20)
        self.helmet("Nose bridge", (0, .012, .150), (.048, .061, .047), self.skin,
                    tilt=-.22, detail=24)
        self.helmet("Nose tip", (0, -.026, .191), (.062, .038, .053), self.skin, detail=24)
        self.smile_band("Smile opening", .116, -.112, .025, -.026, .182, self.mouth)
        self.smile_band("Upper row of teeth", .105, -.112, .021, -.004, .185, self.eye)

    def smile_band(self, name, half_width, height, upper, lower, front, mat):
        vertices = []
        steps = 28
        for step in range(steps + 1):
            u = (2 * step / steps) - 1
            corner = u * u
            taper = (1 - corner) ** .55
            x = half_width * u
            y = height + .034 * corner
            depth = front - .035 * corner
            vertices.extend((x, HEAD[1] + y + delta * taper, HEAD[2] + depth)
                            for delta in (lower, upper))
        faces = [(i, i + 2, i + 3, i + 1) for i in range(0, 2 * steps, 2)]
        self.mesh(self.head, name, vertices, faces, mat)

    def hard_hat(self):
        self.loft(self.head, "Hard hat crown", HEAD, [
            (.132, .198, .156, -.016),
            (.153, .213, .174, -.020),
            (.202, .209, .169, -.023),
            (.248, .186, .146, -.026),
            (.286, .145, .112, -.024),
            (.309, .099, .068, -.021),
            (.316, .048, .034, -.019),
        ], self.gold, sections=40, subdivision=1)
        self.loft(self.head, "Swept hard hat brim", HEAD, [
            (.103, .203, .170, .010),
            (.108, .236, .199, .020),
            (.116, .255, .216, .023),
            (.131, .250, .210, .024),
            (.140, .206, .181, .008),
        ], self.gold_edge, sections=40, subdivision=1)
        self.helmet("Crown reinforcement", (0, .283, -.024), (.046, .045, .103), self.gold,
                    detail=26)
        self.helmet("Reinforced peak", (0, .143, .174), (.188, .023, .073), self.gold, detail=32)
        for side in (-1, 1):
            self.helmet("Brim attachment", (side * .204, .142, -.014), (.035, .022, .070),
                        self.gold, detail=16)
            self.helmet("Rear reflective panel", (side * .087, .170, -.179), (.046, .021, .011),
                        self.eye, roll=side * .15, detail=14)
        mark = self.helmet_plate("Front helmet badge", (0, .213, .144), (.111, .079, .021), self.gold_edge)
        mark.rotation_euler.x = -.15
        # Faceted block lettering stays readable at the picker camera distance.
        for name, x, height, width, depth in [
            ("P stem", -.020, .213, .020, .064),
            ("P top", .006, .239, .049, .013),
            ("P right", .030, .223, .012, .026),
            ("P crossbar", .005, .210, .050, .013),
            ("P foot", -.018, .186, .033, .010),
        ]:
            self.helmet_plate(name, (x, height, .159), (width, depth, .008), self.dark)

    def save_editable(self):
        bpy.context.view_layer.update()
        for pivot, objects in self.groups.items():
            for obj in objects:
                world_transform = obj.matrix_world.copy()
                obj.parent = pivot
                obj.matrix_world = world_transform
        bpy.context.scene.unit_settings.system = "METRIC"
        preferences = bpy.context.preferences.filepaths
        backup_versions = preferences.save_version
        preferences.save_version = 0
        try:
            bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE / "purdue-pete.blend"), copy=True)
        finally:
            preferences.save_version = backup_versions
        bpy.context.view_layer.update()
        for objects in self.groups.values():
            for obj in objects:
                world_transform = obj.matrix_world.copy()
                obj.parent = None
                obj.matrix_world = world_transform


def main():
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for collection in list(bpy.data.collections):
        bpy.data.collections.remove(collection)
    bpy.data.orphans_purge(do_recursive=True)
    driver = PurduePete()
    driver.workwear()
    driver.face()
    driver.hard_hat()
    driver.save_editable()
    driver.finalize()


if __name__ == "__main__":
    main()
