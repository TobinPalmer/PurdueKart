# Campus map sources

The campus layout uses the supplied PurdueMap repository's `purdue_roads.json`, `purdue_campus_buildings.json`, and `modular/manifest.json`. Road and footprint data © OpenStreetMap contributors under the Open Database License. [OpenStreetMap copyright and license](https://www.openstreetmap.org/copyright).

The landmark scene contains exports of PurdueMap's modular Blender buildings, placed in the specified campus coordinate system at 0.65× scale. Road racing widths, rounded turns, grass and trees are gameplay adaptations. The Union Run course cuts through an adapted race lobby in Purdue Memorial Union's east wing, with new entry openings and arcade set dressing.

Grissom Hall, St. Thomas Aquinas, Krannert, Materials and Electrical Engineering, and the Physics Skywalk use original procedural façades over the supplied campus footprints. The skywalk is drawn above the racing surface.

The race verges are original course dressing built from the active route. Bell Tower Circuit uses limestone garden terraces, clipped evergreens, and bronze urns. Union Run uses enamel and bronze marquees with opal light panels. The original `verge-finishes.png` is a seamless material bake with limestone grain in red and brushed enamel in green.

The Steam Works gantry, fountain garden, Union Exposition gateway and Flight Hall are original scenery modeled in `campus_event.gd`. The gantry and gateway span the race as overhead landmarks. Their supports and the two off-track exhibits sit beyond the barriers. The fountain water and gantry steam use original procedural shaders.

The copper-roofed bandstand on Bell Tower Circuit and student rocketry exhibit on Union Run are original scenery built in the same script. Both sit outside the course barriers.

Bell Tower Circuit’s conservatories and Union Run’s exhibition shelters are original roadside models built in `campus_streetscape.gd`.

The course profiles add rolling grades and narrower bends to both races. Bell Tower climbs the approach to the bandstand and crests before its closing bends. Union Run rolls toward the glider and crosses a raised bounce lane past the rocketry exhibit. Grass banks and gravel toes blend those grades into the surrounding campus.
