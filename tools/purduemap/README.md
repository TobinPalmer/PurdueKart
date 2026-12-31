# PurdueMap building exporter

Turns the finished buildings of the PurdueMap Blender project into exterior-only,
game-ready GLBs under `map/buildings/`. `map/purduemap_buildings.gd` loads them on the
campus at their real placement.

## Run it

From the project root (WSL, with Windows Blender 5.3 installed):

```sh
python3 tools/purduemap/export.py                      # every finished building at PurdueMap HEAD
python3 tools/purduemap/export.py --ids bell_tower     # re-export some buildings, keep the rest
python3 tools/purduemap/export.py --commit bcdaf8bb    # export a specific PurdueMap commit
```

Use `--ids` for a partial refresh. Each manifest entry keeps its own source commit.
Each run:

- writes the route of every raced course to `build/purduemap_cache/routes.json` with
  `routes.gd` in headless Godot, for the slab rule below;
- writes `map/buildings/<id>.glb`, with its `.glb.import` sidecar on first export;
- rewrites `map/buildings/manifest.json`;
- removes GLBs and sidecars in `map/buildings/` that no manifest entry names any more;
- imports the results in headless Godot, so each sidecar gets its uid.

Commit the GLBs, the sidecars and the manifest together. Re-run the exporter when a
course route is added or moved, because the slabs it drops depend on the routes.

### Game ids

Files and manifest ids use a game id derived from the PurdueMap id, and re-runs
always derive the same one (`game_id()` in `export.py`):

- strip the optional `massing_` prefix, the 7-digit hash suffix and a trailing building
  code that the `finished_buildings/README.md` name repeats in brackets, so
  `massing_stone_hall_ston_d3f479a` ("Winthrop E. Stone Hall (STON)") becomes
  `stone_hall`;
- `RENAMES` then shortens or corrects the result: `hampton_hall`, and
  `marriott_hall` for PurdueMap's `marriot_hall` spelling;
- ids without either marker, such as `bell_tower`, stay as they are.

The manifest keeps the PurdueMap id as `source_object`. `--ids` accepts either form.
The exporter stops if two buildings would get the same game id; add a `RENAMES` entry
then.

`FOOTPRINT_ONLY` lists buildings whose GLB is not published. Their manifest entry has
a `note` and no `file`, so the game keeps its own model. It is empty at present.

| Option | Default | Purpose |
| --- | --- | --- |
| `--ids a,b` | every id in `finished_buildings/README.md` | Export only these ids, game or PurdueMap ids. Other manifest entries stay as they are. A full run also removes buildings that are no longer listed as finished. |
| `--commit REV` | `HEAD` | PurdueMap revision to read. |
| `--jobs N` | 3 | Parallel Blender processes. |
| `--budget N` | 18000 | Triangle budget per building. |
| `--keep-site` | off | Keep loose site props (benches, bike racks, lamps) that stand clear of the building. By default they are dropped because they would stand on campus paths and tracks. |
| `--no-import` | off | Skip the Godot import step. |
| `--keep-stage` | off | Keep the `/tmp/purduemap-*` staging directory, which holds the per-process Blender logs and job files. |
| `--blender`, `$BLENDER` | `/mnt/c/Program Files/Blender Foundation/Blender 5.3/blender.exe` | Blender executable. A Linux Blender also works. |
| `--godot`, `$GODOT` | `godot-linux`, else `godot` | Godot used for the import step. |
| `--purduemap`, `$PURDUEMAP` | `/mnt/c/Users/Tobin/Documents/Blender/PurdueMap` | PurdueMap checkout. It is only read. |

## PurdueMap stays read-only

Other people edit PurdueMap while exports run, so the exporter never reads its
working tree and never writes there.

- `snapshot.py` copies one commit into `build/purduemap_cache/<commit>/`:
  - text files come from `git show <commit>:<path>`;
  - each `.blend` library comes from the Git LFS object that the commit's pointer names, and its SHA-256 is checked.
- Every git call uses `git --no-optional-locks` (`rev-parse`, `show`, `log`), so git never takes `index.lock`.
- Blender opens libraries from the snapshot and never saves them.
- Do not run plain `git status` or `git add` in PurdueMap, and do not scan its folders.

