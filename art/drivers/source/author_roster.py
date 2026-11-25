"""Generate the original Campus Circuit drivers from editable Blender meshes.

Run in an empty Blender session. The script exports the twelve driver rigs and
saves an editable scene containing one collection per character.
"""
from math import pi, sin, cos
from pathlib import Path

import bpy
from mathutils import Vector

SOURCE = Path(__file__).resolve().parent
DIRECTORY = SOURCE.parent
DRIVERS = (
    ("ellis", "#dd922b", "#f9dc96", "#303b47", "aviation", .99),
    ("mara", "#127e8b", "#e6efec", "#263938", "dive", 1.07),
    ("inez", "#9e364f", "#efdbbb", "#493147", "rally", 1.00),
    ("dev", "#694ab8", "#d7c3f5", "#30264c", "radio", 1.05),
    ("rowan", "#698447", "#eac25b", "#3c3d32", "trail", .97),
    ("asha", "#4d637d", "#f1ede3", "#262f3a", "flight", 1.04),
    ("beatrix", "#bb5b33", "#f0c950", "#392320", "foundry", 1.07),
    ("omar", "#325299", "#d5ed5b", "#202d39", "observatory", 1.02),
    ("tess", "#bd4d7b", "#ffdfbe", "#402d39", "botany", .95),
    ("finn", "#226453", "#f0a572", "#2e393b", "rescue", 1.06),
    ("niki", "#555769", "#e3a7a2", "#322c38", "media", .98),
    ("jun", "#d9d4bf", "#b0443b", "#414349", "prototype", 1.03),
)

HEAD = (0.0, .545, .055)
RIGHT_SHOULDER = (.17, .214, .020)
LEFT_SHOULDER = (-.17, .214, .020)
RIGHT_ELBOW = (.248, .118, .198)
LEFT_ELBOW = (-.248, .118, .198)
RIGHT_HAND = (.127, .105, .449)
LEFT_HAND = (-.127, .105, .449)


def position(point):
    x, height, forward = point
    return Vector((x, -forward, height))


def material(name, code, roughness=.6, metallic=0.0):
    color = [int(code[i:i+2], 16) / 255 for i in (1, 3, 5)]
    color = [c / 12.92 if c < .04045 else ((c + .055) / 1.055) ** 2.4 for c in color]
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*color, 1)
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = mat.diffuse_color
    shader.inputs["Metallic"].default_value = metallic
    shader.inputs["Roughness"].default_value = roughness
    return mat


