class_name TextModel
extends AIModel
## The player's own word predictor: next word from the previous two, one softmax layer trained with SGD
## on the sentences the player writes.

const BATCH := 1 ## Words studied per step: one, so learning takes minutes.
const RATE := 0.28
## How it studies: [pace, care]. Skimming is quick, but it leaves an AI that slips and loses its users sooner.
const STYLES := {"careful": [0.6, 1.0], "normal": [1.0, 0.0], "bold": [2.0, -1.0]}
const CARE_LOYALTY := 0.35 ## Users leave up to this much slower, or faster, depending on the care it studied with.
const START := 0
const END := 1
const MAX_SENTENCE_WORDS := 20

var sentences: Array[String] = []
var users := 0.0 ## Paying users. They leave over time.
var published_score := 0.0 ## Best score this AI was ever published with.
var bought: Array[String] = [] ## Sentences that came in a data pack, not from the player or its users.
var gathered: Array[String] = [] ## Sentences its users wrote.
var style := "normal"
var care := 0.0 ## How its last studies were done, from -1 (skimmed) to 1 (careful).
var has_memory := false ## The first quality: it recalls what it was told in the chat.
var heard: Array[String] = [] ## The last things said to it.

var _words: Array[String] = ["<start>", "<end>"]
var _ids: Dictionary = {}
var _pairs: Array[Vector3i] = [] ## (two back, one back, target)
var _cursor := 0
var _w1 := PackedFloat32Array()
var _w2 := PackedFloat32Array()

static var _strip: RegEx


func _init(p_title: String = "My AI") -> void:
	title = p_title
	pace = 1.0
	rng.seed = hash(p_title)
	_resize(_words)


## Lowercase words without punctuation; accents and ñ stay.
static func clean(line: String) -> String:
	if _strip == null:
		_strip = RegEx.create_from_string("[^\\p{L}\\p{N}' ]+")
	var words := _strip.sub(line.to_lower(), " ", true).split(" ", false)
	return " ".join(words.slice(0, MAX_SENTENCE_WORDS))


static func parse(text: String) -> Array[String]:
	var result: Array[String] = []
	for line in text.split("\n"):
		var sentence := clean(line)
		if sentence != "":
			result.append(sentence)
	return result


static func word_count(lines: Array[String]) -> int:
	var seen := {}
	for line in lines:
		for word in line.split(" ", false):
			seen[word] = true
	return seen.size()


## Replaces the training data. What was learned about words that stay is kept.
func set_sentences(lines: Array[String]) -> void:
	sentences = lines.duplicate()
	var words: Array[String] = ["<start>", "<end>"]
	var seen := {}
	for sentence in sentences:
		for word in sentence.split(" ", false):
			if not seen.has(word):
				seen[word] = true
				words.append(word)
	_resize(words)


## The sentences the player did not write.
func gathered_or_bought() -> Array[String]:
	return sentences.filter(func(line: String) -> bool: return line in bought or line in gathered)


## Removes one sentence that adds nothing to the score and was not written by the player. Returns it, or "".
func drop_repeated() -> String:
	var kept := Rating.distinct(sentences)
	for i in range(sentences.size() - 1, -1, -1):
		var line := sentences[i]
		if (line in bought or line in gathered) and (not line in kept or sentences.count(line) > 1):
			var rest := sentences.duplicate()
			rest.remove_at(i)
			set_sentences(rest)
			return line
	return ""


func vocabulary() -> int:
	return _words.size() - 2


## Times the whole data has been gone through.
func epochs() -> float:
	return steps * BATCH / float(_pairs.size()) if not _pairs.is_empty() else 0.0


