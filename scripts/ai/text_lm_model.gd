class_name TextLMModel
extends BaseAIModel

const CORPUS: Array[String] = [
	"neural networks learn from data",
	"gpu compute speeds up training",
	"cool the server to prevent overheating",
	"power cables plug into wall",
	"build an ai in the garage",
	"deep neural networks extract useful features",
	"training a language model takes compute",
	"fast gpu memory accelerates tensor math",
	"case fans exhaust hot air outside",
	"box fans cool the warm garage",
	"high room temperature causes thermal throttling",
	"overheating degrades model weight updates",
	"check the breaker before adding gpus",
	"heavy rigs need a 240v circuit",
	"plug the psu into the outlet",
	"more ram unlocks larger ai models",
	"storage drives hold the training dataset",
	"gradient descent minimizes cross entropy loss",
	"backpropagation updates weights after each batch",
	"lower loss means smarter text predictions",
	"early weights produce random garbled words",
	"clean data helps the model generalize",
	"multiple gpus scale up compute power",
	"airflow keeps the motherboard and cpu cool",
	"open the garage door for fresh air",
	"upgrade the power supply for surge cards",
	"watch the wattage on the circuit",
	"eval exams measure real model accuracy",
	"good grades earn higher passive income",
	"save money to lease the city loft",
	"the ai learns patterns from examples",
	"software engineers debug code every day",
	"local models run privately on your rig",
	"tensor cores crunch matrix math fast",
	"silicon chips turn electricity into intelligence",
	"small steps steadily improve the network",
	"noise in gradients slows down learning",
	"stable cooling enables peak training speed",
	"every rig starts with scrap parts",
	"smart automation builds your ai empire"
]

const EXAM_ITEMS: Array[Dictionary] = [
	{"prompt": "neural networks", "expected": "learn"},
	{"prompt": "gpu compute", "expected": "speeds"},
	{"prompt": "cool the server", "expected": "overheating"},
	{"prompt": "power cables", "expected": "wall"},
	{"prompt": "build an ai", "expected": "garage"}
]

const SAMPLE_PROMPTS: Array[String] = [
	"the ai",
	"neural networks",
	"gpu compute",
	"cool the server",
	"build an ai"
]

var _rng := RandomNumberGenerator.new()
var _vocab: Array[String] = []
var _word_to_id: Dictionary = {}
var _vocab_size: int = 0
var _bos_id: int = 0
var _eos_id: int = 1

# Pair tuples stored as flat arrays: [prev2, prev1, target]
var _pairs: Array[Vector3i] = []
var _pair_cursor: int = 0

# Weight matrices: W1[prev1 * V + v], W2[prev2 * V + v], bias[v]
var _w1: PackedFloat32Array = PackedFloat32Array()
var _w2: PackedFloat32Array = PackedFloat32Array()
var _bias: PackedFloat32Array = PackedFloat32Array()

var _logits: PackedFloat32Array = PackedFloat32Array()
var _probs: PackedFloat32Array = PackedFloat32Array()
var _preview_idx: int = 0

func _init() -> void:
	gen_id = "gen1_autocomplete"
	display_name = "Gen 1: Autocomplete LM"
	required_ram_gb = 4
	min_tf = 0.5
	max_income_per_min = 120.0
	_rng.seed = 4201
	_build_vocab_and_pairs()
	reset_weights()

func _build_vocab_and_pairs() -> void:
	_vocab = ["<BOS>", "<EOS>"]
	_word_to_id = {"<BOS>": 0, "<EOS>": 1}

	for sentence in CORPUS:
		var tokens := sentence.to_lower().split(" ", false)
		for tok in tokens:
			if not _word_to_id.has(tok):
				_word_to_id[tok] = _vocab.size()
				_vocab.append(tok)

	_vocab_size = _vocab.size()
	_pairs.clear()

	for sentence in CORPUS:
		var tokens := sentence.to_lower().split(" ", false)
		var prev2 := _bos_id
		var prev1 := _bos_id
		for tok in tokens:
			var target: int = _word_to_id[tok]
			_pairs.append(Vector3i(prev2, prev1, target))
			prev2 = prev1
			prev1 = target
		_pairs.append(Vector3i(prev2, prev1, _eos_id))

	_logits.resize(_vocab_size)
	_probs.resize(_vocab_size)

func reset_weights() -> void:
	super.reset_weights()
	var total := _vocab_size * _vocab_size
	_w1.resize(total)
	_w2.resize(total)
	_bias.resize(_vocab_size)

	for i in range(total):
		_w1[i] = _rng.randf_range(-0.18, 0.18)
		_w2[i] = _rng.randf_range(-0.12, 0.12)
	for v in range(_vocab_size):
		_bias[v] = _rng.randf_range(-0.08, 0.08)

	_pair_cursor = 0
	current_loss = _evaluate_corpus_loss()
	current_accuracy = _evaluate_corpus_accuracy()
	smarts = 0.0

