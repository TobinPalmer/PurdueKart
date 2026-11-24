"""Author Campus Circuit animation actions and export their sampled controls to Godot."""
import json
import math
from pathlib import Path

import bpy

# Normalized time, chassis pitch/yaw/roll, body lift, rider pitch/roll.
CLIPS = {
    "tuck_flip": [
        (0, 0, 0, 0, 0, 0, 0), (.12, -24, 0, -8, .06, 22, -9),
        (.36, 76, 8, 3, .24, -29, 8), (.65, 246, -8, 7, .23, -24, 10),
        (.87, 370, 0, -3, .06, 14, -5), (1, 360, 0, 0, 0, 0, 0),
    ],
    "barrel_roll": [
        (0, 0, 0, 0, 0, 0, 0), (.12, -17, 11, -24, .08, 10, 22),
        (.34, -10, 12, 70, .17, -12, -21), (.62, 12, -12, 245, .28, -20, 28),
        (.88, 3, -6, 376, .10, 7, -10), (1, 0, 0, 360, 0, 0, 0),
    ],
    "tail_whip": [
        (0, 0, 0, 0, 0, 0, 0), (.15, 10, -32, -19, .07, -22, 24),
        (.40, -12, 93, 22, .22, -16, -28), (.65, 12, 240, -20, .23, 12, 24),
        (.89, -6, 369, 10, .09, 8, -15), (1, 0, 360, 0, 0, 0, 0),
    ],
    "wing_dip": [
        (0, 0, 0, 0, 0, 0, 0), (.20, -19, -9, 32, .11, 15, -16),
        (.46, -10, 6, 16, .21, -7, 9), (.68, 15, 10, -27, .12, -14, 17),
        (.87, 5, -5, -12, .04, 7, 7), (1, 0, 0, 0, 0, 0, 0),
    ],
    "wing_sweep": [
        (0, 0, 0, 0, 0, 0, 0), (.20, -8, 23, -14, .09, -14, 20),
        (.43, 4, -40, 21, .17, 16, -18), (.64, -9, -13, 15, .22, 11, -10),
        (.84, -3, 10, -10, .06, -5, 5), (1, 0, 0, 0, 0, 0, 0),
    ],
    "wing_pitch": [
        (0, 0, 0, 0, 0, 0, 0), (.16, 12, -7, -9, .05, -22, 8),
        (.41, -38, -4, 7, .36, 20, -7), (.65, -16, 4, -7, .27, 8, 9),
        (.83, 14, 4, 8, .07, -10, -9), (1, 0, 0, 0, 0, 0, 0),
    ],
    "landing": [
        (0, 0, 0, 0, 0, 0, 0), (.19, 8, 0, 0, -.14, 18, 0),
        (.46, -5, 0, 0, .08, -12, 0), (.72, 2, 0, 0, -.04, 5, 0), (1, 0, 0, 0, 0, 0, 0),
    ],
    "launch": [
        (0, 0, 0, 0, 0, 0, 0), (.25, -9, 0, -3, .04, 17, 5),
        (.52, -4, 0, 2, .02, 6, -3), (.78, 3, 0, 0, -.02, -4, 0), (1, 0, 0, 0, 0, 0, 0),
    ],
    "finish": [
        (0, 0, 0, 0, 0, 0, 0), (.21, -4, 0, 0, .02, -7, -23),
        (.41, -2, -3, 2, .01, -14, 20), (.63, -2, 3, -2, .01, -7, -22),
        (.84, 0, 0, 1, 0, 3, 12), (1, 0, 0, 0, 0, 0, 0),
    ],
}

FRAMES = 101


def action_rig():
    """Use one chassis / rider pair so the Action Editor can preview all takes."""
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    chassis = bpy.data.objects.new("Chassis", None)
    rider = bpy.data.objects.new("Rider", None)
    for node in (chassis, rider):
        bpy.context.collection.objects.link(node)
        node.empty_display_type = "ARROWS"
        node.empty_display_size = .75
        node.rotation_mode = "XYZ"
        node.animation_data_create()
    rider.parent = chassis
    rider.location.z = .7
    return chassis, rider


def author_take(name, rows, chassis, rider):
    for node in (chassis, rider):
        node.animation_data.action = None
    for phase, pitch, yaw, roll, lift, rider_pitch, rider_roll in rows:
        frame = 1 + phase * (FRAMES - 1)
        # Blender X right, Y rear, Z up. Godot X right, Y up, Z forward.
        chassis.rotation_euler = tuple(map(math.radians, (pitch, -roll, yaw)))
        chassis.location.z = lift
        rider.rotation_euler = tuple(map(math.radians, (rider_pitch, -rider_roll, 0)))
        for node in (chassis, rider):
            node.keyframe_insert(data_path="rotation_euler", frame=frame)
        chassis.keyframe_insert(data_path="location", index=2, frame=frame)
    for node in (chassis, rider):
        action = node.animation_data.action
        action.name = f"{name} / {node.name}"
        action.use_fake_user = True
        curves = action.slots[0]
        channel = action.layers[0].strips[0].channelbag(curves)
        for curve in channel.fcurves:
            for key in curve.keyframe_points:
                key.interpolation = "LINEAR"
    take = []
    for phase, *_ in rows:
        bpy.context.scene.frame_set(round(1 + phase * (FRAMES - 1)))
        pitch, minus_roll, yaw = map(math.degrees, chassis.rotation_euler)
        rider_pitch, minus_rider_roll, _ = map(math.degrees, rider.rotation_euler)
        take.append([phase] + [round(value, 3) for value in (
            pitch, yaw, -minus_roll, chassis.location.z, rider_pitch, -minus_rider_roll
        )])
    return take


def main():
    output = Path(__file__).resolve().parent
    scene = bpy.context.scene
    scene.name = "Campus Circuit Motion"
    scene.frame_end = FRAMES
    chassis, rider = action_rig()
    takes = {name: author_take(name, rows, chassis, rider) for name, rows in CLIPS.items()}
    for node in (chassis, rider):
        node.animation_data.action = bpy.data.actions[f"tuck_flip / {node.name}"]
        bpy.ops.object.select_all(action="DESELECT")
    chassis.select_set(True)
    bpy.context.view_layer.objects.active = chassis
    scene.frame_set(1)
    bpy.ops.wm.save_as_mainfile(filepath=str(output / "kart-motion.blend"), compress=True)
    blocks = []
    for name, rows in takes.items():
        keys = ",\n".join("    " + json.dumps(row) for row in rows)
        blocks.append(f'  "{name}": [\n{keys}\n  ]')
    manifest = "{\n" + ",\n".join(blocks) + "\n}\n"
    (output.parent / "motion.json").write_text(manifest, encoding="utf-8", newline="\n")
    print(f"Exported {len(takes)} authored Blender actions for the race runtime")


if __name__ == "__main__":
    main()
