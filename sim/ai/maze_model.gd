class_name MazeModel
extends AIModel
## Tabular Q-learning agent. '#' wall, '!' hazard, 'G' goal.

const MAZE: Array[String] = [
	"..#...",
	".##.!.",
	"....#.",
	"!#.##.",
	"...!..",
	".#...G",
]
const SIZE := 6
const MOVES: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const STARTS: Array[Vector2i] = [Vector2i(0, 0), Vector2i(3, 0), Vector2i(0, 4), Vector2i(2, 2), Vector2i(5, 0)]

var _q := PackedFloat32Array()
var rows: Array[String] = MAZE.duplicate()


func _init() -> void:
	id = "maze"
	title = "Gen 3 · Maze Agent"
	required_ram = 16.0
	required_tf = 6.0
	max_income = 1800.0
	pace = 0.1
	_reset()


func _reset() -> void:
	steps = 0
	history.clear()
	rng.seed = 1603
	_q.resize(SIZE * SIZE * MOVES.size())
	for i in _q.size():
		_q[i] = rng.randf_range(-0.05, 0.05)
	loss = 3.5


func weights() -> Array[PackedFloat32Array]:
	return [_q]


func set_weights(values: Array[PackedFloat32Array]) -> void:
	_q = values[0]


## A new maze: it starts learning from nothing.
func set_maze(p_rows: Array) -> bool:
	if p_rows.size() != SIZE:
		return false
	var clean: Array[String] = []
	for row: Variant in p_rows:
		var text := str(row)
		if text.length() != SIZE:
			return false
		for mark in text:
			if not mark in ".#!G":
				return false
		clean.append(text)
	rows = clean
	_reset()
	return true


## Turns a cell into the next thing: floor, wall, trap. The start and the goal stay.
func cycle(pos: Vector2i) -> void:
	var mark := _cell(pos)
	if pos == Vector2i.ZERO or mark == "G" or _cell(pos) == "":
		return
	var changed: Array = rows.duplicate()
	var row: String = changed[pos.y]
	changed[pos.y] = row.left(pos.x) + {".": "#", "#": "!", "!": "."}[mark] + row.substr(pos.x + 1)
	set_maze(changed)


func cell(pos: Vector2i) -> String:
	return _cell(pos)


func solvable() -> bool:
	var open: Array[Vector2i] = [Vector2i.ZERO]
	var seen := {Vector2i.ZERO: true}
	while not open.is_empty():
		var at: Vector2i = open.pop_back()
		for move in MOVES:
			var next: Vector2i = at + move
			var mark := _cell(next)
			if mark == "G":
				return true
			if mark == "." and not seen.has(next):
				seen[next] = true
				open.append(next)
	return false


## Only the starts that are free and have a way to the goal count.
func _starts() -> Array[Vector2i]:
	var starts: Array[Vector2i] = []
	for start in STARTS:
		if _cell(start) == "." and _reaches(start):
			starts.append(start)
	return starts


func _reaches(from: Vector2i) -> bool:
	var open: Array[Vector2i] = [from]
	var seen := {from: true}
	while not open.is_empty():
		var at: Vector2i = open.pop_back()
		for move in MOVES:
			var next: Vector2i = at + move
			var mark := _cell(next)
			if mark == "G":
				return true
			if mark == "." and not seen.has(next):
				seen[next] = true
				open.append(next)
	return false


func _cell(pos: Vector2i) -> String:
	if pos.x < 0 or pos.y < 0 or pos.x >= SIZE or pos.y >= SIZE:
		return "#"
	return rows[pos.y][pos.x]


func _best_move(pos: Vector2i) -> int:
	var base := (pos.y * SIZE + pos.x) * MOVES.size()
	var best := 0
	for a in range(1, MOVES.size()):
		if _q[base + a] > _q[base + best]:
			best = a
	return best


func _train(count: int, noise: float) -> float:
	var error := 0.0
	var updates := 0
	for episode in count:
		# Alternate between the entrance and a random free cell so every state gets visited.
		var pos := Vector2i.ZERO
		if (steps + episode) % 2 == 1:
			var candidate := Vector2i(rng.randi_range(0, SIZE - 1), rng.randi_range(0, SIZE - 1))
			if _cell(candidate) == ".":
				pos = candidate
		var epsilon := clampf(maxf(0.1, 0.9 * pow(0.992, steps + episode)) + noise * 0.5, 0.1, 0.95)
		for _t in 28:
			var action := rng.randi_range(0, 3) if rng.randf() < epsilon else _best_move(pos)
			var next := pos + MOVES[action]
			var reward := -0.05
			var done := false
			match _cell(next):
				"#":
					next = pos
					reward = -0.45
				"!":
					reward = -4.0
					done = true
				"G":
					reward = 10.0
					done = true
			var target := reward
			if not done:
				target += 0.92 * _q[(next.y * SIZE + next.x) * 4 + _best_move(next)]
			if noise > 0.0:
				target += rng.randf_range(-1.0, 1.0) * noise * 1.8
			var index := (pos.y * SIZE + pos.x) * 4 + action
			var delta := target - _q[index]
			_q[index] += 0.25 * delta
			error += absf(delta)
			updates += 1
			pos = next
			if done:
				break
	return error / float(maxi(updates, 1))


## Follows the greedy policy from a start cell.
func rollout(start: Vector2i) -> Array[Vector2i]:
	var path: Array[Vector2i] = [start]
	var pos := start
	for _i in 20:
		var next := pos + MOVES[_best_move(pos)]
		if _cell(next) == "#":
			break
		pos = next
		path.append(pos)
		if _cell(pos) != ".":
			break
	return path


func exam() -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	for start in _starts():
		var path := rollout(start)
		var reached := _cell(path[-1]) == "G"
		results.append({
			"question": "Reach the goal from (%d, %d)" % [start.x, start.y],
			"answer": "%s after %d moves" % ["goal" if reached else "stuck", path.size() - 1],
			"passed": reached,
		})
	return results


func preview() -> String:
	var path := rollout(Vector2i.ZERO)
	var lines: Array[String] = []
	for y in SIZE:
		var line := ""
		for x in SIZE:
			var mark := rows[y][x]
			if mark == "." and Vector2i(x, y) in path:
				mark = "*"
			line += mark + " "
		lines.append(line)
	return "\n".join(lines)
