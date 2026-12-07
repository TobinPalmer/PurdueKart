The Campus Circuit driver models are authored in Blender for this project. Each
GLB is a seated character with a club outfit and separate joints for head
movement and both arms. The runtime GLBs use the `DriverRig` hierarchy with
`Body`, `Head` (and `Head/Eyes`), `WheelArm`, and `CarryArm/CarrySocket` joints.
The carry mount moves with the `CarryArm` glove. The local export axis is +Z
forward and +Y up.

## Original cast

The original campus characters are built procedurally from Python:

- [author_drivers.py](source/author_drivers.py) has one builder per character,
  shared helpers for heads, caps, bodies, and arms, and the `DRIVERS` table that
  maps each slug to its GLB.
- [driver_kit.py](source/driver_kit.py) is the mesh kit. It provides subdivision
  cages (blobs, tubes, lathes, and torsos), vertex-colour shading, baked ambient
  occlusion, the shared finishes, and GLB export with the rig.
- [driver_parts.py](source/driver_parts.py) adds parts that sit on those meshes:
  eyes, mouths, raised decals, hair and cap shells, and fists on the wheel.

Run the script from the project root with Blender 5.2 or newer. It clears the
Blender scene, so run it in a separate background session. List the slugs to
build, or leave them out to build every driver in `DRIVERS`:

```sh
blender --background --factory-startup --python art/drivers/source/author_drivers.py -- ellis mara jun
```

- `--blend` also saves `source/campus-drivers.blend` with the built characters
  side by side. It replaces the scene saved by `author_roster.py`.
- `--parts` prints the triangle count of every part, and `--bounds` prints each
  part's bounds.

Each build prints its triangle count per joint and the finishes it uses. Keep a
driver at or below 14,200 triangles and six materials (five finishes plus skin).
The meshes carry vertex colours and no UVs. The only image texture is the knit
normal map described below.

The joints pivot where the body bends. `Head` sits at the top of the neck,
inside the skull, at about (0, 0.55–0.60, 0) depending on the build, and the neck
itself belongs to `Body`. Drift glances, look-backs, and finish nods therefore
swing the head about the neck without lifting the neck out of the collar. The arm
joints sit at the visual shoulders, and `CarrySocket` stays at (0.137, 0.162,
0.456) on the carry glove. The kart poses each joint relative to its rest
transform, so a pivot only changes where a part turns, not where it sits.

Godot imports each GLB that `author_drivers.py` builds with
[driver_import.gd](driver_import.gd), which its `.glb.import` file names in
`import_script/path`. The earlier models still import without it. The script puts each
surface on the matching shared material in [materials](materials)
(`driver_matte`, `driver_satin`, `driver_gloss`, `driver_metal`, `driver_eye`,
and `driver_skin`). Those materials take their colour from the vertex colours,
which Godot's glTF importer otherwise leaves off for the first surface of a mesh.
When you add a driver, set `import_script/path` in its new `.import` file and
import again.

`driver_skin` covers the skull, nose, ears, neck, and bare hands. It adds a soft
rim and light subsurface scattering in skin mode, which only the Forward+
renderer draws, so the baked occlusion on those parts stays light. `driver_matte`
covers cloth. It projects [driver_knit_normal.png](materials/driver_knit_normal.png)
triplanar in each mesh's local space at 60 tiles per metre with a normal scale of
0.3, so sleeves, scarves, and hoods read as knit up close.
[knit_normal.py](source/knit_normal.py) generates the tile and needs Python 3 with
numpy and Pillow:

```sh
python3 art/drivers/source/knit_normal.py
```

## Character models

Each driver ID has a slug in `SLUGS` in
[driver_roster.gd](../../racing/driver_roster.gd), such as `nova` or
`big_rivet`. When `art/drivers/cast/<slug>.glb` exists, that driver races in it.
Until then the driver keeps the earlier model listed in `MODELS`, or the
procedural driver built in `racing/kart.gd` for the six built-in IDs. A new
character model only needs its GLB and `.glb.import` file in `art/drivers/cast/`,
with `import_script/path` set as described above, and the same `DriverRig`
joints as the rest of the cast.

## Transition

The roster is moving to `author_drivers.py` one character at a time:

- `author_drivers.py` builds Ellis, Mara, Jun, Inez, Dev, Rowan, and Asha.
- [author_roster.py](source/author_roster.py) still builds the earlier models of
  Beatrix, Omar, Tess, Finn, and Niki. It also rewrites the GLBs of the seven
  characters above with their earlier models, so rebuild those with
  `author_drivers.py` after running it.
- `author_purdue_pete.py` builds Purdue Pete, as described below.

```sh
blender --background --python art/drivers/source/author_roster.py
```

The models, their materials, and the knit normal map were made for this project.
They have no external asset dependencies.

## Purdue Pete

Purdue Pete is a new seated interpretation of the Purdue mascot. The hard hat,
face, and workwear were modeled in Blender for Campus Circuit. Open the
[editable scene](source/purdue-pete.blend) or regenerate the scene and game model:

```sh
blender --background --python art/drivers/source/author_purdue_pete.py
```
