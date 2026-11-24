# Campus Circuit kart assets

The six bodies and nine motion clips are original Campus Circuit assets. The bodies use the game’s existing wheel, steering, driver, and glider rigs. Each body has shared material slots for the garage paint, trim, and darker accent.

The editable Blender files are in [source](source/). `kart-bodies.blend` lays out the six bodies for inspection. `kart-motion.blend` has a chassis and rider control with separate actions named for each take. Select the matching chassis and rider actions in Blender’s Action Editor to review a take together.

The build scripts in `source/` rebuild the files in Blender 5.2. Run either script from a fresh Blender scene. `author_bodies.py` writes the six GLBs, and `author_motion.py` writes the motion data that Godot samples. Game imports use the GLBs and JSON directly.