`build/purduemap_cache/` is not tracked. It contains a `.gdignore`, because Godot's
importer cannot run Blender in headless mode, and one failed `.blend` import stops the
whole project import.

Windows Blender cannot open the long `\\wsl.localhost\...` worktree paths because of
MAX_PATH. `export.py` therefore stages the libraries and `blender_export.py` in a short
`/tmp/purduemap-*` directory and passes `wslpath -w` paths to Blender.

## Sources and licence

The exported models are authored in PurdueMap, the Blender campus project supplied by
the game's owner. PurdueMap has no licence file, and this repository adds none for the
exports. PurdueMap outlines and places its buildings from mapped footprints:
OpenStreetMap outlines (its `purdue_campus_buildings.json` is an Overpass API extract,
© OpenStreetMap contributors under the Open Database License) and Purdue GIS building
footprints.

The Purdue GIS footprints come from `BuildingShapes`, Purdue University's public hosted
feature layer on ArcGIS Online:

- item `500b3d06f76944b6a280906371fc97eb`, owner account `online_purdue`, in the Purdue
  University organization `mLNdQKiKsj5Z5YMN`;
- layer `https://services1.arcgis.com/mLNdQKiKsj5Z5YMN/arcgis/rest/services/BuildingShapesZip4/FeatureServer/0`,
  queried by `FID` with `outSR=4326`;
- PurdueMap read features from 2026-10-22. Its 2026-10-30 layer snapshot gives the
  data's last edit as 2026-08-31;
- PurdueMap's `research/second_pass/shared/official_location_matches.json` records each
  building's matched feature ids. Per-building evidence under `audit/` says when a
  model's outline comes from a feature, as the Heine Pharmacy Building's does from
  feature 606.

The layer publishes no licence or terms of use. On 2026-12-08 these were all empty:

- the item's terms of use (`licenseInfo`), credits (`accessInformation`) and
  description;
- the service's and layer's `copyrightText`;
- the use constraints in the item metadata (`info/metadata/metadata.xml`).

The exports use the footprints only as they are built into the PurdueMap models
supplied by the game's owner, and the repository bundles no GIS records. Before
exporting from a new PurdueMap commit, read the item again and record any terms that
have appeared:

```sh
curl -s 'https://www.arcgis.com/sharing/rest/content/items/500b3d06f76944b6a280906371fc97eb?f=json' \
  | python3 -c 'import json,sys; d=json.load(sys.stdin); print({k: d.get(k) for k in ("licenseInfo", "accessInformation", "description")})'
```

