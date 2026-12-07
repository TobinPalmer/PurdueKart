# Campus Circuit kart assets

The seven bodies, the wheels and the nine motion clips are original Campus Circuit assets. The
bodies use the game's existing steering, driver and glider rigs, and keep the race footprint:
wheels at x = ±0.79 on axles at z = −0.81 and 0.82, the driver at (0, 0.65, −0.226) and the
steering wheel at (0, 0.738, 0.271).

## Bodies

Each body GLB holds one mesh. Its chrome megaphones are part of that mesh and end at the boost
jets, (±0.23, 0.402, −1.235) in shell space, where `racing/kart.gd` adds the `ExhaustTip`
markers and the flames.

| Chassis | GLB | Design | Triangles | Surfaces |
| --- | --- | --- | --- | --- |
| 0 | `gold-rush.glb` | Hot-rod roadster: striped wedge nose, bug-eye lamps on a tube bumper, sponson pods with race roundels, an exposed chrome-dressed engine and a split ducktail. | 9,766 | 9 |
| 1 | `riptide.glb` | Jet-boat roadster: a paint deck over a deep-toned V hull, sponsons, swept twin fins over a louvred hatch with round tail lamps, a jet nozzle and a nose hydrofoil. | 9,427 | 9 |
| 2 | `redline.glb` | Muscle car: a slab hood with rally stripes and twin scoops, a full-width chrome grille with round lamps, slab doors, a stock-car spoiler and bar tail lamps. | 8,568 | 9 |
| 3 | `afterglow.glb` | Low wedge GT: a pearl splitter, shoulder lamp strips, sculpted sidepods, a louvred engine deck between haunches and a swan-neck wing over a light blade. | 9,376 | 9 |
| 4 | `limewire.glb` | Rally buggy: a zigzag-striped snout behind a bull bar with four rally lamps, side tubs with rub strips, a chrome air cleaner and a roll hoop over a light bar. | 9,734 | 9 |
| 5 | `silver-arrow.glb` | Golden-age streamliner: a strapped, louvred bonnet with a chrome hinge, an oval slatted grille between teardrop lamp pods, race roundels, side headers and a cut-off boat tail with a lamp bar. | 9,063 | 9 |
| 6 | `boilermaker-xtra-special.glb` | Steam-locomotive roadster: a black enamel boiler with brass bands, a copper-capped stack, a smokebox headlamp over an 01 plate, a slatted cowcatcher, side tanks with XTRA SPECIAL maker plates and a coal tender. | 9,942 | 10 |

Every body carries its race number on a cream plate, 0.26 × 0.12 m, between the tail lamps:
Gold Rush 49, Riptide 12, Redline 70, Afterglow 77, Limewire 44, Silver Arrow 25 and Boilermaker
01. Gold Rush and Silver Arrow repeat it in roundels on both flanks. The tail lamps are round
lenses at least 125 mm across or bars at least 300 × 60 mm, each in a dark bezel.

Every body has a sculpted bucket seat with a low back, so the driver's shoulders read from the
chase camera. The seat shell is in the garage paint and 0.02 m pearl piping outlines it, so the
back stands out against dark suits on any paint. The cushion and back pad are in the shadow tone.
Under the seat, a gunmetal chassis tray with a ladder frame and axles still reads when a kart
flips over.

