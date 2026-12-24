class_name History
extends RefCounted
## How things have gone, for the graphs, and the AIs that were deleted, which can still be talked to.

const EVERY := 15.0 ## Seconds between samples.
const SAMPLES := 240 ## One hour.
const ARCHIVE := 8
const SERIES: Array[String] = ["money", "users", "score"]

var samples := {"money": [], "users": [], "score": []}
var archive: Array[Dictionary] = [] ## TextModel.to_dict() of each one.
var _wait := 0.0


func tick(sim: GameSim, delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = EVERY
	for entry: Array in [["money", sim.money], ["users", sim.users()], ["score", Bounties.best_score(sim)]]:
		var list: Array = samples[entry[0]]
		list.append(snappedf(float(entry[1]), 0.1))
		if list.size() > SAMPLES:
			list.pop_front()


func keep(model: TextModel) -> void:
	if model.sentences.is_empty():
		return
	var data := model.to_dict()
	data.users = 0.0
	archive.append(data)
	while archive.size() > ARCHIVE:
		archive.pop_front()


## The AI in the archive, ready to talk, or null.
func recall(index: int) -> TextModel:
	if index < 0 or index >= archive.size():
		return null
	var model := TextModel.new()
	return model if model.load_dict(archive[index]) else null


func to_dict() -> Dictionary:
	return {"samples": samples.duplicate(true), "archive": archive.duplicate(true)}


func load_dict(data: Dictionary) -> void:
	var saved: Variant = data.get("samples")
	if saved is Dictionary:
		for key in SERIES:
			if saved.get(key) is Array:
				samples[key] = (saved[key] as Array).slice(-SAMPLES).map(func(value: Variant) -> float: return float(value))
	for item: Variant in data.get("archive", []) if data.get("archive") is Array else []:
		var model := TextModel.new()
		if item is Dictionary and model.load_dict(item) and archive.size() < ARCHIVE:
			archive.append(item)