func _resize(words: Array[String]) -> void:
	var old_ids := _ids
	var old_size := int(sqrt(_w1.size()))
	var old1 := _w1
	var old2 := _w2
	_words = words.duplicate()
	_ids = {}
	for i in _words.size():
		_ids[_words[i]] = i
	var size := _words.size()
	_w1 = PackedFloat32Array()
	_w2 = PackedFloat32Array()
	_w1.resize(size * size)
	_w2.resize(size * size)
	for i in _w1.size():
		_w1[i] = rng.randf_range(-0.18, 0.18)
		_w2[i] = rng.randf_range(-0.12, 0.12)
	# Carry over what it knew about the words it already had.
	for row: String in _words:
		if not old_ids.has(row):
			continue
		for column: String in _words:
			if old_ids.has(column):
				var from: int = old_ids[row] * old_size + old_ids[column]
				var to: int = _ids[row] * size + _ids[column]
				_w1[to] = old1[from]
				_w2[to] = old2[from]
	_pairs = pairs_of(sentences, _ids)
	_cursor = 0
	if steps == 0:
		loss = log(size)


static func pairs_of(lines: Array[String], ids: Dictionary) -> Array[Vector3i]:
	var pairs: Array[Vector3i] = []
	for sentence in lines:
		var a := START
		var b := START
		for word in sentence.split(" ", false):
			pairs.append(Vector3i(a, b, ids[word]))
			a = b
			b = ids[word]
		pairs.append(Vector3i(a, b, END))
	return pairs


func weights() -> Array[PackedFloat32Array]:
	return [_w1, _w2]


func set_weights(values: Array[PackedFloat32Array]) -> void:
	_w1 = values[0]
	_w2 = values[1]


func _train(count: int, noise: float) -> float:
	if _pairs.is_empty():
		return loss
	var size := _words.size()
	var logits := PackedFloat32Array()
	var probs := PackedFloat32Array()
	logits.resize(size)
	probs.resize(size)
	var total := 0.0
	care = lerpf(care, float(STYLES[style][1]), minf(count * BATCH / (_pairs.size() * 3.0), 1.0))
	for _i in count * BATCH:
		var pair := _pairs[_cursor % _pairs.size()]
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


## The most likely word after `a b`, as an id.
func predict(a: int, b: int) -> int:
	var size := _words.size()
	var best := END
	var best_value := -INF
	for v in range(1, size):
		var value := _w1[b * size + v] + _w2[a * size + v]
		if value > best_value:
			best_value = value
			best = v
	return best


func _context(prompt: String) -> Vector2i:
	var a := START
	var b := START
	for word in clean(prompt).split(" ", false):
		a = b
		b = _ids.get(word, START)
	return Vector2i(a, b)


## Greedy continuation of a prompt.
func complete(prompt: String, length: int = 8) -> String:
	var at := _context(prompt)
	var out: Array[String] = []
	# A word it never read leads nowhere; it does not start a new sentence on top.
	if clean(prompt) != "" and at.y == START:
		return ""
	for _i in length:
		if _words.size() < 3:
			break
		var next := predict(at.x, at.y)
		if next == END:
			break
		out.append(_words[next])
		at = Vector2i(at.y, next)
	return " ".join(out)


## The likeliest next words: [word, probability], best first.
func top_words(prompt: String, count: int = 3) -> Array[Array]:
	var result: Array[Array] = []
	if _words.size() < 3:
		return result
	var at := _context(prompt)
	var size := _words.size()
	var logits := PackedFloat32Array()
	var probs := PackedFloat32Array()
	logits.resize(size)
	probs.resize(size)
	for v in size:
		logits[v] = _w1[at.y * size + v] + _w2[at.x * size + v]
	logits[START] = -INF
	softmax(logits, probs)
	for v in range(2, size):
		result.append([_words[v], probs[v]])
	result.sort_custom(func(x: Array, y: Array) -> bool: return x[1] > y[1])
	return result.slice(0, count)


