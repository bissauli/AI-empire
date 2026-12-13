extends Node

var money: float = 180.0
var total_earned: float = 0.0
var passive_income_per_min: float = 0.0

var circuit_max_watts: float = 650.0
var circuit_current_watts: float = 0.0
var breaker_tripped: bool = false
var electrician_240v_installed: bool = false
var loft_unlocked: bool = false

var room_temp_c: float = 20.0
var throttle_factor: float = 1.0
var garage_door_open: bool = false

var active_rig_powered: bool = false
var active_rig_tf: float = 0.0
var active_rig_ram_gb: int = 0

var unlocked_generations: Array[String] = ["gen1_autocomplete"]
var best_grades: Dictionary = {}
var leaderboard: Array[Dictionary] = [
	{"name": "GarageGPT-Nano (You)", "gen": "Autocomplete", "grade": "-", "income": 0.0, "is_player": true},
	{"name": "ByteBoi v1", "gen": "Autocomplete", "grade": "B", "income": 65.0, "is_player": false},
	{"name": "LoftVision", "gen": "Vision MLP", "grade": "A", "income": 360.0, "is_player": false},
	{"name": "DesertMind-RL", "gen": "RL Bot", "grade": "S", "income": 1800.0, "is_player": false}
]

var ollama_enabled: bool = false
var ollama_url: String = "http://127.0.0.1:11434"
var ollama_model: String = "llama3.2"

var _income_tick_accum: float = 0.0

func _ready() -> void:
	Loc.ensure_loaded()
	_ensure_input_actions()

func _process(delta: float) -> void:
	if passive_income_per_min > 0.0 and active_rig_powered and not breaker_tripped:
		var earned := (passive_income_per_min / 60.0) * delta
		money += earned
		total_earned += earned
		_income_tick_accum += delta
		if _income_tick_accum >= 0.25:
			_income_tick_accum = 0.0
			GameEvents.money_changed.emit(money)

func spend_money(amount: float) -> bool:
	if money < amount:
		return false
	money -= amount
	GameEvents.money_changed.emit(money)
	return true

func add_money(amount: float) -> void:
	if amount <= 0.0:
		return
	money += amount
	total_earned += amount
	GameEvents.money_changed.emit(money)

func upgrade_circuit(new_max_watts: float) -> void:
	circuit_max_watts = maxf(circuit_max_watts, new_max_watts)
	electrician_240v_installed = true
	breaker_tripped = false
	GameEvents.breaker_state_changed.emit(false, circuit_current_watts, circuit_max_watts)
	GameEvents.notification_pushed.emit("Electrician installed 240V circuit! Max load: %dW" % int(circuit_max_watts), "success")

func record_grade(gen_id: String, score: int, total: int, grade: String, income_rate: float) -> void:
	var prev: Dictionary = best_grades.get(gen_id, {"score": -1, "grade": "-", "income": 0.0})
	if score >= prev["score"]:
		best_grades[gen_id] = {"score": score, "total": total, "grade": grade, "income": income_rate}

	var best_total_income := 0.0
	for k in best_grades.keys():
		best_total_income = maxf(best_total_income, float(best_grades[k]["income"]))
	if best_total_income > passive_income_per_min:
		passive_income_per_min = best_total_income
		GameEvents.income_rate_changed.emit(passive_income_per_min)

	if gen_id == "gen1_autocomplete" and score >= 3 and not unlocked_generations.has("gen2_vision"):
		unlocked_generations.append("gen2_vision")
		GameEvents.notification_pushed.emit("Unlocked Gen 2: Vision MLP (Requires 8GB RAM)!", "success")
	elif gen_id == "gen2_vision" and score >= 3 and not unlocked_generations.has("gen3_rl_bot"):
		unlocked_generations.append("gen3_rl_bot")
		GameEvents.notification_pushed.emit("Unlocked Gen 3: RL Maze Bot (Requires 16GB RAM)!", "success")

	for entry in leaderboard:
		if entry.get("is_player", false):
			entry["grade"] = grade
			entry["income"] = passive_income_per_min
			entry["gen"] = gen_id.replace("gen1_", "").replace("gen2_", "").replace("gen3_", "").capitalize()
	leaderboard.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["income"]) > float(b["income"])
	)
	GameEvents.model_graded.emit(gen_id, score, total, grade, passive_income_per_min)

func _ensure_input_actions() -> void:
	var bindings := {
		"move_forward": KEY_W,
		"move_back": KEY_S,
		"move_left": KEY_A,
		"move_right": KEY_D,
		"interact": KEY_E,
		"drop": KEY_Q,
		"rotate_part": KEY_R,
		"build_mode": KEY_F,
		"move_rig": KEY_G,
		"sprint": KEY_SHIFT,
		"toggle_help": KEY_H
	}
	for action_name in bindings.keys():
		if not InputMap.has_action(action_name):
			InputMap.add_action(action_name)
			var ev := InputEventKey.new()
			ev.physical_keycode = bindings[action_name]
			InputMap.action_add_event(action_name, ev)
