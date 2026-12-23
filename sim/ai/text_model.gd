class_name TextModel
extends AIModel
## Word predictor: next word from the previous two, one softmax layer trained with SGD.

const CORPUS: Array[String] = [
	"neural networks learn from data", "gpu compute speeds up training",
	"cool the server to prevent overheating", "power cables plug into wall",
	"build an ai in the garage", "deep neural networks extract useful features",
	"training a language model takes compute", "fast gpu memory accelerates tensor math",
	"case fans exhaust hot air outside", "box fans cool the warm garage",
	"high room temperature causes thermal throttling", "overheating degrades model weight updates",
	"check the breaker before adding gpus", "plug the psu into the outlet",
	"more ram unlocks larger ai models", "gradient descent minimizes cross entropy loss",
	"backpropagation updates weights after each batch", "lower loss means smarter text predictions",
	"early weights produce random garbled words", "clean data helps the model generalize",
	"airflow keeps the motherboard and cpu cool", "open the garage door for fresh air",
	"watch the wattage on the circuit", "good grades earn higher passive income",
	"the ai learns patterns from examples", "local models run privately on your rig",
	"silicon chips turn electricity into intelligence", "every rig starts with scrap parts",
]
const EXAM: Array = [
	["neural networks", "learn"], ["gpu compute", "speeds"], ["cool the server", "to"],
	["power cables", "plug"], ["build an ai", "in"],
]
const BATCH := 16
const RATE := 0.28

var _words: Array[String] = ["<start>", "<end>"]
var _ids: Dictionary = {}
var _pairs: Array[Vector3i] = [] ## (two back, one back, target)
var _cursor := 0
var _w1 := PackedFloat32Array()
var _w2 := PackedFloat32Array()


func _init() -> void:
	id = "autocomplete"
	title = "Gen 1 · Autocomplete"
	required_ram = 4.0
	required_tf = 0.5
	max_income = 120.0
	pace = 2.0
	rng.seed = 4201
	for sentence in CORPUS:
		for word in sentence.split(" "):
			if not _ids.has(word):
				_ids[word] = _words.size()
				_words.append(word)
	for sentence in CORPUS:
		var a := 0
		var b := 0
		for word in sentence.split(" "):
			_pairs.append(Vector3i(a, b, _ids[word]))
			a = b
			b = _ids[word]
		_pairs.append(Vector3i(a, b, 1))
	var size := _words.size()
	_w1.resize(size * size)
	_w2.resize(size * size)
	for i in _w1.size():
		_w1[i] = rng.randf_range(-0.18, 0.18)
		_w2[i] = rng.randf_range(-0.12, 0.12)
	loss = log(size)


func weights() -> Array[PackedFloat32Array]:
	return [_w1, _w2]


func set_weights(values: Array[PackedFloat32Array]) -> void:
	_w1 = values[0]
	_w2 = values[1]


func _train(count: int, noise: float) -> float:
	var size := _words.size()
	var logits := PackedFloat32Array()
	var probs := PackedFloat32Array()
	logits.resize(size)
	probs.resize(size)
	var total := 0.0
	for _i in count * BATCH:
		var pair := _pairs[_cursor]
		_cursor = (_cursor + 1) % _pairs.size()
		var row1 := pair.y * size
		var row2 := pair.x * size
		for v in size:
			logits[v] = _w1[row1 + v] + _w2[row2 + v]
		softmax(logits, probs)
		total -= log(maxf(probs[pair.z], 1e-7))
		for v in size:
			var grad := probs[v] - (1.0 if v == pair.z else 0.0)
			if noise > 0.0:
				grad += rng.randf_range(-1.0, 1.0) * noise * 0.45
			_w1[row1 + v] -= RATE * grad
			_w2[row2 + v] -= RATE * grad
	return total / float(count * BATCH)


## Greedy continuation of a prompt, up to four words.
func complete(prompt: String) -> String:
	var a := 0
	var b := 0
	for word in prompt.to_lower().split(" ", false):
		a = b
		b = _ids.get(word, 0)
	var size := _words.size()
	var out: Array[String] = []
	for _i in 4:
		var best := 1
		var best_value := -INF
		for v in range(1, size):
			var value := _w1[b * size + v] + _w2[a * size + v]
			if value > best_value:
				best_value = value
				best = v
		if best == 1:
			break
		out.append(_words[best])
		a = b
		b = best
	return " ".join(out)


func exam() -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	for item: Array in EXAM:
		var answer := complete(item[0])
		results.append({"question": "Complete \"%s ...\"" % item[0], "answer": answer, "passed": answer.get_slice(" ", 0) == item[1]})
	return results


func preview() -> String:
	var lines: Array[String] = []
	for item: Array in EXAM.slice(0, 3):
		lines.append("> %s %s" % [item[0], complete(item[0])])
	return "\n".join(lines)
