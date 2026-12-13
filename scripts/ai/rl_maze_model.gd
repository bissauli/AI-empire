class_name RLMazeModel
extends BaseAIModel

const GRID_SIZE := 6
const NUM_STATES := 36
const NUM_ACTIONS := 4

# 0=empty, 1=wall, 2=hazard, 3=goal at (5,5)
const MAZE_GRID: Array[Array] = [
	[0, 0, 1, 0, 0, 0],
	[0, 1, 1, 0, 2, 0],
	[0, 0, 0, 0, 1, 0],
	[2, 1, 0, 1, 1, 0],
	[0, 0, 0, 2, 0, 0],
	[0, 1, 0, 0, 0, 3]
]

const ACTIONS: Array[Vector2i] = [
	Vector2i(0, -1), # UP
	Vector2i(1, 0),  # RIGHT
	Vector2i(0, 1),  # DOWN
	Vector2i(-1, 0)  # LEFT
]

const EXAM_STARTS: Array[Vector2i] = [
	Vector2i(0, 0),
	Vector2i(3, 0),
	Vector2i(0, 4),
	Vector2i(2, 2),
	Vector2i(5, 0)
]

var _rng := RandomNumberGenerator.new()
var _q_table: PackedFloat32Array = PackedFloat32Array()
var _success_rate: float = 0.0
var _epsilon: float = 0.9

func _init() -> void:
	gen_id = "gen3_rl_bot"
	display_name = "Gen 3: RL Maze Bot"
	required_ram_gb = 16
	min_tf = 6.0
	max_income_per_min = 1800.0
	_rng.seed = 1603
	reset_weights()

func reset_weights() -> void:
	super.reset_weights()
	_q_table.resize(NUM_STATES * NUM_ACTIONS)
	for i in range(_q_table.size()):
		_q_table[i] = _rng.randf_range(-0.05, 0.05)
	_success_rate = 0.0
	_epsilon = 0.9
	current_loss = 3.5
	current_accuracy = 0.0
	smarts = 0.0

func train_steps(num_steps: int, noise_level: float) -> Dictionary:
	if num_steps <= 0:
		return {"step_count": step_count, "loss": current_loss, "accuracy": current_accuracy, "smarts": smarts}

	var alpha := 0.25
	var gamma := 0.92
	var total_td_err := 0.0
	var td_count := 0
	var ep_wins := 0

	for _s in range(num_steps):
		var pos := Vector2i(0, 0)
		if step_count % 2 == 1:
			pos = _random_valid_start()

		var max_ep_steps := 28
		var reached := false
		for _t in range(max_ep_steps):
			var state := pos.y * GRID_SIZE + pos.x
			var eff_eps := clampf(_epsilon + noise_level * 0.5, 0.08, 0.95)
			var action := 0
			if _rng.randf() < eff_eps:
				action = _rng.randi_range(0, NUM_ACTIONS - 1)
			else:
				action = _best_action(state)

			var next_pos := pos + ACTIONS[action]
			var reward := -0.05
			var done := false

			if not _is_in_bounds(next_pos) or _cell_at(next_pos) == 1:
				next_pos = pos
				reward = -0.45
			elif _cell_at(next_pos) == 2:
				reward = -4.0
				done = true
			elif _cell_at(next_pos) == 3:
				reward = 10.0
				done = true
				reached = true

			var next_state := next_pos.y * GRID_SIZE + next_pos.x
			var max_next_q := 0.0 if done else _max_q(next_state)
			var q_idx := state * NUM_ACTIONS + action
			var target := reward + gamma * max_next_q
			if noise_level > 0.0:
				target += _rng.randf_range(-1.0, 1.0) * noise_level * 1.8

			var td_err := target - _q_table[q_idx]
			_q_table[q_idx] += alpha * td_err
			total_td_err += absf(td_err)
			td_count += 1

			pos = next_pos
			if done:
				break

		if reached:
			ep_wins += 1
		step_count += 1
		_epsilon = maxf(0.10, _epsilon * 0.992)

	var batch_sr := float(ep_wins) / float(num_steps)
	_success_rate = lerpf(_success_rate, batch_sr, 0.25)
	current_accuracy = _success_rate

	var avg_td := total_td_err / float(max(1, td_count))
	var loss := clampf(avg_td * 0.8 + (1.0 - _success_rate) * 2.5, 0.05, 4.0)
	_record_loss(loss)

	smarts = clampf(_success_rate * 100.0, 0.0, 100.0)

	return {
		"step_count": step_count,
		"loss": current_loss,
		"accuracy": current_accuracy,
		"smarts": smarts
	}

