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
const MAX_LABELS := 6
const MAX_EXAMPLES := 60

var _w1 := PackedFloat32Array()
var _b1 := PackedFloat32Array()
var _w2 := PackedFloat32Array()
var _b2 := PackedFloat32Array()
var labels: Array[String] = []
var examples: Array[Dictionary] = [] ## {label: index into labels, cells: 25 of "0" and "1"}


func _init() -> void:
	id = "vision"
	title = "Gen 2 · Pattern Vision"
	required_ram = 8.0
	required_tf = 2.0
	max_income = 480.0
	pace = 0.2
	rng.seed = 8402
	var shapes: Array = []
	for i in SHAPES.size():
		shapes.append({"label": i, "cells": SHAPES[i]})
	set_data(LABELS, shapes)


## What it has to tell apart. It starts over: what it knew was about other drawings.
func set_data(p_labels: Array, p_examples: Array) -> void:
	labels.clear()
	for label: Variant in p_labels:
		if labels.size() < MAX_LABELS and str(label).strip_edges() != "":
			labels.append(str(label).strip_edges().left(12))
	examples.clear()
	for item: Variant in p_examples:
		if examples.size() < MAX_EXAMPLES and item is Dictionary and int(item.get("label", -1)) >= 0 and int(item.get("label", -1)) < labels.size() and str(item.get("cells", "")).length() == INPUTS:
			examples.append({"label": int(item.label), "cells": str(item.cells)})
	steps = 0
	history.clear()
	rng.seed = 8402
	_w1.resize(INPUTS * HIDDEN)
	_b1.resize(HIDDEN)
	_b1.fill(0.0)
	_w2.resize(HIDDEN * labels.size())
	_b2.resize(labels.size())
	_b2.fill(0.0)
	for i in _w1.size():
		_w1[i] = rng.randf_range(-0.23, 0.23)
	for i in _w2.size():
		_w2[i] = rng.randf_range(-0.34, 0.34)
	loss = log(maxi(labels.size(), 2))


## Adds a drawing under `name`, a new label if it is one. Returns "" or why not.
func add_example(name: String, cells: String) -> String:
	name = name.strip_edges().left(12)
	if name == "":
		return Lang.t("Say what the drawing is.")
	if cells.length() != INPUTS or not "1" in cells:
		return Lang.t("Draw something first.")
	if examples.size() >= MAX_EXAMPLES:
		return Lang.t("There is no room for more drawings.")
	var names := labels.duplicate()
	if not name in names:
		if names.size() >= MAX_LABELS:
			return Lang.t("It can learn %d things at most.", [MAX_LABELS])
		names.append(name)
	var all := examples.duplicate()
	all.append({"label": names.find(name), "cells": cells})
	set_data(names, all)
	return ""


func data_blocker() -> String:
	var seen := {}
	for item in examples:
		seen[item.label] = true
	return "" if seen.size() >= 2 else Lang.t("Draw at least two different things.")


## What it says about a drawing: {"label", "confidence"}, or empty with nothing to tell apart.
func guess(cells: String) -> Dictionary:
	if labels.size() < 2 or cells.length() != INPUTS:
		return {}
	return _classify(_pixels(cells, 0.0, rng))


func weights() -> Array[PackedFloat32Array]:
	return [_w1, _b1, _w2, _b2]


func set_weights(values: Array[PackedFloat32Array]) -> void:
	_w1 = values[0]
	_b1 = values[1]
	_w2 = values[2]
	_b2 = values[3]


func _sample(example: int, spread: float, source: RandomNumberGenerator) -> PackedFloat32Array:
	return _pixels(str(examples[example].cells), spread, source)


func _pixels(cells: String, spread: float, source: RandomNumberGenerator) -> PackedFloat32Array:
	var x := PackedFloat32Array()
	x.resize(INPUTS)
	for i in INPUTS:
		var value := (1.0 if cells[i] == "1" else 0.0) + source.randf_range(-spread, spread)
		x[i] = clampf(value, 0.0, 1.0)
	return x


func _forward(x: PackedFloat32Array, h: PackedFloat32Array, probs: PackedFloat32Array) -> int:
	var classes := labels.size()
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
	if data_blocker() != "":
		return loss
	var classes := labels.size()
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
		for e in examples.size():
			var c := int(examples[e].label)
			var x := _sample(e, 0.22, rng)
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
	return total / float(count * examples.size())


func _classify(x: PackedFloat32Array) -> Dictionary:
	var h := PackedFloat32Array()
	var probs := PackedFloat32Array()
	h.resize(HIDDEN)
	probs.resize(labels.size())
	var best := _forward(x, h, probs)
	return {"label": labels[best], "confidence": probs[best]}


## A pass needs the right label with at least 60% confidence, so lucky guesses fail.
func exam() -> Array[Dictionary]:
	var source := RandomNumberGenerator.new()
	source.seed = 77
	var results: Array[Dictionary] = []
	if data_blocker() != "":
		return results
	for e in examples.size():
		var wanted := labels[int(examples[e].label)]
		var said := _classify(_sample(e, 0.2, source))
		results.append({
			"question": "Classify a noisy \"%s\"" % wanted,
			"answer": "%s (%d%%)" % [said.label, roundi(float(said.confidence) * 100.0)],
			"passed": said.label == wanted and float(said.confidence) >= 0.6,
		})
	return results


func preview() -> String:
	if data_blocker() != "":
		return ""
	var shown := (steps / 7) % examples.size()
	var lines: Array[String] = []
	for row in 5:
		lines.append(str(examples[shown].cells).substr(row * 5, 5).replace("0", ". ").replace("1", "# "))
	var said := guess(str(examples[shown].cells))
	lines.append("Model sees: %s (%d%%)" % [said.label, roundi(float(said.confidence) * 100.0)])
	return "\n".join(lines)
