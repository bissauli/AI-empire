class_name VisionModel
extends AIModel
## 25-12-5 perceptron that classifies noisy 5x5 shapes, trained with backpropagation.

const LABELS: Array[String] = ["O", "I", "X", "+", "T"]
const SHAPES: Array[String] = [
	"01110" + "10001" + "10001" + "10001" + "01110",
	"01110" + "00100" + "00100" + "00100" + "01110",
	"10001" + "01010" + "00100" + "01010" + "10001",
	"00100" + "00100" + "11111" + "00100" + "00100",
	"11111" + "00100" + "00100" + "00100" + "00100",
]
const INPUTS := 25
const HIDDEN := 12
const RATE := 0.08

var _w1 := PackedFloat32Array()
var _b1 := PackedFloat32Array()
var _w2 := PackedFloat32Array()
var _b2 := PackedFloat32Array()


func _init() -> void:
	id = "vision"
	title = "Gen 2 · Pattern Vision"
	required_ram = 8.0
	required_tf = 2.0
	max_income = 480.0
	pace = 0.2
	rng.seed = 8402
	_w1.resize(INPUTS * HIDDEN)
	_b1.resize(HIDDEN)
	_w2.resize(HIDDEN * LABELS.size())
	_b2.resize(LABELS.size())
	for i in _w1.size():
		_w1[i] = rng.randf_range(-0.23, 0.23)
	for i in _w2.size():
		_w2[i] = rng.randf_range(-0.34, 0.34)
	loss = log(LABELS.size())


func weights() -> Array[PackedFloat32Array]:
	return [_w1, _b1, _w2, _b2]


func set_weights(values: Array[PackedFloat32Array]) -> void:
	_w1 = values[0]
	_b1 = values[1]
	_w2 = values[2]
	_b2 = values[3]


func _sample(label: int, spread: float, source: RandomNumberGenerator) -> PackedFloat32Array:
	var x := PackedFloat32Array()
	x.resize(INPUTS)
	for i in INPUTS:
		var value := (1.0 if SHAPES[label][i] == "1" else 0.0) + source.randf_range(-spread, spread)
		x[i] = clampf(value, 0.0, 1.0)
	return x


func _forward(x: PackedFloat32Array, h: PackedFloat32Array, probs: PackedFloat32Array) -> int:
	var classes := LABELS.size()
	for j in HIDDEN:
		var sum := _b1[j]
		for i in INPUTS:
			sum += x[i] * _w1[i * HIDDEN + j]
		h[j] = tanh(sum)
	var logits := PackedFloat32Array()
	logits.resize(classes)
	for k in classes:
		var sum := _b2[k]
		for j in HIDDEN:
			sum += h[j] * _w2[j * classes + k]
		logits[k] = sum
	return softmax(logits, probs)


func _train(count: int, noise: float) -> float:
	var classes := LABELS.size()
	var h := PackedFloat32Array()
	var probs := PackedFloat32Array()
	var dz := PackedFloat32Array()
	var dh := PackedFloat32Array()
	h.resize(HIDDEN)
	dh.resize(HIDDEN)
	probs.resize(classes)
	dz.resize(classes)
	var total := 0.0
	for _step in count:
		for c in classes:
			var x := _sample(c, 0.22, rng)
			_forward(x, h, probs)
			total -= log(maxf(probs[c], 1e-7))
			for k in classes:
				dz[k] = probs[k] - (1.0 if k == c else 0.0)
				if noise > 0.0:
					dz[k] += rng.randf_range(-1.0, 1.0) * noise * 0.65
			for j in HIDDEN:
				var sum := 0.0
				for k in classes:
					sum += _w2[j * classes + k] * dz[k]
				dh[j] = sum * (1.0 - h[j] * h[j])
			for j in HIDDEN:
				for k in classes:
					_w2[j * classes + k] -= RATE * h[j] * dz[k]
			for k in classes:
				_b2[k] -= RATE * dz[k]
			for i in INPUTS:
				for j in HIDDEN:
					_w1[i * HIDDEN + j] -= RATE * x[i] * dh[j]
			for j in HIDDEN:
				_b1[j] -= RATE * dh[j]
	return total / float(count * classes)


func _classify(x: PackedFloat32Array) -> Dictionary:
	var h := PackedFloat32Array()
	var probs := PackedFloat32Array()
	h.resize(HIDDEN)
	probs.resize(LABELS.size())
	var best := _forward(x, h, probs)
	return {"label": LABELS[best], "confidence": probs[best]}


## A pass needs the right label with at least 60% confidence, so lucky guesses fail.
func exam() -> Array[Dictionary]:
	var source := RandomNumberGenerator.new()
	source.seed = 77
	var results: Array[Dictionary] = []
	for c in LABELS.size():
		var guess := _classify(_sample(c, 0.2, source))
		results.append({
			"question": "Classify a noisy \"%s\"" % LABELS[c],
			"answer": "%s (%d%%)" % [guess.label, roundi(float(guess.confidence) * 100.0)],
			"passed": guess.label == LABELS[c] and float(guess.confidence) >= 0.6,
		})
	return results


func preview() -> String:
	var shown := (steps / 7) % LABELS.size()
	var lines: Array[String] = []
	for row in 5:
		lines.append(SHAPES[shown].substr(row * 5, 5).replace("0", ". ").replace("1", "# "))
	var guess := _classify(_sample(shown, 0.0, RandomNumberGenerator.new()))
	lines.append("Model sees: %s (%d%%)" % [guess.label, roundi(float(guess.confidence) * 100.0)])
	return "\n".join(lines)
