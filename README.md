# Campus Circuit

Campus Circuit is an arcade kart racer set around Purdue landmarks. Race three laps alone or with a second local player. LAN multiplayer lets two computers race together.

## Requirements

- [Godot 4.7.2](https://godotengine.org/download/)

## Run the game

1. Clone this repository.
2. Open `project.godot` in Godot 4.7.2.
3. Press **F6** to run the current `main.tscn` scene, or press **F5** to run the project.

You can also launch it from a terminal in the project directory:

```sh
godot --path .
```

On some systems the executable is named `godot4` instead:

```sh
godot4 --path .
```

## Automated track audit

Run `./tests/track_audit.sh` from the repository root. If needed, point `GODOT` at your Godot 4.7.2 executable. The audit runs headless, takes a few minutes, and leaves your settings and records untouched.

It uses keyboard events to measure acceleration, steering response and return to neutral, and the travel angle under full drift countersteer. Then twelve automated racers run every course through the real race loop. The report flags stalls, missing laps, missed gliders, repeated hard rail hits, absent pickups, and pace outside the expected range. A corner check enters each detected bend at normal top speed and looks for a clean, full-throttle drift line. Focused checks also cover boost lanes, takeoff and landing, hazards, coins, launch timing, and all three battle modes.

Results go to `build/qa/track-audit/report.json` with a log for each check. The command returns a nonzero status if a check fails. Set `TRACK_SEED` to try a different race seed, `TRACK_CC` to audit another engine class, or `TRACK_REPORT_DIR` to keep reports from separate runs. Each check stops after `TRACK_TIMEOUT` (default `60m`, any `timeout` duration), and `TRACK_SKIP_IMPORT=1` skips the asset import when it has already run. The timing ranges catch handling regressions. Controller feel and visual quality still need playtesting.

## Controls

| Action | Player 1 | Player 2 | Controller | Touch / Tilt |
| --- | --- | --- | --- | --- |
| Accelerate / brake or reverse | W / S | Up / Down | RT / LT | GAS / BRAKE |
| Steer | A / D | Left / Right | Left stick | Tilt the phone, or drag left and right on the left side |
| Drift | Space | Shift | A | DRIFT |
| Look behind (hold) | C | / | LB / L1 | BACK VIEW |
| Use item | U | Enter | X | ITEM |
| Air trick | Space (or Q) | Shift (or Ctrl) | RB / R1 | TRICK |
| Pause | Escape | Escape | Start | II button or the Android back gesture |

On a phone or other touchscreen, Solo races show on-screen buttons for Player 1. You can hold accelerate, drift, and steer at the same time. Holding and releasing **ITEM** and holding **BACK VIEW** work like the controller buttons. The overlay hides when you use a keyboard or controller and returns on the next touch. Split-screen and LAN races keep their keyboard and controller controls. Menus work by tapping.

Open **Options > Controls** from the main menu, or **Controls** on the pause screen, to choose **Tilt** or **Touch stick** steering. Tilt is the default on phones that report an accelerometer. Adjust **Tilt sensitivity** to change how far you tilt for full lock, and **Tilt dead zone** to keep small movements driving straight. Hold the phone at your preferred straight-ahead angle and press **Center tilt**. Settings save on the device. Tilt steering works in either landscape orientation. On devices without an accelerometer, and in the Web build, steering uses the touch stick.

In the menus, move with the arrow keys or the D-pad, confirm with **Enter** or **A**, and go back a page with **Escape** or **B**. Pick **Solo**, **Split Screen**, **4 Players**, or **LAN** on the title screen, then a race mode, an engine class, your racer, and a course. **Options** on the title screen holds Handling, Graphics, and a Controls reference.

For the strongest launch boost, press and hold accelerate just after **2** appears, when the second red light comes on above the starting line. The engine revs and the kart rocks slightly when the press is timed correctly. Keep holding through **GO**. Holding from **3** makes the kart bog down briefly off the line.

Solo and split-screen races pause when the game window loses focus. The countdown resumes when you return to the window. During the race, resume from the pause menu.

The race HUD stays in the corners of each view. Your item slot is at the top left. When you collect an item box its roulette spins, and you can't use the item until it stops. If you're still holding **Use Item** then, an item that can trail starts trailing, and you use it when you let go. Other items need a fresh press. Coins and the lap count are at the bottom left, your place is at the bottom right, and the course map is on the right. A clock appears in Time Trial and Battle, and in a LAN Grand Prix for the last 10 seconds before the round closes.

Racer setup opens after you pick an engine class, or a mode in Battle. It has columns of drivers, karts, and paints. Moving onto a choice equips it; move left or right to change column. The preview shows the equipped combination, and you can drag it to turn the kart. The bars show its speed, acceleration, weight, steering, and drift. Confirm with **OK** (**Enter** or **A**), or go back with **Escape** or **B**. In split screen, Player 1 confirms first and setup passes to Player 2. With four players it passes on through all four. The player tabs switch between the setups. In LAN play each computer chooses its own racer.

Lightweight drivers accelerate and turn more readily in a tuned chassis. Heavyweight drivers favor top speed and move less when karts bump. **Team Kart** uses stock driving stats. Purdue Pete is a middleweight driver, and the **Boilermaker Xtra Special** favors a steady drift and slightly higher top speed. CPU drivers use the same garage stats for their own loadouts. In races, a trailing CPU can accelerate a little harder and use more of its available speed on open sections. The assist fades as the gap closes.

The arrow keys also drive in Solo and LAN. To slide, turn while holding the drift button or while pressing accelerate and brake together. Steer into the drift to tighten the arc or countersteer to widen it. Holding a drift always curves your travel in the chosen direction, even under full countersteer; release it to drive straight. Release the drift before starting one in the opposite direction. Only clean cornering builds charge. Release the drift once the sparks at your rear wheels turn blue for a mini-turbo, hold until they turn orange for a longer boost, or keep a long, clean slide going until they turn pink for the longest boost. Rail hits and spinouts can wipe the charge. Ordinary kart bumps let you keep steering and hold your drift.

Drive over track pads to boost, bounce, or deploy your glider. Tap Space (Shift for Player 2, RB / R1 on controller) as you take off or while airborne for a boost on a clean landing. On a glider ramp, a tap just before takeoff starts the trick animation and gives a speed burst as the glider opens. Shell-style projectiles and dropped markers send your kart into a spin while it coasts in its direction of travel. Steering and acceleration return as the kart settles. Other item hits slow you down. A utility shuttle works back and forth along the left lane of Union Run’s arcade, so keep right after its warning sign. Service-vehicle collisions and hard head-on wall impacts can bring you to a stop. Follow another kart’s wake to charge a slipstream and earn a passing boost. The wake is wider farther back, where it charges more slowly. Briefly weaving out of the wake drains the charge gradually.

Collect item boxes to hold up to two items. Tap **Use Item** to spend a charge. Hold it to trail a Banana, Green Shell, Red Shell, Bob-omb, or every charge in a matching triple behind your kart. This also works when the next Crazy Eight charge is one of those items. A trailing Banana that touches a rival is spent and causes the same short, gradual spinout as a dropped Banana. Hold Triple Mushrooms to trail them too. A rival who touches one spends that charge and gets a Mushroom boost. Each defensive charge can intercept one incoming shot that reaches it. Blue Shells and blast waves bypass trailing items. Release **Use Item** to use one remaining charge. Bananas lob forward on release. Hold **Look Behind** to drop one behind you or to aim a Green Shell, Red Shell, Fire Flower, or Boomerang Flower rearward.

The first-place item pool favors Coins, Bananas, and Green Shells, with a rarer Super Horn. Midfield drivers get more attacking items and boosts. Drivers at the back have the best odds for Bullet Bill, Golden Mushroom, and other catch-up items.

**Bullet Bill** swaps the kart and driver for a rocket that follows the course and shoves rivals aside. It normally lasts eight seconds and can carry you through a bend or glider section for up to twelve seconds. It slows toward your kart's normal top speed as it hands control back.

Golden Mushroom starts a seven-second window on first use. Press Use Item again for more boosts before it expires. Fire Flower and Boomerang Flower expire when their timer runs out or you spend the last charge. Super Star boosts and protects you while your kart cycles through rainbow colors.

An incoming shell shows an item badge beside your item slot and a red ring around your minimap marker. Green and Red Shell alerts depend on distance and closing speed. A **Blue Shell** warns its target from lock-on through descent. The minimap shows active shells, Bananas, Bob-ombs, fireballs, boomerangs, Super Horn waves, and racers using Bullet Bill, Super Star, or Piranha Plant. Blue Shell and Bob-omb blasts appear at their impact positions. Use a **Super Horn** during the descent, or trigger a **Mushroom** just before impact. Active invincibility also protects you. **Blooper** obscures rivals ahead for up to five seconds. A boost or successful trick clears it early. **Feather** is exclusive to Battle.

The mix gives each chassis its own engine tone and places nearby karts and impacts in stereo. Listen for drift charge, boost strips, glider deployment, wrong-way alerts, and the item roulette. Fanfares and warnings briefly lower the music. The new effects are synthesized from original designs using the render scripts in `sound/`.

Press **M** to toggle the soundtrack. Press **F3** to toggle the frame-rate counter. Each course saves its best race time locally.

Open **Handling** from **Options** or the pause screen to adjust steering speed, drift turn speed, and how much speed you retain in a slide. Each setting runs from 60% to 140% and saves on your device. Steering at the new 100% feels like the former 80%. In LAN play, the host applies each driver’s settings to their own kart.

Racer setup lists the 19-racer roster. Split screen saves a separate choice for each player. A LAN guest chooses their driver after selecting **Join**, before entering the host's address.

## Courses and coins

All courses run three laps. The courses and battle arena use a more compact scale, and the karts are smaller relative to the surrounding buildings. Bell Tower Circuit and Union Run make up the Campus Cup. Atrium Dash, Stewart Switchback, and Union After Hours make up the Indoor Cup. The Varsity Cup visits Mackey, Lambert and Burke. The Discovery Cup runs through Birck, Wiley and Lilly.

| Course | Approx. lap | Highlights |
| --- | ---: | --- |
| Bell Tower Circuit | 1,023 m | WALC atrium, boiler loading yard, steam tunnel |
| Union Run | 951 m | Stewart Center foyer, Purdue Memorial Union arcade, lantern garden |
| Atrium Dash | 460 m | WALC reading atrium, rising east sweep, Bell Tower return |
| Stewart Switchback | 357 m | Stewart Center gallery hairpin, Memorial Mall S-bends |
| Union After Hours | 499 m | PMU’s stained-glass arcade at dusk, banked bend, Grant Street trick crest |
| Mackey Fast Break | 436 m | Arena concourse, hardwood switchbacks, Lambert return |
| Lambert Relay | 413 m | Hurdle lanes, fieldhouse hairpin, banked arena sweep |
| Aquatic Rush | 361 m | Diagonal pool crossing, starting blocks, Smalley sprint |
| Birck Afterglow | 514 m | Clean room slalom, Bindley pass, outdoor bounce |
| Wiley Weave | 454 m | Residence halls, dining court, courtyard switchback |
| Lilly Lab Loop | 303 m | Plant cabinets, tight indoor S-bend, second lab pass |

Cyan edge strips mark magnetic banks. A kart-to-kart bump on the bank gives both drivers a short boost. Narrow speed strips reward lining up on the correct side of the track. Watch for marked service crossings where vehicles move across the driving line. In the Indoor, Varsity and Discovery Cups, the green boost lane swaps sides every 3.5 race seconds. The HUD arrow predicts which side will be active when you reach the pad at your current speed. Drive over the lit chevrons to earn one boost per lap.

Track coins give a small speed kick and raise normal top speed by 0.12 m/s each, up to 5% with ten. The HUD shows your count. Hard hits and recovery cost up to three coins, while track pickups respawn after 24 seconds. Ground coins appear in pairs along alternating sides of the road. A Coin from an item box adds one coin. Time Trial also uses track coins. Battle keeps its own scoring. Times and ghosts from retired courses stay in the save file.

### Campus interior projects

The Varsity and Discovery Cups use themed race halls inside ten buildings. The earlier Campus and Indoor Cups share three detailed public interiors. The first playable pass covers the public spaces seen from the race line. Doorways, clearances, and some room connections are widened or rearranged for racing. Further rooms and floors will follow the available plans and photos.

| Building | Race section | Material direction |
| --- | --- | --- |
| Wilmeth Active Learning Center (WALC) | Bell Tower Circuit enters from the west plaza, crosses the reading atrium, and turns out toward the glider approach. Atrium Dash makes the same reading atrium the centerpiece of its own loop. The PurdueMap model provides the surrounding shell. | Pale stone, cast concrete, glass, dark metal mullions, tile, and warm wood. |
| Stewart Center | Union Run loops through the public foyer and past a library and gallery before returning to the south plaza. Stewart Switchback gives that foyer its own race. | Indiana limestone, terrazzo, oak, acoustic finishes, and bronze. |
| Purdue Memorial Union | Union Run enters the south portal, travels the east-wing arcade past lit lounges, and exits at the north portal. Union After Hours races through the arcade at dusk. | Limestone, terrazzo, quartersawn oak, brass, and leaded glass. |

## Graphics

Open **Graphics** from **Options** or the pause screen. **Kyle's Computer Mode** is the default on a fresh install on every platform. Choose **Ultra** to enable the supported lighting and image-quality options. **Performance** lowers 3D resolution and shadow quality. The panel has individual switches for lighting, atmospheric effects, photographic materials and sky, antialiasing, texture filtering, resolution, and geometry detail. Browsers and phones draw the 3D view of the other presets at a lower resolution than the HUD. Changes apply live and are saved on this device. Select a preset to restore its defaults.

Scenery loads along the selected course. The default viewing distances for campus buildings and trees are 75 m in Kyle’s Computer Mode, 115 m in Performance, 175 m in Retro Arcade, 190 m in Balanced, 260 m in High and 340 m in Ultra. The two lightest presets also simplify tree crowns. The road, item locations and active interiors stay the same across presets.

**Kyle's Computer Mode** is the lightest preset. It renders the race at up to 640 × 360 total across all views, then enlarges the pixels with nearest-neighbor sampling. The HUD and menus stay sharp. The preset uses simpler skies and materials and disables dynamic shadows, antialiasing, and expensive lighting effects.

**Retro Arcade** combines a nearest-neighbor pixel grid and dithered color grading with Forward+ ray-marched bounce lighting, screen-space reflections, soft shadows, and glow. The mode also applies pixel-textured item enamel, an arcade skin for the menus and HUD, and an original chiptune soundtrack with reactive race and final-lap layers. On renderers without Forward+, the pixel graphics, arcade UI, and soundtrack remain available.

On Vulkan devices that support a ray tracing pipeline, Retro Arcade also traces short rays against the karts to shade the road and nearby surfaces under them. Windows selects Vulkan by default and can fall back to Direct3D 12. Forward+ lighting still runs on that fallback, and the graphics panel marks unavailable features on other renderers.

## Engine classes

Choose the engine class after picking a race mode. 50cc runs at 70% speed, 100cc at 85%, 150cc at the original pace, 200cc at 115%, and 250cc at 130%. The choice applies to every kart, moving items, track hazards, and in-race effect timers. Race results use real elapsed time and each class keeps separate records. In LAN play, the host sets the class for both players.

## AI opponents

Each race starts 12 racers in two diagonal rows of six. Human drivers take the front spots on a fresh grid. CPUs look for an open line around slower starters before settling into their race lines. The field has a mix of Rookie, Standard, and Expert CPUs. Expert CPUs earn a modest boost at GO, the same boost players can earn with launch timing. Rookies take less precise lines, enter drifts less often, and skip most trick opportunities. Experts drive cleaner lines and attempt tricks on more ramps. Standard drivers fall between them. Standard and Expert CPUs look for a clear passing line when a slipstream boost is nearly ready. The mix applies to Solo, split screen, and LAN races, including Grand Prix.

## Time Trial

Choose **Solo**, then **Time Trial**, an engine class, your racer, and a course. Complete three laps with two starting boosts and no rivals or item pickups. The results show each lap time and save a separate course best. A translucent ghost replays the fastest recorded run on the same course and engine class. Existing best times gain a ghost when beaten. When the best run has saved splits, the clock shows your cumulative gap after each lap and the results list those same gaps.

## Grand Prix

Choose **Grand Prix** in Solo or Split Screen, or **Host Grand Prix** in LAN, then pick a cup. The series runs three laps on each course in the cup, in the order shown. First place earns 12 points and last place earns one. Ties go to the driver with more wins, then more second places and so on. If those counts match, the latest result decides.

In Solo and Split Screen, the round ends a few seconds after every player has finished, and CPU drivers still racing are placed by race progress. In Split Screen, a player who finishes first keeps their own kart in view until the other player finishes.

In LAN, after finishing you can follow the other player while they race, or a CPU kart. Use the on-screen arrows, **A/D** or the arrow keys, or the controller D-pad to switch drivers. The host selects **Next Race** whenever they’re ready, or **Results** in the last round, and can also use the item button for that action. The host controls advancement and replay, and the guest can choose whom to watch.

Standings appear automatically when the round ends. A round also ends when the race time limit expires, which in LAN comes soon after the first player finishes. Drivers still racing then, or when the host advances early, are placed by race progress. The next grid follows the previous round’s order. **Replay Round** rolls back that round’s points and keeps the original item deck. **New Grand Prix** starts the series over. A LAN disconnect ends the current series.

## Local multiplayer

### Battles

Choose **Battle** in Solo or Split Screen, then a mode, to play a 75-second match at Engineering Mall Showdown. In **Pennant Survival**, score hits and protect your three shields. In **Checkpoint Sprint**, score by crossing the colored gates in order. In **Token Rally**, gather gold tokens as they respawn. Cyan equipment stations supply battle items around the Engineering Fountain.

For two-player split-screen, choose **Split Screen**. Both players can use the keyboard, or use separate controllers; a single connected controller drives Player 2.
If Player 2 is already driving with one controller, connecting a second controller gives it to Player 1.
**4 Players** gives each player a quarter of the screen in races, Grand Prix and battles. Players 1 and 2 can use the keyboard, and Players 3 and 4 need a controller each, so it opens once two are connected. Further controllers go to Player 1, then Player 2. Portrait screens do not offer it.
Local split-screen runs at up to 60 FPS to reduce GPU load during longer sessions.

For a LAN race, run the same game version on both computers. Choose **LAN**, then **Host Race** or **Host Grand Prix** on one computer and **Join** on the other. The guest picks a racer. The Join screen searches the network and fills in the host's address when it finds the race. If it doesn't, type the local IP address shown on the host's screen. Both computers must be on the same network. The game uses UDP port **24680** for the race and UDP port **24681** for finding the host. Allow both through the firewall. The guest's kart answers its own controls immediately, and the host corrects its position, items, and laps. The host selects the course and simulates the race. The countdown begins once the guest has loaded the starting grid.

Press **Escape** or **B** to leave the address dialog or cancel a pending connection.

## Automated builds and releases

Every push runs **Build and publish game** on GitHub Actions. Download the Windows x86-64, universal macOS, and Web ZIPs and the Android APK (`Campus-Circuit-android.apk`) from the **Campus-Circuit-packages** artifact. Artifacts are kept for 14 days. A new push cancels any older export in progress on the same branch. You can also run the workflow manually.

Successful builds on the default branch update the [latest development release](https://github.com/TobinPalmer/PurdueKart/releases/tag/desktop-latest) with all three ZIPs and the Android APK, then deploy that build's Web ZIP to Vercel. The release notes identify the commit and link to the hosted game.

Deployment uses the `VERCEL_TOKEN` Actions secret and the `VERCEL_ORG_ID` and `VERCEL_PROJECT_ID` Actions variables.

## Web build

[Play Campus Circuit in your browser](https://campus-circuit-two.vercel.app). The LAN menu is available for testing, and LAN races currently require the desktop build.

To redeploy manually, install the Godot 4.7.2 Web export templates, export into an empty directory, and deploy only those files with the Vercel CLI.

```sh
mkdir -p build/web
godot --headless --path . --editor --import --quit
godot --headless --path . --export-release Web build/web/index.html
cp web/vercel.json build/web/
npx vercel link --cwd build/web --project campus-circuit --yes
npx vercel deploy --cwd build/web --prod --yes
```

The Vercel configuration sets the cross-origin isolation headers required by the threaded Web export.

## Windows build

A packaged build can be launched by running `Campus Circuit.exe` with `Campus Circuit.pck` beside it. To export from source, open the project in Godot 4.7.2, install the matching Windows export template, and export the Windows Desktop preset.

## Android build

On an Android phone, open the [latest development release](https://github.com/TobinPalmer/PurdueKart/releases/tag/desktop-latest) and download `Campus-Circuit-android.apk`. Open the file and allow your browser or file manager to install unknown apps when Android asks. The APK targets 64-bit ARM (arm64-v8a) phones. It runs in landscape and full screen, uses the Compatibility renderer, and starts new players on the **Performance** graphics preset.

The APK is a debug build signed with a debug key. CI caches its debug key so new builds install over old ones. If that cache expires or you switch between CI and local builds, uninstall the old copy first.

To export from source, install the Godot 4.7.2 Android export templates, JDK 17 or newer, and the Android SDK build tools. In Godot's **Editor Settings**, set **Export > Android > Java SDK Path** and **Android SDK Path**. Godot signs debug exports with the debug keystore from **Editor Settings**. You can also set the `GODOT_ANDROID_KEYSTORE_DEBUG_PATH`, `GODOT_ANDROID_KEYSTORE_DEBUG_USER`, and `GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD` environment variables. Do not commit keystores. Export the **Android** preset:

```sh
mkdir -p build/android
godot --headless --path . --editor --import --quit
godot --headless --path . --export-debug Android build/android/Campus-Circuit-android.apk
adb install -r build/android/Campus-Circuit-android.apk
adb shell monkey -p edu.purdue.campuscircuit -c android.intent.category.LAUNCHER 1
```

LAN races on Android use the same UDP port **24680**. They need a keyboard or controller because the touch overlay covers Solo races only.

## macOS build

Extract the ZIP and open `Campus Circuit.app` on an Apple silicon or Intel Mac. To export from source, install the matching Godot 4.7.2 export templates and select the macOS Universal preset. Builds use an ad-hoc signature.
