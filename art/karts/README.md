# Campus Circuit kart assets

The seven bodies and nine motion clips are original Campus Circuit assets. The bodies use the game’s existing wheel, steering, driver, and glider rigs. Each body has shared material slots for the garage paint, trim, and darker accent.

Gold Rush uses a wedge nose and split ducktail. Riptide has a twin bow and tall swept fins. Redline has a wide intake and louvered engine cover. Afterglow pairs a low splitter with a full rear foil. Limewire has rally lamps and a tubular roll cage. Silver Arrow has a narrow nose and twin streamlined motor pods. Each body exports as one mesh with seven material surfaces and about 8,500–11,100 triangles.

Boilermaker Xtra Special uses a tapered boiler nose with a recessed grille, brass pilot strakes, copper steam lines, riveted running boards, and an engraved maker plate. The black enamel and brass remain visible with any paint choice. Its GLB contains one mesh with 11 material surfaces and about 13,200 triangles.

The editable Blender files are in [source](source/). `kart-bodies.blend` lays out the original six bodies with named panels and fittings. `boilermaker-xtra-special.blend` contains the same editable parts for the locomotive-inspired kart. `kart-motion.blend` has a chassis and rider control with separate actions named for each take. Select the matching chassis and rider actions in Blender’s Action Editor to review a take together.

The build scripts in `source/` rebuild the files in Blender 5.2. Run each script from a fresh Blender scene. `author_bodies.py` exports the original six GLBs, `author_boilermaker.py` exports Boilermaker Xtra Special, and `author_motion.py` writes the motion data that Godot samples. Game imports use the GLBs and JSON directly.
