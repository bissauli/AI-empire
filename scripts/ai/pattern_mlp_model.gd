class_name PatternMLPModel
extends BaseAIModel

const INPUT_SIZE := 25
const HIDDEN_SIZE := 12
const NUM_CLASSES := 5
const CLASS_NAMES: Array[String] = ["O", "I", "X", "+", "T"]

const PROTOTYPES: Array[Array] = [
	# O
	[
		0.0, 1.0, 1.0, 1.0, 0.0,
		1.0, 0.0, 0.0, 0.0, 1.0,
		1.0, 0.0, 0.0, 0.0, 1.0,
		1.0, 0.0, 0.0, 0.0, 1.0,
		0.0, 1.0, 1.0, 1.0, 0.0
	],
	# I
	[
		0.0, 1.0, 1.0, 1.0, 0.0,
		0.0, 0.0, 1.0, 0.0, 0.0,
		0.0, 0.0, 1.0, 0.0, 0.0,
		0.0, 0.0, 1.0, 0.0, 0.0,
		0.0, 1.0, 1.0, 1.0, 0.0
	],
	# X
	[
		1.0, 0.0, 0.0, 0.0, 1.0,
		0.0, 1.0, 0.0, 1.0, 0.0,
		0.0, 0.0, 1.0, 0.0, 0.0,
		0.0, 1.0, 0.0, 1.0, 0.0,
		1.0, 0.0, 0.0, 0.0, 1.0
	],
	# +
	[
		0.0, 0.0, 1.0, 0.0, 0.0,
		0.0, 0.0, 1.0, 0.0, 0.0,
		1.0, 1.0, 1.0, 1.0, 1.0,
		0.0, 0.0, 1.0, 0.0, 0.0,
		0.0, 0.0, 1.0, 0.0, 0.0
	],
	# T
	[
		1.0, 1.0, 1.0, 1.0, 1.0,
		0.0, 0.0, 1.0, 0.0, 0.0,
		0.0, 0.0, 1.0, 0.0, 0.0,
		0.0, 0.0, 1.0, 0.0, 0.0,
		0.0, 0.0, 1.0, 0.0, 0.0
	]
]

# Held-out noisy exam patterns (one per class)
const EXAM_PATTERNS: Array[Array] = [
	# Noisy O
	[
		0.1, 0.9, 1.0, 0.85, 0.0,
		0.9, 0.15, 0.0, 0.0, 0.95,
		1.0, 0.0, 0.1, 0.0, 0.8,
		0.85, 0.0, 0.0, 0.2, 1.0,
		0.0, 0.9, 0.85, 1.0, 0.1
	],
	# Noisy I
	[
		0.0, 0.85, 1.0, 0.9, 0.1,
		0.0, 0.1, 0.95, 0.0, 0.0,
		0.1, 0.0, 0.85, 0.1, 0.0,
		0.0, 0.0, 1.0, 0.15, 0.0,
		0.0, 0.9, 0.9, 0.8, 0.0
	],
	# Noisy X
	[
		0.9, 0.1, 0.0, 0.0, 1.0,
		0.0, 0.85, 0.1, 0.9, 0.0,
		0.0, 0.15, 0.95, 0.0, 0.0,
		0.1, 0.9, 0.0, 0.85, 0.0,
		0.95, 0.0, 0.0, 0.1, 0.9
	],
	# Noisy +
	[
		0.0, 0.1, 0.9, 0.0, 0.0,
		0.0, 0.0, 0.85, 0.1, 0.0,
		0.9, 1.0, 0.95, 0.85, 0.9,
		0.1, 0.0, 0.9, 0.0, 0.0,
		0.0, 0.0, 0.85, 0.1, 0.0
	],
	# Noisy T
	[
		0.95, 0.9, 1.0, 0.85, 0.9,
		0.1, 0.0, 0.9, 0.0, 0.15,
		0.0, 0.1, 0.95, 0.0, 0.0,
		0.0, 0.0, 0.85, 0.1, 0.0,
		0.0, 0.0, 0.9, 0.0, 0.0
	]
]

var _rng := RandomNumberGenerator.new()

var _w1: PackedFloat32Array = PackedFloat32Array() # 25 * 12
var _b1: PackedFloat32Array = PackedFloat32Array() # 12
var _w2: PackedFloat32Array = PackedFloat32Array() # 12 * 5
var _b2: PackedFloat32Array = PackedFloat32Array() # 5

