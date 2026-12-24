# AI Empire

First-person garage sim (Godot 4.8, GL Compatibility / WebGL 2). Build a rig from parts,
power it, train small real AI models on it, pass their exams, earn money and upgrade.

## Loop

1. Take parts from the shelf and install them on the test bench.
2. Plug the rig into the wall and press the power button.
3. At the computer: create your own AI, write the sentences it learns from, train it and talk to it.
4. Publish it. Users pay by the minute and drift away, so improve it or make a new one.
5. Buy parts in the shop. Watch the room temperature and the circuit breaker.

The text AI is a real word predictor: it looks at the previous two words. Its score is how well its
data predicts sentences left out of the count, scaled by how much it has learned; only three
sentences of one pattern count (`sim/ai/rating.gd`). Data can be typed, bought in packs
(`data/packs.json`; the cheap ones carry junk) or written by the users of a published AI.

| Hardware | Limits |
| --- | --- |
| RAM | 4 GB: 30 sentences, 120 words · 8 GB: 60, 200 · 16 GB: 100, 300 · 24 GB: 150, 400 |
| Compute (TF) | Training speed |
| SSD | 250 GB: 3 AIs · 1 TB: 8 · 2 TB: 12 |

The vision and maze models (`sim/ai/`) are not in the game yet: they come in later stages
(see `DISENO_FASE1.md`).

Controls: WASD, Shift, mouse, wheel to zoom, left click to use, right click to put a part back, Esc.

## Branches

| Branch | What it is |
| --- | --- |
| `main` | The downloadable game: every part, shop, heat, breaker and the server rack. Export preset "Windows". |
| `demo` | The short browser demo. Export preset "Web Demo". |

## Sound

The game's sounds are the recordings in `assets/audio/`. `game/sfx.gd` says which one each event plays.
Their source and licence are not recorded here yet; confirm them before publishing a build.

## Roadmap

- [x] Garage: build, power, train, exam, shop, thermals, breaker, save
- [ ] Audio and feedback polish
- [x] Parts modelled at real size, seated in real sockets, with cables between their connectors
- [x] Server rack: servers on rails, accelerators, switch and patch cables
- [x] Browser demo (branch `demo`)
- [ ] Network and multi-cable routing
- [ ] Undo/redo, key rebinding

The previous implementation is in the history, at commit `c509e2f`.
