class_name Lab
extends RefCounted
## The two other kinds of AI: one that learns the drawings the player makes, and one that learns its way
## through the maze the player builds. Both need more memory than the text AI, and pay a prize the first
## time they pass their exam.

const PRIZE := {"vision": 150.0, "maze": 400.0}
const HASTE := 5.0 ## These two learn from little data: without this the first PC would need half an hour.

var vision := VisionModel.new()
var maze := MazeModel.new()
var training := "" ## "", "vision" or "maze".
var solved: Array[String] = [] ## The exams already paid.
var _debt := 0.0


func _init() -> void:
	vision.set_data([], [])


func model(kind: String) -> AIModel:
	return vision if kind == "vision" else maze


## Why `kind` cannot study now, or "".
func blocker(kind: String, sim: GameSim) -> String:
	if not sim.powered:
		return Lang.t("The rig is off.")
	var item := model(kind)
	if sim.compute("ram") < item.required_ram:
		return Lang.t("Needs %d GB of RAM", [int(item.required_ram)])
	if kind == "vision":
		return vision.data_blocker()
	return "" if maze.solvable() else Lang.t("There is no way from the start to the goal.")


func set_training(kind: String, sim: GameSim) -> String:
	if kind != "":
		var reason := blocker(kind, sim)
		if reason != "":
			return reason
		sim.training = false
		sim.renting = false
	training = kind
	return ""


func passed(kind: String) -> int:
	return model(kind).exam().filter(func(result: Dictionary) -> bool: return result.passed).size()


func tick(sim: GameSim, delta: float) -> void:
	if training == "":
		return
	if blocker(training, sim) != "" or sim.training or sim.renting:
		training = ""
		sim.changed.emit()
		return
	var item := model(training)
	_debt += sim.speed() * item.pace * HASTE * delta
	var count := mini(int(_debt), 8)
	if count <= 0:
		return
	_debt = minf(_debt - count, 8.0)
	item.train(count, clampf((sim.temperature - GameSim.THROTTLE_AT) / 30.0, 0.0, 0.6))
	if not training in solved and item.steps % 16 < count:
		_grade(sim)


func _grade(sim: GameSim) -> void:
	var results := model(training).exam()
	if results.is_empty() or results.any(func(result: Dictionary) -> bool: return not result.passed):
		return
	solved.append(training)
	sim.money += float(PRIZE[training])
	sim.tasks.note(training, sim)
	sim.happened.emit("lab", {"kind": training, "pay": PRIZE[training]})
	sim.changed.emit()


func to_dict() -> Dictionary:
	return {
		"vision": vision.to_dict(), "labels": vision.labels.duplicate(), "examples": vision.examples.duplicate(true),
		"maze": maze.to_dict(), "rows": maze.rows.duplicate(), "solved": solved.duplicate(),
	}


func load_dict(data: Dictionary) -> void:
	if data.get("labels") is Array and data.get("examples") is Array:
		vision.set_data(data.labels, data.examples)
		if data.get("vision") is Dictionary:
			vision.load_dict(data.vision)
	if data.get("rows") is Array:
		maze.set_maze(data.rows)
		if data.get("maze") is Dictionary:
			maze.load_dict(data.maze)
	for kind: Variant in data.get("solved", []) if data.get("solved") is Array else []:
		if PRIZE.has(str(kind)):
			solved.append(str(kind))