var _last_grid: Array = []
var _last_predicted: String = "O"

func _init() -> void:
	gen_id = "gen2_vision"
	display_name = "Gen 2: Pattern Vision MLP"
	required_ram_gb = 8
	min_tf = 2.0
	max_income_per_min = 480.0
	_rng.seed = 8402
	reset_weights()

func reset_weights() -> void:
	super.reset_weights()
	_w1.resize(INPUT_SIZE * HIDDEN_SIZE)
	_b1.resize(HIDDEN_SIZE)
	_w2.resize(HIDDEN_SIZE * NUM_CLASSES)
	_b2.resize(NUM_CLASSES)

	var scale1 := sqrt(2.0 / float(INPUT_SIZE + HIDDEN_SIZE))
	var scale2 := sqrt(2.0 / float(HIDDEN_SIZE + NUM_CLASSES))
	for i in range(_w1.size()):
		_w1[i] = _rng.randf_range(-scale1, scale1)
	for i in range(_b1.size()):
		_b1[i] = 0.0
	for i in range(_w2.size()):
		_w2[i] = _rng.randf_range(-scale2, scale2)
	for i in range(_b2.size()):
		_b2[i] = 0.0

	_last_grid = PROTOTYPES[0].duplicate()
	var res: Dictionary = infer(_last_grid)
	_last_predicted = res["label"]
	_evaluate_exam_metrics()

func train_steps(num_steps: int, noise_level: float) -> Dictionary:
	if num_steps <= 0:
		return {"step_count": step_count, "loss": current_loss, "accuracy": current_accuracy, "smarts": smarts}

	var lr := 0.08
	var total_loss := 0.0
	var correct := 0
	var total_samples := num_steps * NUM_CLASSES

	var x := PackedFloat32Array()
	x.resize(INPUT_SIZE)
	var h := PackedFloat32Array()
	h.resize(HIDDEN_SIZE)
	var logits := PackedFloat32Array()
	logits.resize(NUM_CLASSES)
	var probs := PackedFloat32Array()
	probs.resize(NUM_CLASSES)
	var dz := PackedFloat32Array()
	dz.resize(NUM_CLASSES)
	var dh := PackedFloat32Array()
	dh.resize(HIDDEN_SIZE)

	for _s in range(num_steps):
		for c in range(NUM_CLASSES):
			var proto: Array = PROTOTYPES[c]
			for i in range(INPUT_SIZE):
				var v := float(proto[i]) + _rng.randf_range(-0.22, 0.22)
				if _rng.randf() < 0.06:
					v = 1.0 - v
				x[i] = clampf(v, 0.0, 1.0)

			# Forward: hidden layer (tanh)
			for j in range(HIDDEN_SIZE):
				var acc := _b1[j]
				for i in range(INPUT_SIZE):
					acc += x[i] * _w1[i * HIDDEN_SIZE + j]
				h[j] = tanh(acc)

			# Forward: output logits
			var max_l := -1e9
			var best_k := 0
			for k in range(NUM_CLASSES):
				var acc := _b2[k]
				for j in range(HIDDEN_SIZE):
					acc += h[j] * _w2[j * NUM_CLASSES + k]
				logits[k] = acc
				if acc > max_l:
					max_l = acc
					best_k = k

			if best_k == c:
				correct += 1

			# Softmax
			var sum_exp := 0.0
			for k in range(NUM_CLASSES):
				var e := exp(logits[k] - max_l)
				probs[k] = e
				sum_exp += e
			var inv_sum := 1.0 / maxf(sum_exp, 1e-9)
			for k in range(NUM_CLASSES):
				probs[k] *= inv_sum

			total_loss += -log(maxf(probs[c], 1e-7))

			# Backprop: output gradients
			for k in range(NUM_CLASSES):
				var g := probs[k] - (1.0 if k == c else 0.0)
				if noise_level > 0.0:
					g += _rng.randf_range(-1.0, 1.0) * noise_level * 0.65
				dz[k] = g

			# Backprop: hidden gradients before updating W2
			for j in range(HIDDEN_SIZE):
				var sum_g := 0.0
				for k in range(NUM_CLASSES):
					sum_g += _w2[j * NUM_CLASSES + k] * dz[k]
				dh[j] = sum_g * (1.0 - h[j] * h[j])

			# Update W2, b2
			for j in range(HIDDEN_SIZE):
				for k in range(NUM_CLASSES):
					_w2[j * NUM_CLASSES + k] -= lr * h[j] * dz[k]
			for k in range(NUM_CLASSES):
				_b2[k] -= lr * dz[k]

			# Update W1, b1
			for i in range(INPUT_SIZE):
				for j in range(HIDDEN_SIZE):
					_w1[i * HIDDEN_SIZE + j] -= lr * x[i] * dh[j]
			for j in range(HIDDEN_SIZE):
				_b1[j] -= lr * dh[j]

		step_count += 1

	# Update preview snapshot
	var preview_class := step_count % NUM_CLASSES
	_last_grid = []
	var p_arr: Array = PROTOTYPES[preview_class]
	for i in range(INPUT_SIZE):
		_last_grid.append(clampf(float(p_arr[i]) + _rng.randf_range(-0.12, 0.12), 0.0, 1.0))
	var pred: Dictionary = infer(_last_grid)
	_last_predicted = pred["label"]

	var avg_loss := total_loss / float(total_samples)
	var batch_acc := float(correct) / float(total_samples)
	current_accuracy = lerpf(current_accuracy, batch_acc, 0.4)
	_record_loss(avg_loss)

	var loss_score := clampf((1.8 - avg_loss) / 1.6, 0.0, 1.0)
	smarts = clampf((current_accuracy * 0.65 + loss_score * 0.35) * 100.0, 0.0, 100.0)

	return {
		"step_count": step_count,
		"loss": current_loss,
		"accuracy": current_accuracy,
		"smarts": smarts
	}

