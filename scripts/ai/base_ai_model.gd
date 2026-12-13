class_name BaseAIModel
extends RefCounted

var gen_id: String = ""
var display_name: String = ""
var required_ram_gb: int = 4
var min_tf: float = 0.5
var max_income_per_min: float = 120.0

var smarts: float = 0.0
var step_count: int = 0
var loss_history: PackedFloat32Array = PackedFloat32Array()
var current_loss: float = 4.0
var current_accuracy: float = 0.0
var is_training: bool = false

const MAX_LOSS_HISTORY := 240

func reset_weights() -> void:
	smarts = 0.0
	step_count = 0
	loss_history = PackedFloat32Array()
	current_loss = 4.0
	current_accuracy = 0.0
	is_training = false

func train_steps(_num_steps: int, _noise_level: float) -> Dictionary:
	return {
		"step_count": step_count,
		"loss": current_loss,
		"accuracy": current_accuracy,
		"smarts": smarts
	}

func infer(_input_data: Variant) -> Variant:
	return null

func get_live_preview() -> Dictionary:
	return {}

func run_exam_question(_q_idx: int) -> Dictionary:
	return {
		"question": "",
		"expected": "",
		"actual": "",
		"passed": false
	}

func get_exam_count() -> int:
	return 5

func _record_loss(loss: float) -> void:
	current_loss = loss
	loss_history.append(loss)
	if loss_history.size() > MAX_LOSS_HISTORY:
		loss_history.remove_at(0)
