class_name AIModel
extends RefCounted
## Base class of the trainable models. Subclasses hold real weights and learn from data.

const EXAM_SIZE := 5
const MAX_HISTORY := 120

var id := ""
var title := ""
var required_ram := 4.0
var required_tf := 0.5
var max_income := 0.0 ## Dollars per minute for a perfect exam.
var pace := 1.0 ## Training steps per second for each TF of compute.

var steps := 0
var loss := 0.0
var history := PackedFloat32Array()
var rng := RandomNumberGenerator.new()


func train(count: int, noise: float) -> void:
	if count <= 0:
		return
	loss = _train(count, clampf(noise, 0.0, 1.0))
	steps += count
	history.append(loss)
	if history.size() > MAX_HISTORY:
		history.remove_at(0)


## Returns [{question, answer, passed}] with EXAM_SIZE entries.
func exam() -> Array[Dictionary]:
	return []


func preview() -> String:
	return ""


## The live weight arrays, in a stable order.
func weights() -> Array[PackedFloat32Array]:
	return []


func set_weights(_values: Array[PackedFloat32Array]) -> void:
	pass


func _train(_count: int, _noise: float) -> float:
	return 0.0


static func softmax(logits: PackedFloat32Array, probs: PackedFloat32Array) -> int:
	var best := 0
	for i in logits.size():
		if logits[i] > logits[best]:
			best = i
	var top := logits[best]
	var sum := 0.0
	for i in logits.size():
		probs[i] = exp(logits[i] - top)
		sum += probs[i]
	for i in logits.size():
		probs[i] /= sum
	return best


func to_dict() -> Dictionary:
	var packed: Array = []
	for array in weights():
		packed.append("" if array.is_empty() else Marshalls.raw_to_base64(array.to_byte_array())) # Godot refuses empty data.
	return {"steps": steps, "loss": loss, "history": Array(history), "rng": str(rng.state), "weights": packed}


## Applies saved state. Returns false and changes nothing if the data does not fit.
func load_dict(data: Dictionary) -> bool:
	var packed: Variant = data.get("weights")
	var current := weights()
	if not packed is Array or packed.size() != current.size():
		return false
	var loaded: Array[PackedFloat32Array] = []
	for i in current.size():
		if not packed[i] is String:
			return false
		var bytes := PackedByteArray() if packed[i] == "" else Marshalls.base64_to_raw(packed[i])
		if bytes.size() != current[i].size() * 4:
			return false
		loaded.append(bytes.to_float32_array())
	set_weights(loaded)
	steps = int(data.get("steps", 0))
	loss = float(data.get("loss", 0.0))
	history = PackedFloat32Array(data.get("history", []))
	rng.state = str(data.get("rng", "0")).to_int()
	return true
