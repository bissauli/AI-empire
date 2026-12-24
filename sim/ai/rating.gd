class_name Rating
extends RefCounted
## What a text AI is worth. The data is judged by predicting sentences it was not counted on,
## then scaled by how much of it the AI has actually learned.
## score = distinct words guessed right × accuracy × learned × originality + qualities
## Bought sentences count for half, so writing your own pays.

const MIN_SENTENCES := 5
const FOLDS := 5
const SIMILAR := 0.6 ## Share of common words that makes two sentences the same pattern.
const FAMILY := 3 ## Sentences of one pattern that count.
const MEMORY_BONUS := 2.0
const LEVELS: Array[float] = [3.0, 8.0, 16.0, 30.0, 50.0] ## Score needed for level 2, 3...


static func similar(a: String, b: String, threshold: float = SIMILAR) -> bool:
	var first := {}
	for word in a.split(" ", false):
		first[word] = true
	var second := {}
	for word in b.split(" ", false):
		second[word] = true
	var common := 0
	for word: String in first:
		if second.has(word):
			common += 1
	return common >= threshold * (first.size() + second.size() - common)


## The sentences that count: no repeats, and only a few of each pattern.
static func distinct(lines: Array[String]) -> Array[String]:
	var kept: Array[String] = []
	var heads: Array[String] = []
	var sizes: Array[int] = []
	for line in lines:
		if line in kept:
			continue
		var family := -1
		for i in heads.size():
			if similar(line, heads[i]):
				family = i
				break
		if family < 0:
			heads.append(line)
			sizes.append(1)
		elif sizes[family] < FAMILY:
			sizes[family] += 1
		else:
			continue
		kept.append(line)
	return kept


static func level(score: float) -> int:
	return 1 + LEVELS.filter(func(needed: float) -> bool: return score >= needed).size()


## What the data alone is worth, before any training.
## Returns {"potential", "accuracy", "words", "counted", "ignored"}.
static func assess(lines: Array[String]) -> Dictionary:
	var kept := distinct(lines)
	var ignored: Array[String] = lines.duplicate()
	for line in kept:
		ignored.erase(line)
	var result := {"potential": 0.0, "accuracy": 0.0, "words": 0, "counted": kept.size(), "ignored": ignored}
	if kept.size() < MIN_SENTENCES:
		return result
	var ids := {"<start>": TextModel.START, "<end>": TextModel.END}
	for line in kept:
		for word in line.split(" ", false):
			if not ids.has(word):
				ids[word] = ids.size()

	var order := range(kept.size())
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in range(order.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap: int = order[i]
		order[i] = order[j]
		order[j] = swap

	# Two words that only ever appear together are nearly one word, so they never count
	# for more than the guesses where there was a real choice.
	var after := {}
	var before := {}
	for pair in TextModel.pairs_of(kept, ids):
		after.get_or_add(pair.y, {})[pair.z] = true
		before.get_or_add(pair.z, {})[pair.y] = true

	var total := [0, 0] ## [real choices, fixed pairs]
	var right := [0, 0]
	var guessed: Array[Dictionary] = [{}, {}]
	for fold in FOLDS:
		var seen: Array[String] = []
		var held: Array[String] = []
		for i in order.size():
			(held if i % FOLDS == fold else seen).append(kept[order[i]])
		var counts := _count(TextModel.pairs_of(seen, ids))
		for pair in TextModel.pairs_of(held, ids):
			# The opening word has no context, and ending a sentence is no feat.
			if pair.y == TextModel.START or pair.z == TextModel.END:
				continue
			var kind := 1 if after[pair.y].size() == 1 and before[pair.z].size() == 1 else 0
			total[kind] += 1
			if _guess(counts, pair.x, pair.y) == pair.z:
				right[kind] += 1
				guessed[kind][pair.z] = true

	var share := minf(1.0, total[0] / float(maxi(total[1], 1)))
	result.accuracy = (right[0] + right[1] * share) / float(maxf(total[0] + total[1] * share, 1.0))
	result.words = guessed[0].size() + mini(guessed[1].size(), guessed[0].size())
	result.potential = float(result.words) * float(result.accuracy)
	return result


## How much of what there is to learn in its counted sentences the AI has learned, 0 to 1.
static func learned(model: TextModel) -> float:
	var kept := distinct(model.sentences)
	if kept.is_empty():
		return 0.0
	var ids := {"<start>": TextModel.START, "<end>": TextModel.END}
	for line in kept:
		for word in line.split(" ", false):
			if not ids.has(word):
				ids[word] = ids.size()
	var all := TextModel.pairs_of(kept, ids)
	var counts := _count(all)
	var possible := all.filter(func(pair: Vector3i) -> bool: return _guess(counts, pair.x, pair.y) == pair.z).size()
	return clampf(model.hits(kept) / float(maxi(possible, 1)), 0.0, 1.0)


## Share of the sentences that count which were not bought, 0 to 1.
static func own_share(model: TextModel) -> float:
	var kept := distinct(model.sentences)
	if kept.is_empty():
		return 0.0
	return kept.filter(func(line: String) -> bool: return not line in model.bought).size() / float(kept.size())


## The score from the data's potential and how much of it was learned.
static func total(model: TextModel, potential: float, p_learned: float) -> float:
	var score := potential * p_learned * (0.5 + 0.5 * own_share(model))
	if model.has_memory and score > 0.0:
		score += MEMORY_BONUS
	return snappedf(score, 0.1)


## assess() of the AI's data, plus "score", "level", "learned" and "own".
static func rate(model: TextModel) -> Dictionary:
	var result := assess(model.sentences)
	result.learned = learned(model)
	result.own = own_share(model)
	result.score = total(model, result.potential, result.learned)
	result.level = level(result.score)
	return result


## [one word back -> {next: times}, two words back -> {next: times}]
static func _count(pairs: Array[Vector3i]) -> Array[Dictionary]:
	var near := {}
	var far := {}
	for pair in pairs:
		for entry: Array in [[near, pair.y], [far, pair.x]]:
			var table: Dictionary = entry[0]
			if not table.has(entry[1]):
				table[entry[1]] = {}
			table[entry[1]][pair.z] = int(table[entry[1]].get(pair.z, 0)) + 1
	return [near, far]


static func _guess(counts: Array[Dictionary], a: int, b: int) -> int:
	var odds := {}
	for table: Dictionary in [counts[0].get(b, {}), counts[1].get(a, {})]:
		var sum := 0
		for times: int in table.values():
			sum += times
		for word: int in table:
			odds[word] = float(odds.get(word, 0.0)) + table[word] / float(sum)
	var best := -1
	var best_odds := 0.0
	for word: int in odds:
		if odds[word] > best_odds:
			best = word
			best_odds = odds[word]
	return best