func train_steps(num_steps: int, noise_level: float) -> Dictionary:
	if num_steps <= 0 or _pairs.is_empty():
		return {"step_count": step_count, "loss": current_loss, "accuracy": current_accuracy, "smarts": smarts}

	var lr := 0.28
	var batch_size := 16
	var total_loss := 0.0
	var total_correct := 0
	var total_samples := num_steps * batch_size
	var v_size := _vocab_size
	var pair_count := _pairs.size()

	for _s in range(num_steps):
		for _b in range(batch_size):
			var p: Vector3i = _pairs[_pair_cursor]
			_pair_cursor = (_pair_cursor + 1) % pair_count

			var prev2 := p.x
			var prev1 := p.y
			var target := p.z

			var row1 := prev1 * v_size
			var row2 := prev2 * v_size

			var max_l := -1e9
			var best_v := 0
			for v in range(v_size):
				var val := _w1[row1 + v] + 0.65 * _w2[row2 + v] + _bias[v]
				_logits[v] = val
				if val > max_l:
					max_l = val
					best_v = v

			if best_v == target:
				total_correct += 1

			var sum_exp := 0.0
			for v in range(v_size):
				var e := exp(_logits[v] - max_l)
				_probs[v] = e
				sum_exp += e

			var inv_sum := 1.0 / maxf(sum_exp, 1e-9)
			for v in range(v_size):
				_probs[v] *= inv_sum

			var p_target := maxf(_probs[target], 1e-7)
			total_loss += -log(p_target)

			# SGD update with optional thermal gradient noise
			for v in range(v_size):
				var grad := _probs[v]
				if v == target:
					grad -= 1.0
				if noise_level > 0.0:
					grad += _rng.randf_range(-1.0, 1.0) * noise_level * 0.45
				var delta_w := lr * grad
				_w1[row1 + v] -= delta_w
				_w2[row2 + v] -= delta_w * 0.65
				_bias[v] -= delta_w * 0.25

		step_count += 1

	var avg_loss := total_loss / float(total_samples)
	var batch_acc := float(total_correct) / float(total_samples)
	current_accuracy = lerpf(current_accuracy, batch_acc, 0.35)
	_record_loss(avg_loss)

	var loss_score := clampf((3.8 - avg_loss) / 3.1, 0.0, 1.0)
	var step_score := clampf(float(step_count) / 140.0, 0.0, 1.0)
	smarts = clampf((loss_score * 0.75 + current_accuracy * 0.25) * (0.25 + 0.75 * step_score) * 100.0, 0.0, 100.0)

	return {
		"step_count": step_count,
		"loss": current_loss,
		"accuracy": current_accuracy,
		"smarts": smarts
	}

func infer(input_data: Variant) -> Variant:
	var prompt := str(input_data).strip_edges().to_lower()
	var tokens := prompt.split(" ", false)

	var prev2 := _bos_id
	var prev1 := _bos_id
	for tok in tokens:
		prev2 = prev1
		if _word_to_id.has(tok):
			prev1 = _word_to_id[tok]
		else:
			prev1 = _bos_id

	var generated: Array[String] = []
	var max_tokens := 6
	var v_size := _vocab_size

	for _i in range(max_tokens):
		var row1 := prev1 * v_size
		var row2 := prev2 * v_size
		var best_v := 0
		var best_val := -1e9
		for v in range(v_size):
			var val := _w1[row1 + v] + 0.65 * _w2[row2 + v] + _bias[v]
			if val > best_val:
				best_val = val
				best_v = v

		if best_v == _eos_id or best_v == _bos_id:
			if generated.is_empty():
				# Avoid empty output at step 0
				best_v = 2 + (_i + prev1) % max(1, v_size - 2)
			else:
				break

		generated.append(_vocab[best_v])
		prev2 = prev1
		prev1 = best_v

	return " ".join(generated)

func get_live_preview() -> Dictionary:
	var prompt := SAMPLE_PROMPTS[_preview_idx % SAMPLE_PROMPTS.size()]
	_preview_idx += 1
	var output := str(infer(prompt))
	return {
		"type": "text",
		"sample_prompt": prompt,
		"sample_output": output,
		"step": step_count,
		"loss": current_loss
	}

func run_exam_question(q_idx: int) -> Dictionary:
	var idx := clampi(q_idx, 0, EXAM_ITEMS.size() - 1)
	var item := EXAM_ITEMS[idx]
	var prompt: String = item["prompt"]
	var expected: String = item["expected"]
	var actual := str(infer(prompt))
	var passed := actual.to_lower().contains(expected.to_lower())
	return {
		"question": "Complete: \"%s ...\"" % prompt,
		"expected": expected,
		"actual": actual,
		"passed": passed
	}

func _evaluate_corpus_loss() -> float:
	if _pairs.is_empty():
		return 4.0
	var total := 0.0
	var v_size := _vocab_size
	var sample_n := mini(40, _pairs.size())
	for i in range(sample_n):
		var p: Vector3i = _pairs[i]
		var row1 := p.y * v_size
		var row2 := p.x * v_size
		var max_l := -1e9
		for v in range(v_size):
			var val := _w1[row1 + v] + 0.65 * _w2[row2 + v] + _bias[v]
			_logits[v] = val
			if val > max_l:
				max_l = val
		var sum_exp := 0.0
		for v in range(v_size):
			sum_exp += exp(_logits[v] - max_l)
		var prob_t := exp(_logits[p.z] - max_l) / maxf(sum_exp, 1e-9)
		total += -log(maxf(prob_t, 1e-7))
	return total / float(sample_n)

func _evaluate_corpus_accuracy() -> float:
	if _pairs.is_empty():
		return 0.0
	var correct := 0
	var v_size := _vocab_size
	var sample_n := mini(40, _pairs.size())
	for i in range(sample_n):
		var p: Vector3i = _pairs[i]
		var row1 := p.y * v_size
		var row2 := p.x * v_size
		var best_v := 0
		var best_l := -1e9
		for v in range(v_size):
			var val := _w1[row1 + v] + 0.65 * _w2[row2 + v] + _bias[v]
			if val > best_l:
				best_l = val
				best_v = v
		if best_v == p.z:
			correct += 1
	return float(correct) / float(sample_n)
