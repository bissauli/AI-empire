class_name Inbox
extends RefCounted
## What the users write waits here to be read: some of it is rubbish. With a data curator, or with the
## checking turned off, it goes straight into the AI.

const SIZE := 8
const JUNK := 0.3 ## Share of what arrives that is rubbish.

var review := true
var lines: Array[String] = []


func add(line: String, rng: RandomNumberGenerator) -> void:
	if lines.size() >= SIZE:
		return
	if rng.randf() < JUNK:
		line = junk(line, rng)
	if not line in lines:
		lines.append(line)


static func junk(line: String, rng: RandomNumberGenerator) -> String:
	var words := Array(line.split(" ", false))
	words.shuffle()
	words.insert(0, "free%d" % rng.randi_range(100, 999))
	return TextModel.clean(" ".join(words))


## Takes line `index` into the AI being worked on. Returns "" or why not.
func accept(index: int, sim: GameSim) -> String:
	if index < 0 or index >= lines.size():
		return Lang.t("That line is gone.")
	if sim.model() == null:
		return Lang.t("Create an AI first.")
	var all: Array[String] = sim.model().sentences.duplicate()
	if not sim._add_line(all, lines[index]):
		return Lang.t("No room for more sentences. Delete some or add more RAM.")
	sim.model().gathered.append(lines[index])
	sim.model().set_sentences(all)
	sim._rating = {}
	lines.remove_at(index)
	sim.tasks.note("review", sim)
	return ""


func reject(index: int, sim: GameSim) -> String:
	if index < 0 or index >= lines.size():
		return Lang.t("That line is gone.")
	lines.remove_at(index)
	sim.tasks.note("review", sim)
	return ""


func to_dict() -> Dictionary:
	return {"review": review, "lines": lines.duplicate()}


func load_dict(data: Dictionary) -> void:
	review = bool(data.get("review", true))
	for line: Variant in data.get("lines", []) if data.get("lines") is Array else []:
		if lines.size() < SIZE and TextModel.clean(str(line)) != "":
			lines.append(TextModel.clean(str(line)))