## top_words() plus the choice of ending the sentence, shown as ".".
func next_words(prompt: String, count: int = 3) -> Array[Array]:
	var result: Array[Array] = []
	if _words.size() < 3:
		return result
	var at := _context(prompt)
	if clean(prompt) != "" and at.y == START:
		return result
	var size := _words.size()
	var logits := PackedFloat32Array()
	var probs := PackedFloat32Array()
	logits.resize(size)
	probs.resize(size)
	for v in size:
		logits[v] = _w1[at.y * size + v] + _w2[at.x * size + v]
	logits[START] = -INF
	softmax(logits, probs)
	for v in range(1, size):
		result.append(["." if v == END else _words[v], probs[v]])
	result.sort_custom(func(x: Array, y: Array) -> bool: return x[1] > y[1])
	return result.slice(0, count)


## Share of its own data this AI gets right, counted against `lines`.
func hits(lines: Array[String]) -> int:
	var total := 0
	for pair in pairs_of(lines.filter(func(line: String) -> bool: return _knows(line)), _ids):
		if predict(pair.x, pair.y) == pair.z:
			total += 1
	return total


## The word about to be studied, and what it would guess for it right now:
## {before, answer, guess}, or empty with no data.
func studying() -> Dictionary:
	if _pairs.is_empty():
		return {}
	var at := _cursor % _pairs.size()
	var first := at
	while first > 0 and not (_pairs[first].x == START and _pairs[first].y == START):
		first -= 1
	var before: Array[String] = []
	for i in range(first, at):
		before.append(_words[_pairs[i].z])
	var pair := _pairs[at]
	var guess := predict(pair.x, pair.y)
	return {"before": " ".join(before), "answer": _name_of(pair.z), "guess": _name_of(guess)}


func _name_of(id: int) -> String:
	return "." if id == END else _words[id]


## True when every word of the text is one it has read.
func knows(text: String) -> bool:
	return _knows(clean(text))


static func _lines(value: Variant) -> Array:
	return (value as Array).map(func(line: Variant) -> String: return clean(str(line))) if value is Array else []


## The end of something said to it earlier that began like this, or "" if it recalls nothing.
func recall(prompt: String) -> String:
	var start := clean(prompt)
	if start == "":
		return ""
	for i in range(heard.size() - 1, -1, -1):
		if heard[i].begins_with(start + " "):
			return heard[i].substr(start.length() + 1)
	return ""


func _knows(line: String) -> bool:
	for word in line.split(" ", false):
		if not _ids.has(word):
			return false
	return true


func preview() -> String:
	if sentences.is_empty():
		return ""
	var start := " ".join(sentences[0].split(" ", false).slice(0, 2))
	return "> %s %s" % [start, complete(start)]


func to_dict() -> Dictionary:
	var data := super.to_dict()
	data.merge({"name": title, "sentences": sentences, "words": _words, "users": users, "published_score": published_score, "bought": bought, "gathered": gathered, "style": style, "care": care, "has_memory": has_memory, "heard": heard})
	return data


func load_dict(data: Dictionary) -> bool:
	if not (data.get("sentences") is Array and data.get("words") is Array and data.words.size() >= 2):
		return false
	title = str(data.get("name", title))
	sentences.clear()
	for line: Variant in data.sentences:
		sentences.append(clean(str(line)))
	var words: Array[String] = []
	for word: Variant in data.words:
		words.append(str(word))
	for sentence in sentences:
		for word in sentence.split(" ", false):
			if not word in words:
				return false
	_resize(words)
	users = maxf(0.0, float(data.get("users", 0.0)))
	bought.assign(_lines(data.get("bought")))
	gathered.assign(_lines(data.get("gathered")))
	style = str(data.get("style", "normal")) if STYLES.has(data.get("style", "normal")) else "normal"
	care = clampf(float(data.get("care", 0.0)), -1.0, 1.0)
	heard.assign(_lines(data.get("heard")))
	has_memory = bool(data.get("has_memory", false))
	published_score = maxf(0.0, float(data.get("published_score", 0.0)))
	return super.load_dict(data)