[map/README.md](../../map/README.md#finished-purduemap-buildings) carries the
attribution: the PurdueMap commit, each export's source library, the OpenStreetMap
notice and the Purdue GIS source. Update its table whenever a run adds buildings or
reads a new commit.

## What the Blender step does

`blender_export.py` reduces each building to one exterior mesh:

1. Keep the render-visible geometry of the `Asset_<id>` collection. Drop lights, text,
   helpers, and objects or collections whose names mark them as interior (`Int_`,
   `*_Int`, `Interior`). `DROP_OBJECTS` in `export.py` also drops objects by name
   prefix where the game already has its own version. For example, the Physics
   skybridge is dropped because the campus builds its own skywalk over the course
   there.
2. Merge everything into one mesh in campus metres.
3. Drop ground-level slabs near roads (`drop_slabs`), while each source part is still
   its own island. A slab is a loose part whose top is lower than 0.5 m (a landing,
   terrace, path, kerb or low step) and that reaches more than one 0.5 m cell beyond
   the walls, columns and canopies starting below 6 m. Such a slab could lie on a
   road, z-fight with it or bump karts, so a slab is dropped when any of its cells
   lies within `ROAD_REACH` (3 game units) of the road edge of a raced course. Slabs
   elsewhere stay, so entrance steps and terraces away from the courses remain.
   Slabs under porches and plinths that hug the walls also stay. Parts that stood on
   a dropped slab, such as door frames on a landing, are extended down into the
   ground so they don't float. The summary table and each report list the dropped and
   kept slabs. Then weld coincident vertices.
4. Cut away everything more than 15 cm below ground, so foundations and areaways
   don't show in road cuts and underpasses, and drop site paving at ground level.
5. Ray-cast visibility: a face survives only if a ray from one of its sides reaches
   open sky or open ground outside the building. Glass counts as opaque, as it does in
   the game, so rooms behind windows are removed as well. Then drop specks under
   10 cm and (without `--keep-site`) loose site props.
6. Dissolve coplanar faces and triangulate. If the mesh is still over budget, shed
   small parts and decimate until it fits.
7. Bake every source material to a single colour, stored in `COLOR_0`. Glass, brick and
   stone get the same landmark treatment `map/campus.gd` applies to
   the `map/landmarks/` models. Faces are grouped into at most six palette materials,
   `pm_brick`, `pm_stone`, `pm_glass`, `pm_metal`, `pm_paint` and `pm_light`.
   `map/campus.gd` maps these to campus shader finishes.
8. Export `<id>.glb` (Y up; normals and `COLOR_0` only) with the mesh node at its
   campus placement, plus a JSON report holding the footprint, bounds and statistics.
   Reports are kept in `build/purduemap_cache/<commit>/reports/`.

Budget: at most 18,000 triangles and about 4 MB per building. The import sidecar
template turns on LOD generation and shadow meshes, and leaves tangents off because
the campus shader reads no UVs or tangents.

## Manifest

`map/buildings/manifest.json` records the PurdueMap commit, subject and date, the
export time, the 0.65 scale and the triangle budget. Each building entry holds:

- `id` (the game id), `name`, `source_object` (the PurdueMap id), `revision`;
- `purduemap_commit`, `source` (library path in PurdueMap) and `source_sha256`;
- `file` (the `res://` GLB), absent for footprint-only buildings, which have a `note`;
- `frame`: `local` for detailed assets modelled around a local origin, `campus` for massing assets;
- `placement_m`, `bounds_m` and `footprint_m`;
- `triangles`, `glb_bytes` and `surfaces`;
- `slab_courses`, the courses whose roads the slab rule kept clear.

`slab_road_reach` at the top level records `ROAD_REACH`. The footprint counts every
face at least 15 cm above grade, so kept steps and terraces are part of it.

All coordinates are in campus metres: x east, y north, z up, with the origin at
40.4274 N, 86.9137 W. A campus point (x, y, z) sits at game point
`(x * 0.65, z, -y * 0.65)` in the campus map's local space, the same frame as course
routes and `map/campus_layout.json`. Course designers can keep routes clear of
`footprint_m`, converted the same way.

## In the game

`map/campus.gd` uses `map/purduemap_buildings.gd` to load only buildings within view of the active route. Changing graphics presets recalculates this set and releases distant models. On builds with threads, `stream()` narrows this to the buildings near a camera: it loads them on worker threads just before they come into sight and frees them once they fall well behind. The browser build loads the whole lap up front.

- each GLB hangs at scale 0.65, 0.1 units below grade, with the campus materials;
- the `map/landmarks/` copies of replaced buildings listed in
  `REPLACED_LANDMARKS` are never loaded, unless a course skips the
  export. Then the old copy shows on that course instead, as the Union's race shell
  does on Union Run and Union After Hours;
- procedural layout buildings that an export covers get no facade, and course
  dressing keeps off their walls.

Each course shows the exports its route clears. `SKIPPED_COURSES` in
`map/purduemap_buildings.gd` lists, per game id, the courses whose route runs through a
building, with the route samples in a comment. Those courses hide the export and keep
the facade or landmark it would replace. For course design, the script also answers
without a running campus:

```gdscript
const PurdueMapBuildings := preload("res://map/purduemap_buildings.gd")
PurdueMapBuildings.buildings_for(course)   # manifest entries the course shows
PurdueMapBuildings.footprints_for(course)  # their footprint rings, campus-local game units
PurdueMapBuildings.shown_on(id, course)
```

Keep new routes at least 1.5 units clear of `footprints_for(course)`, or add the
course to the building's `SKIPPED_COURSES` entry, then re-run the exporter so the slab
rule sees the new route. Exports add no colliders. Kart boundaries still come from the
layout and routes.

Other scenes can mount exports without the campus, for example the battle arena's
Engineering Mall:

```gdscript
# One Node3D per found id, at `offset` (x, z) in the parent, scaled 0.65 by default.
var mounted := PurdueMapBuildings.mount_into(self, PackedStringArray(["wang_hall"]), Vector2(7, 99))
```
