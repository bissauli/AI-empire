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

Controls: WASD, Shift, mouse, left click to use, right click to put a part back, Esc.

## Roadmap

- [x] Garage: build, power, train, exam, shop, thermals, breaker, save
- [ ] Audio and feedback polish
- [ ] Server racks (`rack_corbel_n4`, `server_node_*` models are ready)
- [ ] Network and multi-cable routing
- [ ] Undo/redo, key rebinding

The previous implementation is in the history, at commit `c509e2f`.
