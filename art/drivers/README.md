The twelve original Campus Circuit driver models are authored in Blender. Each
includes a seated uniform, club-specific helmet, and separate joints for head
movement and both arms. The carry mount moves with the right glove.

Open [campus-drivers.blend](source/campus-drivers.blend) to edit the lineup.
The runtime GLBs use the `DriverRig` hierarchy with `Head`, `WheelArm`, and
`CarryArm/CarrySocket` joints. The local export axis is +Z forward and +Y up.

To regenerate the source scene and GLBs, run the following from the project
root with Blender 5.2. The script clears the Blender scene, so run it in a
separate background session.

```sh
blender --background --python art/drivers/source/author_roster.py
```

The models and their materials were made for this project. They have no external
asset dependencies.

Purdue Pete is a new seated interpretation of the Purdue mascot. The hard hat,
face, and workwear were modeled in Blender for Campus Circuit. Open the
[editable scene](source/purdue-pete.blend) or regenerate the scene and game model:

```sh
blender --background --python art/drivers/source/author_purdue_pete.py
```