`racing/kart.gd` builds the steering wheel, which is not part of the GLBs. Its graphite grip
(#3a3f4f, roughness 0.55) is a 22 mm tube on a 0.141 m rim, 48 segments around by 16 across, so
the rim shows no facets up close. Three tapered spokes in the garage paint, at 3, 6 and 9 o'clock,
run from 18 mm in radius at the hub to 12 mm at the grip. The paint hub disc is 50 mm in radius
and 20 mm deep, with a cream badge 30 mm in radius, and a paint wrap marks 12 o'clock. The
drivers' hands close around the grip, so `RIM` and `RIM_TUBE` in `_build_steering_wheel` set
their clearance. Every kart shares the wheel's meshes and its grip material, and the wheel takes
three draw calls.

In Pennant Survival, `racing/kart.gd` flies one pennant for each shield a driver has left. They
fly from a 1.18 m whip mast in the pearl trim at (−0.17, 0.62, −0.72) in shell space, behind the
seat on the side away from the item hand. The pennants stream back and outboard so the chase
camera sees their faces, droop when the kart is slow and flutter faster with speed. Each is the
garage paint with a hoist band in dark graphite (#232838) or cream (#fff3da), whichever stands out
more from the paint, so every team and garage paint flies two tones at least 3.7:1 apart. A lost
shield's pennant tears off and blows away, and a knocked-out kart's last pennant flies on after
the kart hides. The mast and pennants take two draw calls and cast no shadows, and karts with the
same paint share pennant meshes. Other battle modes and races fly none. Battles are local only,
so nothing goes over LAN.

The `KartPaint`, `KartAccent` and `KartShade` surfaces are repainted in `_mount_bodywork` with the
garage paint, its pearl trim and its shadow tone; the colours in the files are previews. The paint
is lacquered: metallic 0.3 and roughness 0.35 under a full clear coat of roughness 0.05, with a
soft rim light. The trim and shadow tone carry a 0.8 coat. Godot's glTF import keeps no clear
coat, so `_build_body` sets these finishes and the coats in the files only preview them in
Blender. Stripes and roundels put a `KartAccent` core inside a `KartShade` outline, so they still
read on light paints, where the trim comes out close to the paint. The fixed finishes are Chrome,
Gunmetal, Satin Black, Headlamp Lens, Plate Cream (#fff3da) and Tail Lamp Lens, which glows at
emission strength 3 so the tail lamps read from the chase camera. Chrome is a steel grey (#c9cdd5,
metallic 0.8, roughness 0.25) rather than a mirror, so bumpers, grilles and rims stay light on
quality tiers that have no reflection source and light them with ambient alone. Boilermaker uses
Black Enamel, Brass, Copper and Warm Lamp Lens in place of Chrome, Satin Black and Headlamp Lens.
The race numbers and the XTRA SPECIAL plates are meshed from Blender's built-in text font (Bfont),
with the figures in the body's dark finish.

## Wheels

`wheels.glb` holds three tires (`TireSlick`, `TireBlock`, `TireTurbine`) and three rims (`Rim0`,
`Rim1`, `Rim2`) that `_build_wheel` pairs by wheel model. Each body runs its own set, listed in
`KartCatalog.WHEELS`:

| Model | Tire | Bodies | Tire triangles | Rim triangles | Set of four |
| --- | --- | --- | --- | --- | --- |
| 0 | Slicks: a smooth centre rib between 24 shoulder lugs a side | Redline, Silver Arrow | 2,320 | 1,050 | 13,480 |
| 1 | Block tread: four staggered rows of 24 blocks | Gold Rush, Limewire, Boilermaker | 2,640 | 1,042 | 14,728 |
| 2 | Turbine chevrons: 28 directional chevrons that lead with their tips | Riptide, Afterglow | 2,416 | 978 | 13,576 |

Tread blocks stand 20 mm above the groove floor. Every tire has two fixed finishes: a matte
`Tread` (#1c1d22, roughness 0.9) on the crown, shoulders and blocks, and a satin `Sidewall`
(#3a3c44, roughness 0.65) with a raised ring at three quarters of the radius. Both cull back
faces, because the tires are closed. The rims' `KartAccent` surface takes the garage trim. Tires
are authored in tread space and stay inside the torus that seats them on the road, so the tire
clearance checks keep passing.

## Sources and rebuilding

The build scripts in [source](source/) rebuild everything in Blender 5.2 or newer. Run them from
the repository root:

```sh
blender -b --factory-startup --python art/karts/source/author_bodies.py        # six bodies
blender -b --factory-startup --python art/karts/source/author_boilermaker.py   # Boilermaker
blender -b --factory-startup --python art/karts/source/author_wheels.py        # wheels
godot --headless --path . --editor --import --quit
```

- `kit.py` is the shared modelling kit: lofts of superellipse sections with rolled edges, rounded
  boxes, lathes, tubes and conforming stripes. Each helper adds one named object with one material,
  and `Kart.export` joins copies of the parts into the single GLB mesh.
- `body_parts.py` holds the shared fittings: the bucket seat, the chassis tray and axles, the
  megaphones, valances and lamps, and the `Finish` materials.
- `author_bodies.py` builds the six bodies into `kart-bodies.blend` and their GLBs.
  `-- --only=riptide,redline` exports just those bodies without saving the .blend, and
  `-- --parts` lists the triangle cost of each part.
- `author_boilermaker.py` builds `boilermaker-xtra-special.blend` and its GLB.
- `author_wheels.py` builds `wheels.blend` and `wheels.glb`, and prints the rim offsets that
  `RIM_FACE` in `kart.gd` uses.
- `author_motion.py` writes the motion data that Godot samples. `kart-motion.blend` has a chassis
  and rider control with separate actions named for each take; select the matching chassis and
  rider actions in Blender's Action Editor to review a take together.

The scripts write the same GLB bytes when their source is unchanged, so `git status` shows which
bodies a change touched. The .blend files are saved again on every full run. Game imports use the
GLBs and JSON directly.
