# Campus map sources

The campus layout uses the supplied PurdueMap repository's `purdue_roads.json`, `purdue_campus_buildings.json`, and `modular/manifest.json`. Road and footprint data © OpenStreetMap contributors under the Open Database License. [OpenStreetMap copyright and license](https://www.openstreetmap.org/copyright).

The landmark scene contains exports of PurdueMap's modular Blender buildings, placed in the specified campus coordinate system at 0.65× scale. Road racing widths, rounded turns, grass and trees are gameplay adaptations. The campus circuits use race-only openings in the imported WALC, Stewart Center, and Purdue Memorial Union shells. The modeled atrium, foyer and arcade follow the finish and architectural cues of their real counterparts. The playable openings, room dimensions, furniture arrangements, and lap connections are adapted for racing.

- WALC's daylight, layered glazing, timber ceiling, and reading spaces draw on the [Turner project interiors](https://www.turnerconstruction.com/projects/purdue-university-wilmeth-active-learning-center).
- Stewart's public foyer and library and gallery adjacencies draw on the [2024 Purdue Road School floor maps](https://www.roadschool.purdue.edu/maps/2024%20Stewart%20Center%20Maps.pdf). The stylized mural is original geometry.
- The Union's limestone, leaded glass, dark oak and public hall details draw on [Purdue's Union history](https://stories.purdue.edu/topic/the-purdue-memorial-union-turns-100/) and the PurdueMap Union model. The arcade reuses the game's campus mural and stained glass artwork.

Grissom Hall, St. Thomas Aquinas, Krannert, Materials and Electrical Engineering, and the Physics Skywalk use original procedural façades over the supplied campus footprints. The skywalk is drawn above the racing surface.

The race verges are original course dressing built from the active route. Bell Tower Circuit uses limestone garden terraces, clipped evergreens, and bronze urns. Union Run uses enamel and bronze marquees with opal light panels. The original `verge-finishes.png` is a seamless material bake with limestone grain in red and brushed enamel in green.

The Steam Works gantry, fountain garden, Union Exposition gateway and Flight Hall are original scenery modeled in `campus_event.gd`. The gantry and gateway span the race as overhead landmarks. Their supports and the two off-track exhibits sit beyond the barriers. The fountain water and gantry steam use original procedural shaders.

The copper-roofed bandstand on Bell Tower Circuit and student rocketry exhibit on Union Run are original scenery built in the same script. Both sit outside the course barriers.

Bell Tower Circuit’s conservatories and Union Run’s exhibition shelters are original roadside models built in `campus_streetscape.gd`.

The course profiles add rolling grades and narrower bends to both races. Bell Tower climbs the approach to the bandstand and crests before its closing bends. Union Run rolls toward the glider and crosses a raised bounce lane past the rocketry exhibit. Grass banks and gravel toes blend those grades into the surrounding campus.


The Boiler Loading Yards and Lantern Garden loops extend the playable campus courses. The embedded map and original landmark exports remain the source for the surrounding campus. Wabash Floodway, Foundry Shift, and Observatory Ridge are fictional regional courses with original procedural scenery and no external assets. Their road and kart simulation use the same bank profiles, and all courses have marked offset speed strips and service crossings.

Track design references: [Nintendo's Wave 6 gameplay video](https://www.nintendo.com/us/whatsnew/mario-kart-8-deluxe-booster-course-pass-funky-kong-pauline-and-more-join-the-race/), [Eurogamer's review](https://www.eurogamer.net/mario-kart-8-deluxe-review), and [Nintendo Life's review](https://www.nintendolife.com/reviews/nintendo-switch/mario_kart_8_deluxe). The references informed sector rhythm, corner readability, and racing line choices.
