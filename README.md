# AI Empire

First-person garage sim (Godot 4.8, GL Compatibility / WebGL 2). Build a rig from parts,
power it, train small real AI models on it, pass their exams, earn money and upgrade.

## Loop

1. Take parts from the shelf and install them on the test bench.
2. Plug the rig into the wall and press the power button.
3. At the computer: create your own AI, write the sentences it learns from, train it and talk to it.
4. Publish it. Users pay by the minute and drift away, so improve it or make a new one.
5. Buy parts in the shop, or a case. Watch the heat, the breaker, the power bill, the dust and the wear.
6. Choose how to train: Eco, Normal or Turbo; Careful, Normal or Bold; or rent the PC out instead.
7. Hire help, or keep doing it all by hand.

## Who lives in the garage

**Blubi** is a tiny whale girl who says what to do next. She learns from your best AI: she starts as a beginner who drops socks
and presses buttons (score 0), then an apprentice (3), a helper (8) and a genius (13) who fixes things by herself.
Her advice comes from the state of the game, and nothing she does loses progress.

Press E, or click her, to ask for advice or give her a job. Busy, she plays no pranks:

- **Come with me**: she follows you, gives advice and, from helper on, lends a hand.
- **Work on the tablet**: she sits in her bed and earns $2 to $8 a minute, as long as there is internet.
- **Clean the garage**: she dusts and picks up what is on the floor.
- **Watch the internet and the power** (from apprentice on): she restarts the router and resets the breaker.
- **Go to sleep** (also key B): she stops until you call her.

| Role | Takes care of | Effect | Without her |
| --- | --- | --- | --- |
| Akane, engineer | Wear | +10% speed, no wear build-up | Service the PC with it turned off |
| Hikari, electrician | Bill and breaker | -25% bill, +15% limit, resets it | Walk to the panel |
| Sora, cleaner | Dust and mess | Keeps the dust down | Air duster, pick things up |
| Yuki, data curator | Junk data | Clean packs, users write twice as much | Read and delete lines |
| Rin, network technician | Internet drops | Back in seconds, users leave 25% slower | Restart the router |
| Ameko, cooling technician | Heat | +15% cooling, -10 degrees when it passes 70 | Open the door, use Eco or buy fans |
| Shapell, user support | Unanswered users | Users pay 15% more and leave 10% slower | Publish better versions |
| Shiki, assembler | Parts on the shelf | With the PC off, fits them in empty slots | Carry and fit each part |

Each one sends her résumé when you first meet her problem. Read it in TEAM on the computer and invite her: both sit down in the
garage, you ask three questions, and then you turn her down, ask her to come back with something improved, or sign the contract with
the mouse. She signs in her own hand and only then starts to work, for a fee and a wage per minute.

MAIL on the computer brings letters from clients: a job takes part of the PC for a while and pays more than renting that part out.

The text AI is a real word predictor: it looks at the previous two words. Its score is how well its
data predicts sentences left out of the count, scaled by how much it has learned; only three
sentences of one pattern count (`sim/ai/rating.gd`). Data can be typed, bought in packs
(`data/packs.json`; the cheap ones carry junk) or written by the users of a published AI.

| Hardware | Limits |
| --- | --- |
| RAM | 4 GB: 30 sentences, 120 words · 8 GB: 60, 200 · 16 GB: 100, 300 · 24 GB: 150, 400 |
| Compute (TF) | Training speed |
| SSD | 250 GB: 3 AIs · 1 TB: 8 · 2 TB: 12 |

MORE on the computer holds the rest:

| Tab | What it is |
| --- | --- |
| Ranking | Rival AIs that improve with time, and your reputation. Behind the leader, users leave faster. |
| Inbox | What users write, to keep or throw out (a data curator does it for you). |
| History | Graphs of the last hour, and the AIs you deleted, which still answer. |
| Used parts | Cheap memory, drives, cards and supplies that may be dead, and the scrap of the dead ones. |
| Odd job | Label sentences for money when you have less than $100. |
| Vision | An AI that learns the 5x5 drawings you make. Needs 8 GB. |
| Maze | An agent that learns the maze you build. Needs 16 GB. |

Clients' jobs have deadlines; some are shady. Heatwaves, blackouts, price rises and going viral are announced 30 seconds ahead.
Overclock is the fourth power mode: faster, hotter, and parts can die.

Controls: WASD, Shift, mouse, wheel to zoom, left click to use, right click to put a part back, E to talk to Blubi, B to send her to sleep, T for the notebook of tasks, R to scold one of the girls, Esc. F2 opens the shortcuts for testing (only when run from the editor or a debug build).
Languages: it starts in English; Spanish is in the Esc menu.

## Branches

| Branch | What it is |
| --- | --- |
| `main` | The downloadable game: every part, shop, heat, breaker and the server rack. Export preset "Windows". |
| `demo` | The short browser demo. Export preset "Web Demo". |

## Sound

The game's sounds are the recordings in `assets/audio/`. `game/sfx.gd` says which one each event plays.
Their source and licence are not recorded here yet; confirm them before publishing a build.

## Characters

Five of the crew share a body based on "Akane" by minto_akayama (CC0), with new hair, clothes and tools. Ameko and Hiyori are by HENGE (CC0), and Shapell is CC0. Shiki's head comes from a model without any licence file: get permission or replace her before publishing a build. Blubi is adapted from "DeepSeek-chan Chibi" by maha0525 (CC BY-NC-SA 4.0, non-commercial): see `assets/characters/blubi/CREDITS.md`. A build that is sold needs another model or the authors' permission.

## Roadmap

- [x] Garage: build, power, train, exam, shop, thermals, breaker, save
- [ ] Audio and feedback polish
- [x] Parts modelled at real size, seated in real sockets, with cables between their connectors
- [x] Server rack: servers on rails, accelerators, switch and patch cables
- [x] Browser demo (branch `demo`)
- [x] PC cases, upkeep, crew, companion and Spanish
- [ ] Network and multi-cable routing
- [ ] Undo/redo, key rebinding

The previous implementation is in the history, at commit `c509e2f`.
