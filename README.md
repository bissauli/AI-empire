# AI Empire

First-person garage sim (Godot 4.8, GL Compatibility / WebGL 2). Build a rig from parts,
power it, train small real AI models on it, pass their exams, earn money and upgrade.

## Loop

1. Take parts from the shelf and install them on the test bench.
2. Plug the rig into the wall and press the power button.
3. At the computer: train a model, take its exam. A better grade pays more per minute.
4. Buy parts in the shop. Watch the room temperature and the circuit breaker.

| Model | Learns | Needs | Pays at grade S |
| --- | --- | --- | --- |
| Gen 1 Autocomplete | next word (softmax, SGD) | 4 GB, 0.5 TF | $120/min |
| Gen 2 Pattern Vision | 5x5 shapes (MLP, backprop) | 8 GB, 2 TF | $480/min |
| Gen 3 Maze Agent | pathfinding (Q-learning) | 16 GB, 6 TF | $1800/min |

Controls: WASD, Shift, mouse, wheel to zoom, left click to use, right click to put a part back, Esc.

## Editions

| Export preset | What it is |
| --- | --- |
| Web Demo | Build one computer at the bench, train one AI, take its exam. `build/web/index.html` |
| Windows | The whole game: every part, shop, heat, breaker and the server rack. `build/windows/ai-empire.exe` |

Both come from the same project. To try the demo from the editor binary, add `-- --demo`.

## Sound

The game's sounds are the recordings in `assets/audio/`. `game/sfx.gd` says which one each event plays.
Their source and licence are not recorded here yet; confirm them before publishing a build.

## Roadmap

- [x] Garage: build, power, train, exam, shop, thermals, breaker, save
- [ ] Audio and feedback polish
- [x] Parts modelled at real size, seated in real sockets, with cables between their connectors
- [x] Server rack: servers on rails, accelerators, switch and patch cables
- [x] Browser demo edition
- [ ] Network and multi-cable routing
- [ ] Undo/redo, key rebinding

The previous implementation is in the history, at commit `c509e2f`.
