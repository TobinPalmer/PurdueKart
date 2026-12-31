# Campus map sources

The campus layout uses the supplied PurdueMap repository's `purdue_roads.json`, `purdue_campus_buildings.json`, and `modular/manifest.json`. Road and footprint data © OpenStreetMap contributors under the Open Database License. [OpenStreetMap copyright and license](https://www.openstreetmap.org/copyright).

`map/landmarks/` holds one export per PurdueMap modular Blender building, so a course loads only the ones it shows. They are placed in the specified campus coordinate system at 0.65× scale. Road widths, rounded turns, and grass are gameplay adaptations. The campus circuits use race-only openings in the imported WALC, Stewart Center, and Purdue Memorial Union shells. The modeled atrium, foyer and arcade follow the finish and architectural cues of their real counterparts. The playable openings, room dimensions, furniture arrangements, and lap connections are adapted for racing.

The buildings that PurdueMap lists as finished come from separate exports in `map/buildings/`. See [Finished PurdueMap buildings](#finished-purduemap-buildings).

All eleven circuits share an offline inventory of 4,235 mapped trees around Purdue, West Lafayette. Tree coordinates © OpenStreetMap contributors under the Open Database License. An earlier check of the original 2,011 central campus trees against Purdue Arboretum's planted-tree inventory found 1,495 mapped points within 3 authored metres of an Arboretum record. Only OpenStreetMap coordinates are bundled. [OpenStreetMap copyright and license](https://www.openstreetmap.org/copyright) · [Purdue Arboretum GIS inventory](https://www.arcgis.com/home/item.html?id=7a0a911ea48d4c53891f8b8b5116e912)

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

`map/buildings/` holds exterior-only exports of the buildings that PurdueMap's `finished_buildings/README.md` lists as finished. The first 80 use PurdueMap commit `35e438b2`. The 45 additions use `cbf60712`, which lists the same revisions for the earlier 80. All were made with `tools/purduemap/export.py`. Each sits at its PurdueMap campus placement at 0.65× scale. Its source materials are baked to vertex colours, and interiors and hidden faces are removed. `map/buildings/manifest.json` records each building's source library, PurdueMap object, revision, SHA-256 and footprint.

The models are authored in PurdueMap, the Blender campus project supplied by the game's owner. Its `finished_buildings/README.md` lists them as finished buildings assigned to the owner. PurdueMap has no licence file, and this repository adds none for the exports. PurdueMap outlines and places each model from mapped building footprints, either OpenStreetMap outlines from its `purdue_campus_buildings.json` Overpass extract or Purdue GIS building footprints, and models the heights, roofs and façades itself. OpenStreetMap outlines © OpenStreetMap contributors under the Open Database License. [OpenStreetMap copyright and license](https://www.openstreetmap.org/copyright).

The Purdue GIS footprints come from `BuildingShapes`, a public hosted feature layer that Purdue University publishes on ArcGIS Online under the owner account `online_purdue`. [ArcGIS item](https://www.arcgis.com/home/item.html?id=500b3d06f76944b6a280906371fc97eb) · [feature layer](https://services1.arcgis.com/mLNdQKiKsj5Z5YMN/arcgis/rest/services/BuildingShapesZip4/FeatureServer/0). PurdueMap read features from it starting 2026-10-22. Its location evidence, `research/second_pass/shared/official_location_matches.json`, matched 21 of the original 23 exports to a feature. University Lutheran Church and Seng-Liang Wang Hall have no match. Some models take their outline from a feature, as the Robert E. Heine Pharmacy Building does from feature 606. The layer publishes no licence or terms of use. As checked on 2026-12-08, the item's terms of use, credits and description are blank, the service and layer have no copyright text, and the item metadata states no use constraints. Campus Circuit uses these footprints only as they are built into the PurdueMap models supplied by the game's owner, and it bundles no GIS records.

The Varsity and Discovery Cups use original game interiors in Mackey Arena, Lambert Fieldhouse, the Burke Aquatic Center, Smalley Center, Birck, Bindley, Wiley Hall, Frieda Parker Hall, Wiley Dining Court and Lilly Hall. Race-specific ground floors replace the lower façades while the course is active. The track determines the door openings. Room dimensions, furnishings and connections are gameplay adaptations.

| Building | Export | Source commit | PurdueMap library | Revision |
| --- | --- | --- | --- | --- |
| Alpha Chi Omega — Alpha Beta Chapter (851 David Ross Rd.) | `alpha_chi_omega_fid765.glb` | `cbf60712` | `modular/buildings/alpha_chi_omega_fid765.blend` | r02 |
| Alpha Chi Rho Fraternity — Alpha Phi Chapter (27 N. Russell St.) | `alpha_chi_rho.glb` | `35e438b2` | `modular/buildings/massing_alpha_chi_rho_0cb591a.blend` | r02 |
| Alpha Gamma Rho Fraternity (607 N. University St.) | `house_301841253.glb` | `35e438b2` | `modular/buildings/massing_house_301841253_f0b3be3.blend` | r02 |
| Alpha Omicron Pi Sorority — Phi Upsilon Chapter (242 S. Grant St.) | `house_970455277.glb` | `cbf60712` | `modular/buildings/house_970455277_a3fb72a.blend` | r03 |
| Alpha Phi Sorority — Delta Mu Chapter (801 David Ross Rd.) | `house_301841331.glb` | `cbf60712` | `modular/buildings/house_301841331_735e92f.blend` | r02 |
| Alpha Xi Delta — Alpha Eta Chapter House (519 N. University St) | `house_301841248.glb` | `35e438b2` | `modular/buildings/massing_house_301841248_fe939c7.blend` | r02 |
| Arthur G. Hansen Life Sciences Research Building (HANS) | `hansen_life_sciences.glb` | `35e438b2` | `modular/buildings/hansen_life_sciences.blend` | r03 |
| Asian American and Asian Resource and Cultural Center (AAARCC, 915 Fifth St) | `asian_american_resource_and_cultural_center.glb` | `35e438b2` | `modular/buildings/asian_american_resource_and_cultural_center.blend` | r02 |
| Baptist Student Foundation ("The Found at Purdue", 200 N. Russell St.) | `baptist_student_foundation.glb` | `35e438b2` | `modular/buildings/massing_baptist_student_foundation_c3d8114.blend` | r03 |
| Bell Tower | `bell_tower.glb` | `35e438b2` | `modular/buildings/bell_tower.blend` | r05 |
| Beta Theta Pi Fraternity — Beta Mu Chapter (150 Littleton St.) | `beta_theta_pi_fid826.glb` | `cbf60712` | `modular/buildings/beta_theta_pi_fid826.blend` | r04 |
| Bill and Sally Hanley Hall (HNLY, 1202 Mitch Daniels Blvd) | `hanley_hall.glb` | `cbf60712` | `modular/buildings/hanley_hall_c8a4551.blend` | r02 |
| Bindley Bioscience Center (BIND, 1203 Mitch Daniels Blvd.) | `bindley_bioscience_center.glb` | `35e438b2` | `modular/buildings/bindley_bioscience_center.blend` | r02 |
| Birck Nanotechnology Center (BRK, 1205 Mitch Daniels Blvd.) | `birck_nanotechnology_center.glb` | `35e438b2` | `modular/buildings/birck_nanotechnology_center.blend` | r03 |
| Black Cultural Center (BCC, 1100 Third St.) | `black_cultural_center.glb` | `35e438b2` | `modular/buildings/black_cultural_center.blend` | r02 |
| Brown Laboratory of Chemistry | `brown_laboratory_of_chemistry.glb` | `35e438b2` | `modular/buildings/brown_laboratory_of_chemistry.blend` | r04 |
| Campus Edge on Pierce (134 Pierce St.) | `campus_edge.glb` | `cbf60712` | `modular/buildings/campus_edge_343e3d8.blend` | r03 |
| Chauncey Cooperative (215 S. Chauncey Ave) | `chauncey_cooperative_fid805.glb` | `cbf60712` | `modular/buildings/chauncey_cooperative_fid805.blend` | r02 |
| Chi Omega — Chi Beta Chapter (402 Waldron St.) | `chi_omega.glb` | `35e438b2` | `modular/buildings/massing_chi_omega_a9eb08d.blend` | r04 |
| Chi Psi Fraternity Lodge (950 David Ross Rd.) | `chi_psi.glb` | `cbf60712` | `modular/buildings/chi_psi.blend` | r02 |
| Class of 1950 Lecture Hall | `class_of_1950.glb` | `35e438b2` | `modular/buildings/class_of_1950.blend` | r04 |
| Convergence Center for Innovation and Collaboration (101 Foundry Dr.) | `convergence_center.glb` | `cbf60712` | `modular/buildings/convergence_center.blend` | r02 |
| Delta Delta Delta — Gamma Iota Chapter (1200 Tower Dr.) | `house_301841333.glb` | `cbf60712` | `modular/buildings/house_301841333_affe21e.blend` | r02 |
| Delta Sigma Phi (341 Northwestern Ave) | `house_860826641.glb` | `35e438b2` | `modular/buildings/massing_house_860826641_2c90f97.blend` | r02 |
| Delta Tau Delta (400 Northwestern Ave) | `delta_tau_delta.glb` | `35e438b2` | `modular/buildings/massing_delta_tau_delta_e06b0b5.blend` | r07 |
| Drew and Brittany Brees Student-Athlete Academic Center + Holloway Gymnasium (BRES, 1000 N. John R. Wooden Dr) | `brees_student_athletic_academic_center.glb` | `cbf60712` | `modular/buildings/brees_student_athletic_academic_center.blend` | r02 |
| Dudley Hall | `dudley_hall.glb` | `35e438b2` | `modular/buildings/dudley_hall.blend` | r03 |
| Duhme (Ophelia) Residence Hall (DUHM, Windsor Halls) | `duhme_ophelia_residence_hall.glb` | `cbf60712` | `modular/buildings/duhme_ophelia_residence_hall_1bb4e9c.blend` | r04 |
| Electrical Engineering (Brown Family Hall) | `electrical_engineering.glb` | `35e438b2` | `modular/buildings/electrical_engineering.blend` | r06 |
| Ernest C. Young Hall (YONG, 155 S. Grant St.) | `young_hall_yong.glb` | `35e438b2` | `modular/buildings/massing_young_hall_yong_cae1b95.blend` | r02 |
| FUSE (720 Northwestern Ave.) | `fuse.glb` | `35e438b2` | `modular/buildings/massing_fuse_39cf4b5.blend` | r02 |
| Fairway Cooperative / Beta Upsilon Chi (1320 David Ross Rd.) | `fairway_cooperative.glb` | `cbf60712` | `modular/buildings/fairway_cooperative_2101b77.blend` | r02 |
| Faith West Community Center (1920 Northwestern Ave.) | `faith_west_community_center.glb` | `cbf60712` | `modular/buildings/faith_west_community_center_84aa829.blend` | r03 |
| FarmHouse Fraternity, Purdue Chapter (1028 Mitch Daniels Blvd.) | `farmhouse_fraternity_purdue_chapter.glb` | `35e438b2` | `modular/buildings/massing_farmhouse_fraternity_purdue_chapter_0b8908b.blend` | r02 |
| First Street Towers, Central (FSTC, 1250 W. State St.) | `first_street_towers_central_fstc.glb` | `35e438b2` | `modular/buildings/massing_first_street_towers_central_fstc_929924d.blend` | r02 |
| First Street Towers, West (FSTW, 1250 W. State St.) | `first_street_towers_west_fstw.glb` | `cbf60712` | `modular/buildings/first_street_towers_west_fstw_b6c3bbe.blend` | r03 |
| Forney Hall of Chemical Engineering (FRNY) | `forney_hall_of_chemical_engineering.glb` | `35e438b2` | `modular/buildings/massing_forney_hall_of_chemical_engineering_frny_d94ba3a.blend` | r05 |
| France A. Córdova Recreational Sports Center (CoRec, CREC) | `france_a_c_rdova_recreational_sports_center.glb` | `cbf60712` | `modular/buildings/france_a_c_rdova_recreational_sports_center_ae69df0.blend` | r03 |
| Frances M. Shealy Residence Hall (SHLY, Windsor Halls) | `shealy_frances_m_residence_hall.glb` | `cbf60712` | `modular/buildings/shealy_frances_m_residence_hall_a210e50.blend` | r03 |
| Franklin Levering Cary Quadrangle East (CQE) | `cary_quadrangle_east.glb` | `35e438b2` | `modular/buildings/massing_cary_quadrangle_east_cqe_230c813.blend` | r02 |
| Franklin Levering Cary Quadrangle South (CQS, 1016 W. Stadium Ave.) | `cary_quadrangle_south_cqs.glb` | `35e438b2` | `modular/buildings/massing_cary_quadrangle_south_cqs_7ee2283.blend` | r02 |
| Frederick L. Hovde Hall of Administration (HOVD) | `hovde_hall.glb` | `35e438b2` | `modular/buildings/hovde_hall.blend` | r03 |
| Frieda Parker Hall (PKRF, 401 N. Russell St.) | `frieda_parker_hall.glb` | `35e438b2` | `modular/buildings/frieda_parker_hall.blend` | r02 |
| Gamma Phi Beta Sorority — Delta Iota Chapter (810 David Ross Rd.) | `gamma_phi_beta.glb` | `cbf60712` | `modular/buildings/gamma_phi_beta.blend` | r02 |
| George A. Hawkins Hall (HAWK) | `hawkins_hall.glb` | `35e438b2` | `modular/buildings/massing_hawkins_hall_282335f.blend` | r02 |
| Grant Street Parking Garage (PGG, 120 N. Grant St.) | `grant_street_parking_garage_pgg.glb` | `35e438b2` | `modular/buildings/massing_grant_street_parking_garage_pgg_f46c894.blend` | r02 |
| Grissom Hall (GRIS) | `grissom_hall.glb` | `35e438b2` | `modular/buildings/massing_grissom_hall_01fd0e0.blend` | r05 |
| Hall of Data Science and AI (DSAI) | `hall_of_data_science_and_ai.glb` | `35e438b2` | `modular/buildings/massing_hall_of_data_science_and_ai_dsai_c8a41cc.blend` | r03 |
| Hampton Hall of Civil Engineering (HAMP) | `hampton_hall.glb` | `35e438b2` | `modular/buildings/massing_hampton_hall_of_civil_engineering_hamp_9715f0e.blend` | r05 |
| Harrison Street Parking Garage (PGH, 719 Clinic Dr.) | `harrison_street_parking_garage.glb` | `cbf60712` | `modular/buildings/harrison_street_parking_garage_823c7d2.blend` | r02 |
| Harvey W. Wiley Residence Hall (WILY, 500 N. Martin Jischke Dr.) | `wiley_hall.glb` | `35e438b2` | `modular/buildings/wiley_hall.blend` | r02 |
| Helen B. Schleman Hall (SCHM) | `schleman_hall.glb` | `35e438b2` | `modular/buildings/massing_schleman_hall_schm_ad4b05b.blend` | r05 |
| Henni's Hair Shop (121 Northwestern Ave.) | `henni_s_hair_shop.glb` | `cbf60712` | `modular/buildings/henni_s_hair_shop_57f732b.blend` | r02 |
| Herrick Laboratories / Herrick Acoustics (HERL, 140 S. Martin Jischke Dr) | `herrick_laboratories.glb` | `cbf60712` | `modular/buildings/herrick_laboratories_2138103.blend` | r03 |
| Hi Vine (302 Vine St.) | `hi_vine.glb` | `35e438b2` | `modular/buildings/massing_hi_vine_dbdf0c5.blend` | r02 |
| Hobart and Russell Creighton Hall of Animal Sciences (CRTN, 270 S. Russell St.) | `creighton_hall_of_animal_sciences_crtn.glb` | `35e438b2` | `modular/buildings/massing_creighton_hall_of_animal_sciences_crtn_a88d450.blend` | r02 |
| Horticulture Building (HORT, 625 Agriculture Mall Dr.) | `horticulture_building.glb` | `35e438b2` | `modular/buildings/horticulture_building.blend` | r02 |
| Islamic Society of Greater Lafayette (ISGL, 1022 First Street) | `islamic_societyof_greater_lafayette.glb` | `35e438b2` | `modular/buildings/massing_islamic_societyof_greater_lafayette_0130012.blend` | r02 |
| Jimmy John's Gourmet Sandwiches (311 W. State St.) | `jimmy_john_s.glb` | `35e438b2` | `modular/buildings/massing_jimmy_john_s_12edba1.blend` | r01 |
| John C. Smalley Center for Housing and Food Services Administration (SMLY, 1225 Third St.) | `smalley_center.glb` | `35e438b2` | `modular/buildings/massing_smalley_center_1902608.blend` | r03 |
| Krannert Building (KRAN) | `krannert_building.glb` | `35e438b2` | `modular/buildings/krannert_building.blend` | r04 |
| Latino Cultural Center at Purdue (LCC, 426 Waldron St.) | `latino_cultural_center_lcc.glb` | `35e438b2` | `modular/buildings/massing_latino_cultural_center_lcc_9cc71b3.blend` | r02 |
| Lilly Hall of Life Sciences (LILY) | `lilly_hall.glb` | `35e438b2` | `modular/buildings/massing_lilly_hall_e7fc13e.blend` | r02 |
| Lyles-Porter Hall (LYLE, 715 Clinic Dr.) | `lyles_porter_hall.glb` | `35e438b2` | `modular/buildings/lyles_porter_hall.blend` | r02 |
| Mackey Arena & Mackey Complex / SDAC | `mackey_arena.glb` | `35e438b2` | `modular/buildings/mackey_arena.blend` | r03 |
| Maclure Cooperative (128 Wiggins St.) | `maclure_cooperative.glb` | `cbf60712` | `modular/buildings/maclure_cooperative.blend` | r03 |
| Marc and Sharon Hagle Hall (HAGL, 1091 3rd St.) | `marc_and_sharon_hagle_hall_hagl.glb` | `35e438b2` | `modular/buildings/massing_marc_and_sharon_hagle_hall_hagl_071ffd6.blend` | r02 |
| Marriott Hall (MRRT) | `marriott_hall.glb` | `35e438b2` | `modular/buildings/massing_marriot_hall_7cd3eb5.blend` | r04 |
| Martin C. Jischke Hall of Biomedical Engineering (MJIS, 206 S. Martin Jischke Dr.) | `martin_c_jischke_hall_of_biomedical_engineering.glb` | `cbf60712` | `modular/buildings/martin_c_jischke_hall_of_biomedical_engineering_1a34d6a.blend` | r02 |
| Materials Science and Electrical Engineering (MSEE) | `materials_science_and_electrical_engineering_msee.glb` | `35e438b2` | `modular/buildings/materials_science_and_electrical_engineering_msee.blend` | r05 |
| McCutcheon Hall (400 McCutcheon Dr.) | `mccutcheon_hall.glb` | `cbf60712` | `modular/buildings/mccutcheon_hall.blend` | r02 |
| McDonald's (605 W. Stadium Ave) | `mcdonald_s.glb` | `35e438b2` | `modular/buildings/massing_mcdonald_s_ab77b70.blend` | r02 |
| Morgan J. Burke Boilermaker Aquatic Center (AQUA, 355 N. Martin Jischke Dr.) | `morgan_j_burke_boilermaker_aquatic_center.glb` | `35e438b2` | `modular/buildings/morgan_j_burke_boilermaker_aquatic_center.blend` | r02 |
| National Soil Erosion Research Laboratory (SOIL / NSERL, 275 S. Russell St) | `national_soil_erosion_laboratory.glb` | `cbf60712` | `modular/buildings/national_soil_erosion_laboratory.blend` | r02 |
| Phi Delta Theta (503 Mitch Daniels Blvd) | `phi_delta_theta.glb` | `35e438b2` | `modular/buildings/massing_phi_delta_theta_258cddd.blend` | r02 |
| Phi Gamma Delta (FIJI, 640 N. Russell St.) | `house_301837281.glb` | `35e438b2` | `modular/buildings/massing_house_301837281_58ead22.blend` | r02 |
| Phi Kappa Psi / Indiana Delta (1307 Tower Drive) | `phi_kappa_psi_fid856.glb` | `cbf60712` | `modular/buildings/phi_kappa_psi_fid856.blend` | r02 |
| Phi Kappa Sigma Fraternity — Alpha Xi Chapter (234 Littleton St.) | `phi_kappa_sigma_fid829.glb` | `cbf60712` | `modular/buildings/phi_kappa_sigma_fid829.blend` | r04 |
| Phi Mu Fraternity — Delta Epsilon Chapter (201 Waldron St.) | `house_301836574.glb` | `35e438b2` | `modular/buildings/massing_house_301836574_fff1661.blend` | r03 |
| Philip E. Nelson Hall of Food Science (NLSN) | `philip_e_nelson_hall_of_food_science.glb` | `35e438b2` | `modular/buildings/massing_philip_e_nelson_hall_of_food_science_nlsn_6b2ba6b.blend` | r02 |
| Physics Building (PHYS) | `physics_building.glb` | `35e438b2` | `modular/buildings/physics_building_phys_3bf42f3.blend` | r04 |
| Pi Beta Phi — Indiana Delta Chapter House (1012 W. State St.) | `house_301838781.glb` | `35e438b2` | `modular/buildings/massing_house_301838781_891384f.blend` | r02 |
| Pi Kappa Phi (Omega Chapter, 330 N. Grant St) | `pi_kappa_phi.glb` | `35e438b2` | `modular/buildings/massing_pi_kappa_phi_50e4645.blend` | r03 |
| Purdue Armory | `armory.glb` | `35e438b2` | `modular/buildings/armory.blend` | r06 |
| Purdue Drug Discovery Facility (DRUG, 720 Clinic Dr.) | `purdue_drug_discovery_facility.glb` | `cbf60712` | `modular/buildings/purdue_drug_discovery_facility_fc72a4a.blend` | r02 |
| Purdue Hillel Foundation (SOHIL, 912 W State St) | `hillel.glb` | `35e438b2` | `modular/buildings/massing_hillel_36d2ba1.blend` | r02 |
| Purdue Memorial Union | `purdue_memorial_union.glb` | `35e438b2` | `modular/buildings/purdue_memorial_union.blend` | r04 |
| Purdue University Daniel Turf Center (DANL, 1340 Cherry Lane) | `purdue_university_daniel_turf_center.glb` | `cbf60712` | `modular/buildings/purdue_university_daniel_turf_center_e69b7da.blend` | r02 |
| Purdue University Evans Scholars House (1001 Hilltop Dr.) | `house_301841610.glb` | `cbf60712` | `modular/buildings/house_301841610_b6ad6ed.blend` | r02 |
| Purdue University Student Health Center (PUSH) | `student_health_center.glb` | `35e438b2` | `modular/buildings/massing_student_health_center_push_1200c3b.blend` | r06 |
| R. B. Wetherill Laboratory of Chemistry | `wetherill_laboratory_of_chemistry.glb` | `35e438b2` | `modular/buildings/wetherill_laboratory_of_chemistry.blend` | r04 |
| Ray W. Herrick Laboratories (HLAB, 177 S. Russell St.) | `ray_w_herrick_laboratories.glb` | `cbf60712` | `modular/buildings/ray_w_herrick_laboratories.blend` | r02 |
| Redeemer Lutheran Church (510 E. Lindberg Ave.) | `redeemer_lutheran_church.glb` | `cbf60712` | `modular/buildings/redeemer_lutheran_church_2e5ce2f.blend` | r03 |
| Richard Owen Residence Hall (OWEN, 400 N. Martin Jischke Dr.) | `owen_hall.glb` | `cbf60712` | `modular/buildings/owen_hall.blend` | r03 |
| Robert E. Heine Pharmacy Building (RHPH) | `heine_pharmacy.glb` | `35e438b2` | `modular/buildings/heine_pharmacy.blend` | r05 |
| Ross-Ade Stadium (STDM, 850 Steven C. Beering Dr) | `ross_ade.glb` | `cbf60712` | `modular/buildings/ross_ade.blend` | r03 |
| SAMARA (John and Catherine Christian House, 1301 Woodland Ave.) | `samara.glb` | `cbf60712` | `modular/buildings/samara_f6b8e61.blend` | r02 |
| Seng-Liang Wang Hall (WANG) | `wang_hall.glb` | `35e438b2` | `modular/buildings/massing_wang_hall_wang_0dac5ab.blend` | r02 |
| Shoemaker Cooperative House (SOSH) | `shoemaker_cooperative.glb` | `35e438b2` | `modular/buildings/massing_shoemaker_cooperative_2159ea4.blend` | r02 |
| Sigma Alpha Epsilon Fraternity — Indiana Beta Chapter (406 Littleton St.) | `sigma_alpha_epsilon_fid849.glb` | `cbf60712` | `modular/buildings/sigma_alpha_epsilon_fid849.blend` | r03 |
| Sigma Chi Fraternity (Delta Delta Chapter, 202 Littleton St.) | `sigma_chi_fid828.glb` | `35e438b2` | `modular/buildings/massing_sigma_chi_fid828.blend` | r03 |
| Sigma Kappa Sorority (Phi Chapter, 427 N. Russell St.) | `house_301840869.glb` | `35e438b2` | `modular/buildings/massing_house_301840869_1b80ace.blend` | r03 |
| Slayter Center of Performing Arts (SCPA, 1209 W. Stadium Ave.) | `slayter_center_for_performing_arts.glb` | `cbf60712` | `modular/buildings/slayter_center_for_performing_arts_f45259b.blend` | r03 |
| St. Thomas Aquinas Center | `st_thomas_aquinas.glb` | `35e438b2` | `modular/buildings/massing_st_thomas_aquinas_5535390.blend` | r04 |
| Stanley Coulter Hall | `stanley_coulter_hall.glb` | `35e438b2` | `modular/buildings/stanley_coulter_hall.blend` | r05 |
| Steven C. Beering Hall | `beering_hall.glb` | `35e438b2` | `modular/buildings/beering_hall.blend` | r07 |
| Stewart Cooperative House (SOST, 800 Northwestern Ave.) | `house_1089875810.glb` | `cbf60712` | `modular/buildings/house_1089875810_8c9b95d.blend` | r02 |
| Telecommunications Building (TEL) | `telecommunications_building.glb` | `35e438b2` | `modular/buildings/massing_telecommunications_building_tel_8dfaccf.blend` | r02 |
| The Caretaker's Cottage (1496/1513 N. Salisbury St.) | `the_caretaker_s_cottage.glb` | `cbf60712` | `modular/buildings/the_caretaker_s_cottage_6b24af9.blend` | r02 |
| Thomas S. and Harvey D. Wilmeth Active Learning Center (WALC) | `walc.glb` | `cbf60712` | `modular/buildings/walc.blend` | review_r03 |
| Unitarian Universalist Church of Tippecanoe County (333 Meridian St.) | `unitarian_universalist_church_of_tippecanoe_county.glb` | `35e438b2` | `modular/buildings/massing_unitarian_universalist_church_of_tippecanoe_county_2a6793d.blend` | r03 |
| University Hall | `university_hall.glb` | `35e438b2` | `modular/buildings/university_hall.blend` | r06 |
| University Lutheran Church (ULu) | `university_lutheran_church.glb` | `35e438b2` | `modular/buildings/massing_university_lutheran_church_20903f1.blend` | r04 |
| University Street Parking Garage (PGU, 201 N. University St) | `university_street_parking_garage_pgu.glb` | `35e438b2` | `modular/buildings/massing_university_street_parking_garage_pgu_be81bec.blend` | r02 |
| Utility Plant Office Facility (UPOF, 419 S. Grant St.) | `utility_plant_office_facility.glb` | `cbf60712` | `modular/buildings/utility_plant_office_facility_e219ef5.blend` | r04 |
| Veterinary Medicine Isolation Facility (VMIF, 625 Harrison St.) | `veterinary_medicine_isolation_facility.glb` | `35e438b2` | `modular/buildings/massing_veterinary_medicine_isolation_facility_66d1305.blend` | r03 |
| Veterinary Pathology Building (VPTH, 725 Harrison St) | `veterinary_pathology_building.glb` | `cbf60712` | `modular/buildings/veterinary_pathology_building_48b5a5b.blend` | r02 |
| Virginia C. Meredith Residence Hall (MRDH, 201 N. Russell St.) | `meredith_hall.glb` | `35e438b2` | `modular/buildings/massing_meredith_hall_4bb4188.blend` | r02 |
| Ward L. Lambert Fieldhouse and Gymnasium (LAMB, 800 W. Stadium Ave) | `lambert_fieldhouse.glb` | `35e438b2` | `modular/buildings/lambert_fieldhouse.blend` | r02 |
| Wayne T. and Mary T. Hockmeyer Hall of Structural Biology (HOCK) | `hockmeyer_hall_of_structural_biology.glb` | `cbf60712` | `modular/buildings/hockmeyer_hall_of_structural_biology_hock_4d524ab.blend` | r02 |
| Wiley Dining Court (WDCT) | `wiley_dining_court.glb` | `35e438b2` | `modular/buildings/massing_wiley_dining_court_wdct_8a6c669.blend` | r02 |
| Willie M. Reed Animal Disease Diagnostic Laboratory (ADDL, 406 S. University St.) | `animal_disease_diagnostic_laboratory.glb` | `35e438b2` | `modular/buildings/animal_disease_diagnostic_laboratory.blend` | r02 |
| Winthrop E. Stone Hall (STON) | `stone_hall.glb` | `35e438b2` | `modular/buildings/massing_stone_hall_ston_d3f479a.blend` | r06 |
| Wood Street Parking Garage (PGW, 120 S. Grant St.) | `wood_street_garage_pgw.glb` | `cbf60712` | `modular/buildings/wood_street_garage_pgw_2fa056e.blend` | r02 |
| Zundo Family Dentistry (1827 Northwestern Ave) | `zundo_family_dentistry.glb` | `cbf60712` | `modular/buildings/zundo_family_dentistry.blend` | r02 |

The game loads the buildings near each lap and replaces duplicate landmarks and procedural façades. The active race determines which shell is visible.

- Bell Tower Circuit and Atrium Dash keep the original WALC atrium and omit Brown Laboratory. Bell Tower Circuit retains its race-aligned MSEE façade.
- Union Run omits St. Thomas Aquinas. Union Run and Union After Hours keep the original Union arcade.
- Mackey Fast Break and Aquatic Rush omit the overlapping Brees Center and CoRec exteriors respectively.
- The Physics Building's skybridge is left out, so the procedural Physics Skywalk still spans Bell Tower Circuit.
- The exporter removes entrance landings, terraces and low steps that stand clear of the walls within 3 units of a course road.
