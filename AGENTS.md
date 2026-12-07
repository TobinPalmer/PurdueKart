# Contributing to Campus Circuit

Campus Circuit is an original arcade kart racer set around Purdue landmarks. It runs in Godot 4.7.2 and supports solo play, two-player local split-screen, and two-computer LAN play. The project entry point is `main.tscn`. See the [player README](README.md) for controls and launch instructions.

## Where to contribute

When choosing unassigned work, look for reproducible problems or missing coverage in these areas. These are starting points for investigation.

- **Race flow and controls.** Exercise course selection, countdown, pause and resume, recovery, results, replay, and course records. Check keyboard and controller behavior in solo and split-screen, including the single-controller assignment to Player 2 in split-screen.
- **Course and kart behavior.** Play Bell Tower Circuit and Union Run after route or handling changes. Check that AI can finish, laps register, recovery returns karts to the route, and pickups and drifts work where expected.
- **LAN reliability.** Exercise joining, racing, replay, returning to the lobby, and disconnect cleanup from both peers. Local loopback tests cover the session and game, while testing on two computers can reveal issues with joining over an actual LAN.
- **Presentation and packaging.** Check HUD legibility, camera framing, effects, and audio in solo and split-screen. Verify the Windows export can find course data and launch with its companion PCK when changing resources or export settings.

## Code map

| Area | Entry points |
| --- | --- |
| Race lifecycle, input, views, and records | `main.tscn`, `main.gd` |
| Driving, AI, items, and skid effects | `racing/` |
| Campus routes, landmarks, scenery, and course events | `map/campus.gd`, `map/campus_layout.json`, `map/campus_event.gd` |
| Menus, HUD, and results | `ui/interface.gd` |
| LAN session, RPCs, and snapshots | `net/session.gd`, with race integration in `main.gd` |
| Lighting, cameras, crowds, and sound | `presentation.gd`, `race_day/`, `audio.gd`, `sound/` |

## Agent orchestration

Use Astra as the lead orchestrator when available. Astra owns the plan, decisions that affect multiple systems, integration, and final verification. For focused changes, Astra can work directly. Delegate when a task has a clear scope and independent work can proceed usefully in parallel.

- **Gemini agents** handle substantial implementation, debugging, and testing. Spawn them through the Gemini-hosted harness on the same model and effort as the current orchestrator. If that model is unknown or unavailable, use Claude Opus 5.5 at max effort hosted on Gemini. For example, assign a Gemini agent a kart handling fix with its regression check or a LAN state change across `net/session.gd` and `main.gd`.
- **Luna** handles bounded investigation and mechanical work. For example, ask Luna to trace how a route is loaded, locate relevant smoke tests, or summarize a failing test log with file references.
- **Astra** gives each delegate an expected result, context, and verification criteria. Assign distinct file ownership for edits in a shared checkout. Astra reviews the findings and diffs, resolves dependencies, runs the relevant integration checks, and commits and pushes each completed change.

## Make a change

- At the start of each task, check `git status --short --branch` and run `git pull --ff-only` before editing. If the pull cannot fast-forward, resolve the branch state while preserving existing work before making changes.
- Keep the diff focused, follow nearby GDScript patterns, and use the existing scene, UI signals, and race lifecycle for gameplay changes.
- Preserve LAN host authority. The client sends driver inputs and applies host snapshots. Update the sender, receiver, and game integration together when changing their shared data. The default LAN port is UDP 24680.
- Keep the closed route, visible road, kart boundaries, and recoverable positions aligned when editing a course. Preserve the map attribution in [map/README.md](map/README.md) and document the source and license of any new third-party assets.
- Keep track of new or changed Godot `.uid` and `.import` sidecars alongside the resources they describe. Generated `.godot/` and `build/` output stays local. Keep the project runnable with the Godot version in the README unless the task includes a version upgrade.
- Update [README.md](README.md) when controls, launch steps, LAN setup, or packaging instructions change.
- After every completed change, run the relevant checks, commit it with a focused message, and push to the branch's upstream before starting the next change or handing off. Report the checks you ran and any gaps.

## Verify before handoff

From the project root, import assets on a fresh checkout, then run the checks relevant to your change. If your executable is called `godot4`, substitute it for `godot` and set `GODOT=godot4` when invoking the LAN scripts.

```sh
godot --headless --path . --editor --import --quit
godot --headless --path . --script racing/test_kart.gd
godot --headless --path . --script tests/race_flow.gd
./tests/lan_loopback.sh
./tests/lan_game.sh
git diff --check
```

- Run the kart check for handling or route changes. Run the race-flow check for changes to the main scene, UI, race state, or courses. Run both LAN checks for session changes or shared race logic. The full-game LAN check uses UDP 24680, so stop any local host using that port before running it.
- Launch `godot --path .` for changes that need a visual, audio, or input check. Use the affected play modes and courses.
- For packaging changes, install the matching Windows export template and use the `Windows Desktop` preset in `export_presets.cfg`. The exported executable and PCK belong together.
