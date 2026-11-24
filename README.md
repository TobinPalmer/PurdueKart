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

## Controls

| Action | Player 1 | Player 2 | Controller |
| --- | --- | --- | --- |
| Accelerate / brake or reverse | W / S | Up / Down | RT / LT |
| Steer | A / D | Left / Right | Left stick |
| Drift | Space | Shift | A |
| Use item | E | Enter | X |
| Recover to track | R | Backspace | Y |
| Pause | Escape | Escape | Start |

Hold drift through a turn until **Boost Ready** appears, then release for a boost. Release at **Full Charge** for a longer boost. Collect track pickups to hold up to two items. Use Item spends one charge from the active slot. When its charges run out, the **Next** item moves into its place. The pickup pool changes with race position. Use Safety Flag to block hits or Bell Burst to clear nearby hazards. Press **M** to toggle the soundtrack. Each course saves its best race time locally.

## Time Trial

Choose **Solo**, select a course, then choose **Time Trial**. Complete three laps with two starting boosts and no rivals or item pickups. The results show each lap time and save a separate course best.

## Grand Prix

Choose **Grand Prix** in Solo or Split Screen, or **Host Grand Prix** in LAN. The series starts on the selected course and runs three laps on each course. First place earns six points and sixth place earns one. Ties go to the driver with more wins, then more second places and so on. If those counts match, the latest result decides.

Round results show race times, points earned, and cumulative standings. Drivers still on course when time expires are placed by distance traveled. **Next Race** carries the standings forward and sets the grid by the previous finish order. **Replay Round** rolls back that round’s points and keeps the original item deck. **New Grand Prix** starts the series over. In LAN, the host controls advancement and replay. A disconnect ends the current series, and the host starts a fresh series when a driver joins again.

## Local multiplayer

### Battles

Choose **Battle Modes** in Solo or Split Screen to play a 75-second match at Foundry Proving Loop. In **Pennant Survival**, score hits and protect your three shields. In **Checkpoint Sprint**, score by crossing the colored gates in order. In **Token Rally**, gather gold tokens as they respawn. Cyan equipment stations supply battle items.

For split-screen play, choose two players. Both players can use the keyboard, or use separate controllers; a single connected controller drives Player 2.
If Player 2 is already driving with one controller, connecting a second controller gives it to Player 1.
Local split-screen runs at up to 60 FPS to reduce GPU load during longer sessions.

For a LAN race, run the same game version on both computers. Choose **Host** on one computer and **Join** on the other, then enter the host computer's local IP address. Both computers must be on the same network. The game uses UDP port **24680**. The host selects the course and simulates the race.

Press **Escape** to leave the address dialog or cancel a pending connection.

## Windows build

A packaged build can be launched by running `Campus Circuit.exe` with `Campus Circuit.pck` beside it. To export from source, open the project in Godot 4.7.2, install the matching Windows export template, and export the Windows Desktop preset.
