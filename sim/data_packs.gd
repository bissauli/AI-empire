class_name DataPacks
extends RefCounted
## Sentences the player can buy, built from the word lists in data/packs.json.
## Cheap packs come with rubbish mixed in.

const PATH := "res://data/packs.json"
const SIZE := 20
const CHEAP := {"price": 30.0, "rubbish": 6}
const PREMIUM := {"price": 90.0, "rubbish": 0}

static var _packs: Dictionary = {}


static func all() -> Dictionary:
	if _packs.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		assert(parsed is Dictionary, "data/packs.json is missing or malformed")
		_packs = parsed
	return _packs


static func price(premium: bool) -> float:
	return float((PREMIUM if premium else CHEAP).price)


static func sentences(id: String, premium: bool, rng: RandomNumberGenerator) -> Array[String]:
	var pack: Dictionary = all()[id]
	var rubbish := int((PREMIUM if premium else CHEAP).rubbish)
	var result: Array[String] = []
	while result.size() < SIZE:
		var words: Array[String] = []
		for part: String in ["who", "does", "what"]:
			words.append(str(pack[part][rng.randi_range(0, pack[part].size() - 1)]))
		var line := " ".join(words)
		if result.size() < rubbish:
			# Junk scraped with the rest: it takes room and teaches nothing that repeats.
			line = "%s x%d %s q%d" % [words[2], rng.randi_range(100, 999), words[0], rng.randi_range(100, 999)]
			line = TextModel.clean(line)
		if not line in result:
			result.append(line)
	return result
