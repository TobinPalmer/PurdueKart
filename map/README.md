# Campus map sources

The campus layout uses the supplied PurdueMap repository's `purdue_roads.json`, `purdue_campus_buildings.json`, and `modular/manifest.json`. Road and footprint data © OpenStreetMap contributors under the Open Database License. [OpenStreetMap copyright and license](https://www.openstreetmap.org/copyright).

The landmark scene contains exports of PurdueMap's modular Blender buildings, placed in the specified campus coordinate system at 0.65× scale. Road widths, rounded turns, and grass are gameplay adaptations. The campus circuits use race-only openings in the imported WALC, Stewart Center, and Purdue Memorial Union shells. The modeled atrium, foyer and arcade follow the finish and architectural cues of their real counterparts. The playable openings, room dimensions, furniture arrangements, and lap connections are adapted for racing.

Bell Tower Circuit, Union Run, Atrium Dash, Stewart Switchback, and Union After Hours share an offline inventory of 2,011 individually mapped trees from central Purdue, West Lafayette. Tree coordinates © OpenStreetMap contributors under the Open Database License. A check against Purdue Arboretum's planted-tree inventory for the same area found 1,495 mapped points within 3 authored metres of an Arboretum record. Only OpenStreetMap coordinates are bundled. [OpenStreetMap copyright and license](https://www.openstreetmap.org/copyright) · [Purdue Arboretum GIS inventory](https://www.arcgis.com/home/item.html?id=7a0a911ea48d4c53891f8b8b5116e912)

Run `python3 map/import_campus_trees.py` to refresh the inventory. Pass `--osm-file` to rebuild from a saved OpenStreetMap XML extract. The importer takes individual `natural=tree` nodes and registers WGS84 coordinates to the existing layout using the origin at 40.4274° N, 86.9137° W and scale recovered from matching OpenStreetMap road and building vertices. The game retains each planted tree's coordinate, omits sites covered by the active road, interiors, and exhibits, and renders stylized crowns. The battle arena uses original scenery.

The course catalog resolves authored centerlines, widths, banks, pickup sites, and track devices once per course. Previews and scenery consume those same samples, and the racing map publishes them in world scale for driving and collision. Outdoor racing roads gained 0.61 world units of total width, with a smaller 0.29-unit gain through indoor sections and a gradual transition at their entrances.

- WALC's daylight, layered glazing, timber ceiling, and reading spaces draw on the [Turner project interiors](https://www.turnerconstruction.com/projects/purdue-university-wilmeth-active-learning-center).
- Stewart's public foyer and library and gallery adjacencies draw on the [2024 Purdue Road School floor maps](https://www.roadschool.purdue.edu/maps/2024%20Stewart%20Center%20Maps.pdf). The stylized mural is original geometry.
- The Union's limestone, leaded glass, dark oak and public hall details draw on [Purdue's Union history](https://stories.purdue.edu/topic/the-purdue-memorial-union-turns-100/) and the PurdueMap Union model. The arcade reuses the game's campus mural and stained glass artwork.

Grissom Hall, St. Thomas Aquinas, Krannert, Materials and Electrical Engineering, and the Physics Skywalk use original procedural façades over the supplied campus footprints. The skywalk is drawn above the racing surface.

The race verges are original course dressing built from the active route. Bell Tower Circuit uses limestone garden terraces, clipped evergreens, and bronze urns. Union Run uses enamel and bronze marquees with opal light panels. The original `verge-finishes.png` is a seamless material bake with limestone grain in red and brushed enamel in green.

The Steam Works gantry, fountain garden, Union Exposition gateway and Flight Hall are original scenery modeled in `campus_event.gd`. The gantry and gateway span the race as overhead landmarks. Their supports and the two off-track exhibits sit beyond the barriers. The fountain water and gantry steam use original procedural shaders.

The copper-roofed bandstand on Bell Tower Circuit and student rocketry exhibit on Union Run are original scenery built in the same script. Both sit outside the course barriers.

Bell Tower Circuit’s conservatories and Union Run’s exhibition shelters are original roadside models built in `campus_streetscape.gd`.

The course profiles add rolling grades and narrower bends to both races. Bell Tower climbs the approach to the bandstand and crests before its closing bends. Union Run rolls toward the glider and crosses a raised bounce lane past the rocketry exhibit. Grass banks and gravel toes blend those grades into the surrounding campus.

The Boiler Loading Yards and Lantern Garden loops extend the playable campus courses. Student club stands and rotating exhibits fill outdoor verges along the longer runs in the five retained central circuits. The embedded map and original landmark exports remain the source for the surrounding campus.

Wiley Hall Block Party starts on Martin Jischke Drive, uses boosted ramps to climb to Tarkington's east roof, crosses the courtyard to Wiley's west roof, and descends into the dining plaza. The elevated race decks, skybridge, rooftop gardens, and watch parties are race-day additions. The Wiley, Tarkington and Owen dorms, Rankin Track & Field, the Córdova Recreation Center, Ford Dining Court, campus clubs, and the event stage use original procedural geometry. The rough dorm footprints and street locations are based on [OpenStreetMap's Wiley Hall relation](https://www.openstreetmap.org/relation/12647701) and [Tarkington Hall relation](https://www.openstreetmap.org/relation/12647702).

The Ross–Ade Stadium course starts outside on Ross Ade Drive, rounds the stadium, threads through the ticket plaza, then runs a winding, full race-width loop along all four seating sections before exiting through a separate south gate. The outer position and orientation use [OpenStreetMap's stadium footprint](https://www.openstreetmap.org/way/614516704). The football field, seating, gates, press box, lighting, scoreboard and athletic district, including Mackey Arena, use original procedural geometry. The field has a moving warmup team and scoreboard. Dimensions, banks and racing gates are adapted for kart racing. Both courses use timed lane boosts and moving service crossings.

Engineering Mall Showdown adapts Engineering Mall as a Battle arena. It reuses PurdueMap's campus landmarks and surrounds an original procedural [Engineering Fountain](https://en.wikipedia.org/wiki/Engineering_Fountain) with student design expo scenery.

Track design references: [Nintendo's Wave 6 gameplay video](https://www.nintendo.com/us/whatsnew/mario-kart-8-deluxe-booster-course-pass-funky-kong-pauline-and-more-join-the-race/), [Eurogamer's review](https://www.eurogamer.net/mario-kart-8-deluxe-review), and [Nintendo Life's review](https://www.nintendolife.com/reviews/nintendo-switch/mario_kart_8_deluxe). The references informed sector rhythm, corner readability, and racing line choices.
