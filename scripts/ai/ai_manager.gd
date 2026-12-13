class_name AIManager
extends Node

var models: Dictionary = {}
var model_order: Array[String] = ["gen1_autocomplete", "gen2_vision", "gen3_rl_bot"]
var active_gen_id: String = "gen1_autocomplete"
var training_enabled: bool = false

var _compute_accum: float = 0.0

func _ready() -> void:
	var gen1 := TextLMModel.new()
	var gen2 := PatternMLPModel.new()
	var gen3 := RLMazeModel.new()
	models[gen1.gen_id] = gen1
	models[gen2.gen_id] = gen2
	models[gen3.gen_id] = gen3

func get_active_model() -> BaseAIModel:
	return models.get(active_gen_id, null)

func select_model(gen_id: String) -> bool:
	if not models.has(gen_id):
		return false
	var prev := get_active_model()
	if prev != null:
		prev.is_training = false
	active_gen_id = gen_id
	_compute_accum = 0.0
	return true

func toggle_training(enabled: bool) -> void:
	training_enabled = enabled
	var active := get_active_model()
	if active != null and not enabled:
		active.is_training = false

func _process(delta: float) -> void:
	var active := get_active_model()
	if active == null:
		return

	var can_train := (
		training_enabled
		and GameState.active_rig_powered
		and not GameState.breaker_tripped
		and GameState.active_rig_ram_gb >= active.required_ram_gb
		and GameState.active_rig_tf > 0.0
	)

	active.is_training = can_train
	if not can_train:
		return

	_compute_accum += GameState.active_rig_tf * GameState.throttle_factor * delta * 8.0
	if _compute_accum >= 1.0:
		var steps := clampi(int(_compute_accum), 1, 12)
		_compute_accum = maxf(0.0, _compute_accum - float(steps))
		var noise_level := clampf((GameState.room_temp_c - 70.0) / 30.0, 0.0, 0.6)
		active.train_steps(steps, noise_level)

func run_full_exam(gen_id: String = "") -> Dictionary:
	var target_id := active_gen_id if gen_id.is_empty() else gen_id
	var model: BaseAIModel = models.get(target_id, null)
	if model == null:
		return {
			"gen_id": target_id,
			"score": 0,
			"total": 5,
			"grade": "F",
			"income_rate": 0.0,
			"results": []
		}

	var total := model.get_exam_count()
	var score := 0
	var results: Array = []

	for i in range(total):
		var q_res := model.run_exam_question(i)
		results.append(q_res)
		if q_res.get("passed", false):
			score += 1

	var grade := "F"
	var score_factor := 0.0
	match score:
		5:
			grade = "S"
			score_factor = 1.0
		4:
			grade = "A"
			score_factor = 0.75
		3:
			grade = "B"
			score_factor = 0.50
		2:
			grade = "C"
			score_factor = 0.25
		1:
			grade = "D"
			score_factor = 0.10
		_:
			grade = "F"
			score_factor = 0.0

	var income_rate := model.max_income_per_min * score_factor
	GameState.record_grade(target_id, score, total, grade, income_rate)

	return {
		"gen_id": target_id,
		"score": score,
		"total": total,
		"grade": grade,
		"income_rate": income_rate,
		"results": results
	}
