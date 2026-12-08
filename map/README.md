# Campus map sources

The campus layout uses the supplied PurdueMap repository's `purdue_roads.json`, `purdue_campus_buildings.json`, and `modular/manifest.json`. Road and footprint data © OpenStreetMap contributors under the Open Database License. [OpenStreetMap copyright and license](https://www.openstreetmap.org/copyright).

The landmark scene contains exports of PurdueMap's modular Blender buildings, placed in the specified campus coordinate system at 0.65× scale. Road widths, rounded turns, and grass are gameplay adaptations. The campus circuits use race-only openings in the imported WALC, Stewart Center, and Purdue Memorial Union shells. The modeled atrium, foyer and arcade follow the finish and architectural cues of their real counterparts. The playable openings, room dimensions, furniture arrangements, and lap connections are adapted for racing.

The buildings that PurdueMap lists as finished come from separate exports in `map/buildings/`. See [Finished PurdueMap buildings](#finished-purduemap-buildings).

Bell Tower Circuit, Union Run, Atrium Dash, Stewart Switchback, and Union After Hours share an offline inventory of 2,011 individually mapped trees from central Purdue, West Lafayette. Tree coordinates © OpenStreetMap contributors under the Open Database License. A check against Purdue Arboretum's planted-tree inventory for the same area found 1,495 mapped points within 3 authored metres of an Arboretum record. Only OpenStreetMap coordinates are bundled. [OpenStreetMap copyright and license](https://www.openstreetmap.org/copyright) · [Purdue Arboretum GIS inventory](https://www.arcgis.com/home/item.html?id=7a0a911ea48d4c53891f8b8b5116e912)

Run `python3 map/import_campus_trees.py` to refresh the inventory. Pass `--osm-file` to rebuild from a saved OpenStreetMap XML extract. The importer takes individual `natural=tree` nodes and registers WGS84 coordinates to the existing layout using the origin at 40.4274° N, 86.9137° W and scale recovered from matching OpenStreetMap road and building vertices. The game retains each planted tree's coordinate, omits sites covered by the active road, interiors, and exhibits, and renders stylized crowns. The battle arena uses original scenery.

The course catalog resolves authored centerlines, widths, banks, pickup sites, and track devices once per course. Previews and scenery consume those same samples, and the racing map publishes them in world scale for driving and collision. Outdoor racing roads gained 0.61 world units of total width, with a smaller 0.29-unit gain through indoor sections and a gradual transition at their entrances.

- WALC's daylight, layered glazing, timber ceiling, and reading spaces draw on the [Turner project interiors](https://www.turnerconstruction.com/projects/purdue-university-wilmeth-active-learning-center).
- Stewart's public foyer and library and gallery adjacencies draw on the [2024 Purdue Road School floor maps](https://www.roadschool.purdue.edu/maps/2024%20Stewart%20Center%20Maps.pdf). The stylized mural is original geometry.
- The Union's limestone, leaded glass, dark oak and public hall details draw on [Purdue's Union history](https://stories.purdue.edu/topic/the-purdue-memorial-union-turns-100/) and the PurdueMap Union model. The arcade reuses the game's campus mural and stained glass artwork.

Materials and Electrical Engineering, the Physics Skywalk and, on Union Run, St. Thomas Aquinas use original procedural façades over the supplied campus footprints. The skywalk is drawn above the racing surface.

The race verges are original course dressing built from the active route. Bell Tower Circuit uses limestone garden terraces, clipped evergreens, and bronze urns. Union Run uses enamel and bronze marquees with opal light panels. Atrium Dash shares Bell Tower's palette outdoors, Stewart Switchback dresses its outdoor stretches in limestone and gold, and Union After Hours lights Union teal and cream at dusk. The original `verge-finishes.png` is a seamless material bake with limestone grain in red and brushed enamel in green.

A wall of tall shade trees in the course dressing closes the long lawn views. Beyond the ground plot, `campus_horizon.gd` and `horizon.gdshader` ring each course with an original procedural horizon of low campus silhouettes, a water tower, layered tree lines and a far ridge. Both are original and use no third-party assets.

The Steam Works gantry, fountain garden, Union Exposition gateway and Flight Hall are original scenery modeled in `campus_event.gd`. The gantry and gateway span the race as overhead landmarks. Their supports and the two off-track exhibits sit beyond the barriers. The fountain water and gantry steam use original procedural shaders.

The copper-roofed bandstand on Bell Tower Circuit and student rocketry exhibit on Union Run are original scenery built in the same script. Both sit outside the course barriers.

Bell Tower Circuit’s conservatories and Union Run’s exhibition shelters are original roadside models built in `campus_streetscape.gd`.

The course profiles add rolling grades and narrower bends to both races. Bell Tower climbs the approach to the bandstand and crests before its closing bends. Union Run rolls toward the glider and crosses a raised bounce lane past the rocketry exhibit. Grass banks and gravel toes blend those grades into the surrounding campus.

The Boiler Loading Yards and Lantern Garden loops extend the playable campus courses. Student club stands and rotating exhibits fill outdoor verges along the longer runs in the five retained central circuits. The embedded map and original landmark exports remain the source for the surrounding campus.

Engineering Mall Showdown adapts Engineering Mall as a Battle arena. It reuses PurdueMap's campus landmarks and surrounds an original procedural [Engineering Fountain](https://en.wikipedia.org/wiki/Engineering_Fountain) with student design expo scenery.

Track design references: [Nintendo's Wave 6 gameplay video](https://www.nintendo.com/us/whatsnew/mario-kart-8-deluxe-booster-course-pass-funky-kong-pauline-and-more-join-the-race/), [Eurogamer's review](https://www.eurogamer.net/mario-kart-8-deluxe-review), and [Nintendo Life's review](https://www.nintendolife.com/reviews/nintendo-switch/mario_kart_8_deluxe). The references informed sector rhythm, corner readability, and racing line choices.

## Finished PurdueMap buildings

`map/buildings/` holds exterior-only exports of the buildings that PurdueMap's `finished_buildings/README.md` lists as finished. They come from PurdueMap commit `bcdaf8bb` (2026-12-07) and were made with `tools/purduemap/export.py`. Each sits at its PurdueMap campus placement at 0.65× scale. Its source materials are baked to vertex colours, and interiors and hidden faces are removed. `map/buildings/manifest.json` records each building's source library, PurdueMap object, revision, SHA-256 and footprint.

The models are authored in PurdueMap, the Blender campus project supplied by the game's owner. Its `finished_buildings/README.md` lists them as finished buildings assigned to the owner. PurdueMap has no licence file, and this repository adds none for the exports. PurdueMap outlines and places each model from mapped building footprints, either OpenStreetMap outlines from its `purdue_campus_buildings.json` Overpass extract or Purdue GIS building footprints, and models the heights, roofs and façades itself. OpenStreetMap outlines © OpenStreetMap contributors under the Open Database License. [OpenStreetMap copyright and license](https://www.openstreetmap.org/copyright).

The Purdue GIS footprints come from `BuildingShapes`, a public hosted feature layer that Purdue University publishes on ArcGIS Online under the owner account `online_purdue`. [ArcGIS item](https://www.arcgis.com/home/item.html?id=500b3d06f76944b6a280906371fc97eb) · [feature layer](https://services1.arcgis.com/mLNdQKiKsj5Z5YMN/arcgis/rest/services/BuildingShapesZip4/FeatureServer/0). PurdueMap read features from it starting 2026-10-22. Its location evidence, `research/second_pass/shared/official_location_matches.json`, matches 21 of the 23 exports to a feature; University Lutheran Church and Seng-Liang Wang Hall have no match. Some models take their outline from a feature, as the Robert E. Heine Pharmacy Building does from feature 606. The layer publishes no licence or terms of use. As checked on 2026-12-08, the item's terms of use, credits and description are blank, the service and layer have no copyright text, and the item metadata states no use constraints. Campus Circuit uses these footprints only as they are built into the PurdueMap models supplied by the game's owner, and it bundles no GIS records.

| Building | Export | PurdueMap source at `bcdaf8bb` | Revision |
| --- | --- | --- | --- |
| Bell Tower | `bell_tower.glb` | `modular/buildings/bell_tower.blend` | r05 |
| Brown Laboratory of Chemistry | `brown_laboratory_of_chemistry.glb` | `modular/buildings/brown_laboratory_of_chemistry.blend` | r04 |
| Class of 1950 Lecture Hall | `class_of_1950.glb` | `modular/buildings/class_of_1950.blend` | r04 |
| Dudley Hall | `dudley_hall.glb` | `modular/buildings/dudley_hall.blend` | r03 |
| Electrical Engineering (Brown Family Hall) | `electrical_engineering.glb` | `modular/buildings/electrical_engineering.blend` | r06 |
| Grissom Hall | `grissom_hall.glb` | `modular/buildings/massing_grissom_hall_01fd0e0.blend` | r05 |
| Hall of Data Science and AI | `hall_of_data_science_and_ai.glb` | `modular/buildings/massing_hall_of_data_science_and_ai_dsai_c8a41cc.blend` | r03 |
| Hampton Hall of Civil Engineering | `hampton_hall.glb` | `modular/buildings/massing_hampton_hall_of_civil_engineering_hamp_9715f0e.blend` | r05 |
| Helen B. Schleman Hall | `schleman_hall.glb` | `modular/buildings/massing_schleman_hall_schm_ad4b05b.blend` | r05 |
| Krannert Building | `krannert_building.glb` | `modular/buildings/krannert_building.blend` | r04 |
| Marriott Hall | `marriott_hall.glb` | `modular/buildings/massing_marriot_hall_7cd3eb5.blend` | r04 |
| Physics Building | `physics_building.glb` | `modular/buildings/physics_building_phys_3bf42f3.blend` | r04 |
| Purdue Armory | `armory.glb` | `modular/buildings/armory.blend` | r06 |
| Purdue Memorial Union | `purdue_memorial_union.glb` | `modular/buildings/purdue_memorial_union.blend` | r04 |
| Purdue University Student Health Center | `student_health_center.glb` | `modular/buildings/massing_student_health_center_push_1200c3b.blend` | r06 |
| Robert E. Heine Pharmacy Building | `heine_pharmacy.glb` | `modular/buildings/heine_pharmacy.blend` | r05 |
| Seng-Liang Wang Hall | `wang_hall.glb` | `modular/buildings/massing_wang_hall_wang_0dac5ab.blend` | r02 |
| St. Thomas Aquinas Center | `st_thomas_aquinas.glb` | `modular/buildings/massing_st_thomas_aquinas_5535390.blend` | r04 |
| Stanley Coulter Hall | `stanley_coulter_hall.glb` | `modular/buildings/stanley_coulter_hall.blend` | r05 |
| Steven C. Beering Hall | `beering_hall.glb` | `modular/buildings/beering_hall.blend` | r07 |
| University Hall | `university_hall.glb` | `modular/buildings/university_hall.blend` | r06 |
| University Lutheran Church | `university_lutheran_church.glb` | `modular/buildings/massing_university_lutheran_church_20903f1.blend` | r04 |
| Winthrop E. Stone Hall | `stone_hall.glb` | `modular/buildings/massing_stone_hall_ston_d3f479a.blend` | r06 |

The exports replace the landmark scene's Bell Tower and Purdue Memorial Union and the procedural façades of the campus footprints they cover. They are adapted for racing:

- A course leaves out a building its route runs through and keeps what that building would replace. Bell Tower Circuit and Atrium Dash leave out Brown Laboratory, and Union Run leaves out St. Thomas Aquinas. Union Run and Union After Hours drive through the race openings of the landmark scene's Union shell, so they keep that shell instead of the Purdue Memorial Union export. `SKIPPED_COURSES` in `map/purduemap_buildings.gd` lists these.
- The Physics Building's skybridge is left out, so the procedural Physics Skywalk still spans Bell Tower Circuit.
- Entrance landings, terraces and low steps that stand clear of the walls are removed within 3 units of a course road, so nothing low reaches the roads. Elsewhere they stay.