func infer(grid_25: Variant) -> Variant:
	var x := PackedFloat32Array()
	x.resize(INPUT_SIZE)
	if grid_25 is PackedFloat32Array or grid_25 is Array:
		var n := mini(grid_25.size(), INPUT_SIZE)
		for i in range(n):
			x[i] = float(grid_25[i])

	var h := PackedFloat32Array()
	h.resize(HIDDEN_SIZE)
	for j in range(HIDDEN_SIZE):
		var acc := _b1[j]
		for i in range(INPUT_SIZE):
			acc += x[i] * _w1[i * HIDDEN_SIZE + j]
		h[j] = tanh(acc)

	var logits := PackedFloat32Array()
	logits.resize(NUM_CLASSES)
	var max_l := -1e9
	var best_k := 0
	for k in range(NUM_CLASSES):
		var acc := _b2[k]
		for j in range(HIDDEN_SIZE):
			acc += h[j] * _w2[j * NUM_CLASSES + k]
		logits[k] = acc
		if acc > max_l:
			max_l = acc
			best_k = k

	var probs: Array = []
	probs.resize(NUM_CLASSES)
	var sum_exp := 0.0
	for k in range(NUM_CLASSES):
		var e := exp(logits[k] - max_l)
		probs[k] = e
		sum_exp += e
	var inv_sum := 1.0 / maxf(sum_exp, 1e-9)
	for k in range(NUM_CLASSES):
		probs[k] = float(probs[k]) * inv_sum

	return {
		"label": CLASS_NAMES[best_k],
		"probabilities": probs,
		"class_names": CLASS_NAMES.duplicate()
	}

func get_live_preview() -> Dictionary:
	return {
		"type": "vision",
		"accuracy": current_accuracy,
		"last_grid": _last_grid.duplicate(),
		"predicted": _last_predicted
	}

func run_exam_question(q_idx: int) -> Dictionary:
	var idx := clampi(q_idx, 0, NUM_CLASSES - 1)
	var expected := CLASS_NAMES[idx]
	var res: Dictionary = infer(EXAM_PATTERNS[idx])
	var actual: String = res["label"]
	return {
		"question": "Classify noisy 5x5 '%s' pattern" % expected,
		"expected": expected,
		"actual": actual,
		"passed": actual == expected
	}

func _evaluate_exam_metrics() -> void:
	var correct := 0
	for i in range(NUM_CLASSES):
		var res: Dictionary = infer(EXAM_PATTERNS[i])
		if res["label"] == CLASS_NAMES[i]:
			correct += 1
	current_accuracy = float(correct) / float(NUM_CLASSES)