func infer(start_pos: Variant) -> Variant:
	var pos := Vector2i(0, 0)
	if start_pos is Vector2i:
		pos = start_pos
	elif start_pos is Array and start_pos.size() >= 2:
		pos = Vector2i(int(start_pos[0]), int(start_pos[1]))

	var path: Array[Vector2i] = [pos]
	var reached_goal := false
	var max_steps := 20

	for _i in range(max_steps):
		if _cell_at(pos) == 3:
			reached_goal = true
			break
		var state := pos.y * GRID_SIZE + pos.x
		var action := _best_action(state)
		var next_pos := pos + ACTIONS[action]
		if not _is_in_bounds(next_pos) or _cell_at(next_pos) == 1:
			break
		pos = next_pos
		path.append(pos)
		if _cell_at(pos) == 3:
			reached_goal = true
			break
		if _cell_at(pos) == 2:
			break

	return {
		"path": path,
		"reached_goal": reached_goal,
		"steps": path.size() - 1
	}

func get_live_preview() -> Dictionary:
	var rollout: Dictionary = infer(Vector2i(0, 0))
	var q_max: Array = []
	q_max.resize(NUM_STATES)
	for s in range(NUM_STATES):
		q_max[s] = _max_q(s)

	var grid_copy: Array = []
	for row in MAZE_GRID:
		grid_copy.append(row.duplicate())

	return {
		"type": "rl",
		"grid": grid_copy,
		"path": rollout["path"],
		"reached_goal": rollout["reached_goal"],
		"success_rate": _success_rate,
		"q_max": q_max
	}

func run_exam_question(q_idx: int) -> Dictionary:
	var idx := clampi(q_idx, 0, EXAM_STARTS.size() - 1)
	var start := EXAM_STARTS[idx]
	var rollout: Dictionary = infer(start)
	var reached: bool = rollout["reached_goal"]
	var steps: int = rollout["steps"]
	var passed := reached and steps <= 20
	return {
		"question": "Navigate from (%d, %d) to Goal (5, 5)" % [start.x, start.y],
		"expected": "Goal in <= 20 steps",
		"actual": ("Reached in %d steps" % steps) if reached else ("Failed after %d steps" % steps),
		"passed": passed
	}

func _is_in_bounds(pos: Vector2i) -> bool:
	return pos.x >= 0 and pos.x < GRID_SIZE and pos.y >= 0 and pos.y < GRID_SIZE

func _cell_at(pos: Vector2i) -> int:
	return int(MAZE_GRID[pos.y][pos.x])

func _best_action(state: int) -> int:
	var base := state * NUM_ACTIONS
	var best_a := 0
	var best_q := _q_table[base]
	for a in range(1, NUM_ACTIONS):
		var q := _q_table[base + a]
		if q > best_q:
			best_q = q
			best_a = a
	return best_a

func _max_q(state: int) -> float:
	var base := state * NUM_ACTIONS
	var best_q := _q_table[base]
	for a in range(1, NUM_ACTIONS):
		var q := _q_table[base + a]
		if q > best_q:
			best_q = q
	return best_q

func _random_valid_start() -> Vector2i:
	for _attempt in range(12):
		var p := Vector2i(_rng.randi_range(0, GRID_SIZE - 1), _rng.randi_range(0, GRID_SIZE - 1))
		if _cell_at(p) == 0:
			return p
	return Vector2i(0, 0)