class Driver:
    def __init__(self, index, spec, shared):
        slug, suit, trim, dark, discipline, size = spec
        self.slug = slug
        self.discipline = discipline
        self.size = size
        self.groups = {}
        self.collection = bpy.data.collections.new(slug)
        bpy.context.scene.collection.children.link(self.collection)
        self.collection["driver_number"] = index + 1
        self.root = self.empty("DriverRig", (0, 0, 0))
        self.body = self.empty("Body", (0, 0, 0), self.root)
        self.head = self.empty("Head", HEAD, self.root)
        self.left = self.empty("WheelArm", LEFT_SHOULDER, self.root)
        self.right = self.empty("CarryArm", RIGHT_SHOULDER, self.root)
        self.empty("CarrySocket", (.137, .162, .456), self.right)
        self.suit = material(f"{slug} fabric", suit)
        self.trim = material(f"{slug} trim", trim, .45, .18)
        self.dark = material(f"{slug} ballistic mesh", dark)
        self.glass = material(f"{slug} visor", "#1c3039", .18, .43)
        self.hardware, self.lining = shared

    def link(self, obj):
        for current in list(obj.users_collection):
            current.objects.unlink(obj)
        self.collection.objects.link(obj)

    def empty(self, name, point, parent=None):
        obj = bpy.data.objects.new(name, None)
        self.collection.objects.link(obj)
        obj.empty_display_size = .075
        obj.location = position(point)
        if parent is not None:
            obj.parent = parent
            obj.location -= parent.location
        return obj

    def part(self, root, name, mat):
        obj = bpy.context.view_layer.objects.active
        obj.name = name
        obj.data.materials.append(mat)
        self.link(obj)
        self.groups.setdefault(root, []).append(obj)
        return obj

    def oval(self, root, name, center, radii, mat, tilt=0.0, roll=0.0, detail=20):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=detail, ring_count=max(5, detail // 2),
                                             radius=1, location=position(center))
        obj = self.part(root, name, mat)
        obj.scale = (radii[0], radii[2], radii[1])
        obj.rotation_euler.y = roll
        obj.rotation_euler.x = tilt
        for face in obj.data.polygons:
            face.use_smooth = True
        return obj

    def bar(self, root, name, start, end, width, mat):
        start, end = position(start), position(end)
        direction = end - start
        bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=width,
                                            depth=direction.length, location=(start + end) / 2)
        obj = self.part(root, name, mat)
        obj.rotation_euler = direction.to_track_quat("Z", "Y").to_euler()
        for face in obj.data.polygons:
            face.use_smooth = len(face.vertices) == 4

    def plate(self, root, name, point, dimensions, mat, radius=.014):
        bpy.ops.mesh.primitive_cube_add(size=1, location=position(point))
        obj = self.part(root, name, mat)
        obj.dimensions = (dimensions[0], dimensions[2], dimensions[1])
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        bevel = obj.modifiers.new("Rounded edges", "BEVEL")
        bevel.width = radius
        bevel.segments = 3
        bpy.ops.object.modifier_apply(modifier=bevel.name)
        return obj

    def helmet(self, name, offset, radii, mat, tilt=0.0, roll=0.0, detail=20):
        point = tuple(origin + component * self.size for origin, component in zip(HEAD, offset))
        self.oval(self.head, name, point, tuple(radius * self.size for radius in radii), mat, tilt, roll, detail)

    def helmet_plate(self, name, offset, dimensions, mat):
        point = tuple(origin + component for origin, component in zip(HEAD, offset))
        return self.plate(self.head, name, point, dimensions, mat)

    def uniform(self, number):
        self.oval(self.body, "Padded driving suit", (0, .152, 0), (.236, .225, .158), self.suit, .22, detail=26)
        self.oval(self.body, "Restraint panel", (0, .218, -.111), (.185, .119, .053), self.dark)
        self.oval(self.body, "Neck collar", (0, .333, .018), (.155, .067, .131), self.dark)
        self.oval(self.body, "Hip pad", (0, .007, .076), (.203, .085, .157), self.dark)
        for side in (-1, 1):
            self.bar(self.body, "Side seam", (side * .174, .175, -.09), (side * .153, .051, -.095), .016, self.trim)
            self.oval(self.body, "Shoulder pad", (side * .168, .246, -.004), (.103, .085, .11), self.trim)
            arm = self.right if side == 1 else self.left
            shoulder = RIGHT_SHOULDER if side == 1 else LEFT_SHOULDER
            elbow = RIGHT_ELBOW if side == 1 else LEFT_ELBOW
            hand = RIGHT_HAND if side == 1 else LEFT_HAND
            self.bar(arm, "Upper sleeve", shoulder, elbow, .068, self.suit)
            self.oval(arm, "Joint pad", elbow, (.068, .068, .077), self.dark, detail=14)
            self.bar(arm, "Gauntlet", elbow, hand, .052, self.dark)
            cuff = tuple(.79 * h + .21 * e for h, e in zip(hand, elbow))
            self.oval(arm, "Cuff binding", cuff, (.052, .052, .037), self.trim, detail=12)
            self.oval(arm, "Driver glove", hand, (.063, .045, .058), self.lining, .18, detail=16)
            self.oval(arm, "Glove knuckle guard", (hand[0], hand[1] + .035, hand[2]), (.051, .021, .036),
                      self.dark, detail=12)
        self.plate(self.body, "Race number panel", (0, .181, -.16), (.112, .106, .019), self.trim)
        seven_segments = ((0, .031, 0), (.018, .016, 1), (.018, -.016, 1), (0, -.031, 0),
                          (-.018, -.016, 1), (-.018, .016, 1), (0, 0, 0))
        digits = ("012345", "12", "01643", "01236", "5612", "05623", "056234", "012", "0123456", "012356")
        for i, digit in enumerate(f"{number:02}"):
            for segment in digits[int(digit)]:
                x, height, vertical = seven_segments[int(segment)]
                size = (.006, .022, .01) if vertical else (.028, .006, .01)
                self.plate(self.body, "Number segment", (x + (i - .5) * .048, .181 + height, -.174), size,
                           self.dark, .001)

    def headgear(self):
        style = self.discipline
        dimensions = {
            "aviation": (.247, .250, .238), "dive": (.285, .267, .273),
            "rally": (.276, .252, .254), "radio": (.256, .240, .272),
            "trail": (.238, .242, .231), "flight": (.273, .265, .265),
            "foundry": (.290, .236, .238), "observatory": (.274, .294, .247),
            "botany": (.238, .236, .244), "rescue": (.266, .272, .247),
            "media": (.245, .244, .269), "prototype": (.284, .248, .270),
        }[style]
        self.helmet("Helmet shell", (0, .022, -.021), dimensions, self.suit, detail=32)
        self.helmet("Helmet lower lining", (0, -.132, -.015), (.219, .085, .220), self.dark, detail=24)
        self.helmet("Helmet throat guard", (0, -.149, .142), (.152, .066, .102), self.suit, detail=20)
        if style in {"aviation", "dive", "rally", "botany"}:
            for side in (-1, 1):
                x = side * .113
                self.helmet("Goggle frame", (x, .025, .189), (.122, .104, .106), self.trim, roll=side * .13)
                self.helmet("Curved goggle glass", (x, .027, .216), (.097, .081, .089), self.glass, roll=side * .13)
            self.helmet("Goggle strap", (0, .040, -.021), (.276, .036, .246), self.dark)
        else:
            self.helmet("Wide visor seal", (0, .009, .112), (.253, .141, .151), self.dark, tilt=.08, detail=26)
            self.helmet("Curved visor", (0, .017, .137), (.238, .120, .143), self.glass, tilt=.08, detail=30)
        for side in (-1, 1):
            self.helmet("Side hinge", (side * (dimensions[0] - .008), -.027, -.022), (.046, .074, .080),
                        self.hardware, detail=16)
            self.helmet("Rear retroreflector", (side * .09, -.066, -dimensions[2] + .006), (.064, .024, .043),
                        self.trim, detail=16)
        if style == "aviation":
            self.helmet("Stitched crown", (0, .083, -.053), (.251, .202, .239), self.dark, detail=28)
            self.helmet("Leather center seam", (0, .112, -.052), (.039, .188, .242), self.trim)
            for side in (-1, 1):
                self.helmet("Flight cap ear flap", (side * .212, -.097, -.061), (.069, .143, .111), self.dark)
        elif style == "dive":
            self.helmet("Pressure neck ring", (0, -.171, -.025), (.274, .049, .263), self.hardware)
            for side in (-1, 1):
                self.helmet("Hose canister", (side * .240, -.109, -.131), (.073, .118, .130), self.trim)
        elif style == "rally":
            self.helmet("Rally peak", (0, .116, .139), (.277, .031, .194), self.trim, tilt=-.20)
            for x in [-.111, 0, .111]:
                self.helmet("Rally crown rib", (x, .239, -.035), (.026, .039, .174), self.trim)
        elif style == "radio":
            a, b = (-.230, .616, .010), (-.306, 1.013, -.010)
            self.bar(self.head, "Flexible antenna", a, b, .017, self.dark)
            self.oval(self.head, "Antenna bead", b, (.023, .033, .023), self.trim)
            self.helmet("Radio pack", (.237, -.015, -.101), (.067, .104, .109), self.trim)
        elif style == "trail":
            self.helmet("Trail brim", (0, .089, -.003), (.358, .038, .332), self.trim, tilt=.12)
            self.helmet("Trail band", (0, .118, -.022), (.242, .052, .231), self.dark)
        elif style == "flight":
            for side in (-1, 1):
                self.helmet("Airflow pod", (side * .204, .221, -.112), (.067, .167, .102), self.trim, roll=side * .27)
                self.helmet("Airflow inlet", (side * .200, .233, -.019), (.044, .078, .034), self.dark)
        elif style == "foundry":
            self.helmet("Heat shield", (0, .151, .033), (.329, .117, .281), self.trim, detail=26)
            for x in [-.078, 0, .078]:
                self.helmet_plate("Rear exhaust louver", (x, .073, -.245), (.056, .032, .039), self.hardware)
        elif style == "observatory":
            self.helmet("Observation dome", (0, .166, -.053), (.242, .207, .221), self.trim, detail=28)
            self.helmet("Rear optical module", (0, .143, -.265), (.126, .116, .058), self.hardware)
            self.helmet("Rear sensor", (0, .144, -.309), (.060, .062, .035), self.glass)
        elif style == "botany":
            self.helmet("Fieldwork brim", (0, .095, .042), (.316, .034, .302), self.trim, tilt=-.17)
            for side in (-1, 1):
                self.helmet("Collar flap", (side * .161, -.17, -.145), (.085, .095, .136), self.trim, roll=side * .38)
        elif style == "rescue":
            self.helmet("Impact ridge", (0, .259, -.111), (.072, .074, .222), self.trim, tilt=-.16)
            self.helmet("Full nape guard", (0, -.120, -.201), (.238, .101, .068), self.trim)
            self.helmet_plate("Rescue lamp case", (0, .190, .204), (.133, .079, .100), self.dark)
            self.helmet_plate("Rescue lamp lens", (0, .190, .259), (.105, .045, .019), self.trim)
        elif style == "media":
            for side in (-1, 1):
                self.helmet("Broadcast headset", (side * .242, .017, -.033), (.066, .110, .105), self.trim)
            self.bar(self.head, "Microphone stalk", (.254, .532, .039), (.212, .479, .270), .015, self.dark)
            self.oval(self.head, "Microphone foam", (.212, .479, .278), (.029, .027, .043), self.dark)
        elif style == "prototype":
            for side in (-1, 1):
                self.helmet("Aero crown winglet", (side * .185, .214, -.125), (.064, .136, .215), self.trim, roll=side * .50)
            self.helmet("Aero rear diffuser", (0, .059, -.250), (.192, .054, .083), self.hardware)

    def finalize(self):
        for pivot, objects in self.groups.items():
            baked = sorted(set(mat for obj in objects for mat in obj.data.materials), key=lambda mat: mat.name)
            bpy.ops.object.select_all(action="DESELECT")
            for obj in objects:
                obj.select_set(True)
            bpy.context.view_layer.objects.active = objects[0]
            bpy.ops.object.join()
            mesh = bpy.context.object
            group_name = next(name for name in ("Body", "Head", "WheelArm", "CarryArm") if pivot.name.startswith(name))
            mesh.name = f"{group_name}Geometry"
            mesh.matrix_world.translation = mesh.location
            matrix = mesh.matrix_world.copy()
            mesh.parent = pivot
            mesh.matrix_world = matrix
            found = [mat for mat in mesh.data.materials]
            indices = [baked.index(found[face.material_index]) for face in mesh.data.polygons]
            mesh.data.materials.clear()
            for mat in baked:
                mesh.data.materials.append(mat)
            for face, idx in zip(mesh.data.polygons, indices):
                face.material_index = idx

        bpy.ops.object.select_all(action="DESELECT")
        for obj in self.collection.objects:
            obj.select_set(True)
        bpy.context.view_layer.objects.active = self.root
        bpy.ops.export_scene.gltf(filepath=str(DIRECTORY / f"{self.slug}.glb"), export_format="GLB",
                                  use_selection=True, export_cameras=False, export_lights=False)


def main():
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for collection in list(bpy.data.collections):
        bpy.data.collections.remove(collection)
    bpy.data.orphans_purge(do_recursive=True)
    common = (material("Satin hardware", "#506270", .34, .65), material("Light glove fabric", "#eddfc7"))
    roster = []
    for index, spec in enumerate(DRIVERS):
        driver = Driver(index, spec, common)
        driver.uniform(index + 1)
        driver.headgear()
        driver.finalize()
        roster.append(driver)
        # Allow the next model to export its own unsuffixed rig node names.
        for obj in driver.collection.objects:
            obj.name = f"{spec[0]}_{obj.name}"
    for index, driver in enumerate(roster):
        driver.root.location.x = (index % 4 - 1.5) * .89
        driver.root.location.y = (index // 4 - 1) * .91
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type == "VIEW_3D":
                area.spaces.active.region_3d.view_distance = 5.3
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE / "campus-drivers.blend"), compress=True)


if __name__ == "__main__":
    main()
