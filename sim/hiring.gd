class_name Hiring
extends RefCounted
## How somebody comes to work here: her résumé reaches the computer, the player invites her, both sit down, and the
## answers decide. She signs a contract, or goes to work on what the player did not like and comes back better.
## What each one says and has studied is in data/resumes.json.

const PATH := "res://data/resumes.json"
const KINDS: Array[String] = ["skill", "pay"] ## What can be improved: how well she works and what she asks for.
const QUESTIONS := 3 ## Asked in each visit, out of the whole list.
const TRAVEL := 6.0 ## Seconds from the invitation to the garage door.
const STUDY := 90.0 ## Seconds away for each thing to improve.
const REST := 40.0 ## Seconds away when she was told nothing in particular.
const MIN_AGE := 18
const MAX_AGE := 24

static var _data: Dictionary = {}

var visitor := "" ## Who is on her way or in the garage for an interview.
var wait := 0.0 ## Seconds until she is at the door.
var asked: Array[int] = [] ## Questions of this visit.
var found := {} ## role -> kinds the player has found out about by asking.
var away := {} ## role -> seconds until she is back.
var learning := {} ## role -> kinds she is working on meanwhile.
var declined: Array[String] = [] ## Turned down. They can be invited again.
var fresh: Array[String] = [] ## Résumés the player has not read since they arrived or changed.


static func data() -> Dictionary:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		assert(parsed is Dictionary, PATH + " is missing or malformed")
		_data = parsed
	return _data


static func questions() -> Array:
	return data().questions


static func resume(role: String) -> Dictionary:
	return data().roles[role]


## "locked", "hired", "coming", "here", "away", "declined" or "applied".
func status(role: String, sim: GameSim) -> String:
	if role in sim.crew.hired:
		return "hired"
	if not role in sim.crew.known:
		return "locked"
	if role == visitor:
		return "here" if arrived() else "coming"
	if away.has(role):
		return "away"
	return "declined" if role in declined else "applied"


func arrived() -> bool:
	return visitor != "" and wait <= 0.0


func applied(role: String) -> void:
	if not role in fresh:
		fresh.append(role)


func tick(sim: GameSim, delta: float) -> void:
	if visitor != "" and wait > 0.0:
		wait -= delta
		if wait <= 0.0:
			sim.happened.emit("visit", {"role": visitor})
			sim.changed.emit()
	for role: String in away.keys():
		away[role] = float(away[role]) - delta
		if float(away[role]) > 0.0:
			continue
		away.erase(role)
		var better: Array = sim.crew.better.get_or_add(role, [])
		for kind: String in learning.get(role, []):
			if not kind in better:
				better.append(kind)
		learning.erase(role)
		applied(role)
		sim.happened.emit("back", {"role": role})
		sim.changed.emit()


func invite(role: String, sim: GameSim) -> String:
	match status(role, sim):
		"hired": return Lang.t("She already works here.")
		"locked": return Lang.t("She is not available yet.")
		"away": return Lang.t("She is working on what you told her. She will write to you.")
		"coming", "here": return Lang.t("She is already on her way.")
	if visitor != "":
		return Lang.t("One at a time: %s comes first.", [Crew.ROLES[visitor].name])
	declined.erase(role)
	fresh.erase(role)
	visitor = role
	wait = TRAVEL
	asked.clear()
	return ""


## Why no interview can go on right now, or "".
func blocker() -> String:
	return "" if arrived() else Lang.t("Invite somebody from the computer first.")


func left() -> int:
	return maxi(0, QUESTIONS - asked.size())


func ask(index: int, sim: GameSim) -> String:
	if blocker() != "":
		return blocker()
	if index < 0 or index >= questions().size() or index in asked:
		return Lang.t("You already asked that.")
	if left() == 0:
		return Lang.t("No questions left.")
	asked.append(index)
	var kind := doubt_at(visitor, index)
	if kind != "" and not sim.crew.has_better(visitor, kind):
		var known: Array = found.get_or_add(visitor, [])
		if not kind in known:
			known.append(kind)
	return ""


## The doubt that a question brings out: "skill", "pay" or "".
static func doubt_at(role: String, index: int) -> String:
	for kind in KINDS:
		if int(resume(role).doubts[kind].asked) == index:
			return kind
	return ""


func answer(role: String, index: int, sim: GameSim) -> String:
	var kind := doubt_at(role, index)
	if kind == "":
		return Lang.t(resume(role).answers[str(index)])
	return Lang.t(resume(role).doubts[kind].after if sim.crew.has_better(role, kind) else resume(role).doubts[kind].answer)


## What the player found out and she has not improved yet.
func doubts(role: String, sim: GameSim) -> Array[String]:
	return KINDS.filter(func(kind: String) -> bool: return kind in found.get(role, []) and not sim.crew.has_better(role, kind))


## Seconds she is away to work on `kinds`.
static func absence(kinds: Array) -> float:
	return REST if kinds.is_empty() else STUDY * kinds.size()


## "Come back another day": she works on `kinds` and her résumé changes.
func postpone(kinds: Array, sim: GameSim) -> String:
	if blocker() != "":
		return blocker()
	for kind: Variant in kinds:
		if not kind in doubts(visitor, sim):
			return Lang.t("She has not told you about that.")
	away[visitor] = absence(kinds)
	learning[visitor] = kinds.duplicate()
	_leave("later", sim)
	return ""


func turn_down(sim: GameSim) -> String:
	if blocker() != "":
		return blocker()
	declined.append(visitor)
	_leave("no", sim)
	return ""


## She has signed.
func hired() -> void:
	visitor = ""
	asked.clear()


func _leave(how: String, sim: GameSim) -> void:
	var role := visitor
	hired()
	sim.happened.emit("goodbye", {"role": role, "how": how})


func to_dict() -> Dictionary:
	return {"visitor": visitor, "asked": asked.duplicate(), "found": found.duplicate(true), "away": away.duplicate(), "learning": learning.duplicate(true), "declined": declined.duplicate(), "fresh": fresh.duplicate()}


## Whoever was visiting drives over again.
func load_dict(saved: Dictionary, crew: Crew) -> void:
	var may := func(role: Variant) -> bool: return str(role) in crew.known and not str(role) in crew.hired
	if may.call(saved.get("visitor", "")):
		visitor = str(saved.visitor)
		wait = TRAVEL
		if saved.get("asked") is Array:
			for index: Variant in saved.asked:
				if int(index) >= 0 and int(index) < questions().size() and not int(index) in asked:
					asked.append(int(index))
	for entry: Array in [[found, saved.get("found")], [learning, saved.get("learning")]]:
		if entry[1] is Dictionary:
			for role: String in entry[1]:
				if role in Crew.ORDER and entry[1][role] is Array:
					entry[0][role] = (entry[1][role] as Array).filter(func(kind: Variant) -> bool: return kind in KINDS)
	if saved.get("away") is Dictionary:
		for role: String in saved.away:
			if may.call(role) and role != visitor:
				away[role] = clampf(float(saved.away[role]), 0.1, absence(KINDS))
	for entry: Array in [[declined, saved.get("declined")], [fresh, saved.get("fresh")]]:
		if entry[1] is Array:
			for role: Variant in entry[1]:
				if may.call(role) and not str(role) in entry[0]:
					entry[0].append(str(role))
