class_name Moving
extends RefCounted
## Moving day: the truck comes, everything is carried to it in order, one gets in, and it is all left in its place in the
## new home. Hiyori drives and helps with whoever works here; the player can carry boxes too, and nobody waits for that.
## Off, moving is instantaneous. Positions are in the space of the place one is in.

const COMING := 6.0 ## Seconds until the truck is at the door.
const HANDS := 1.6 ## Seconds to pick something up or to leave it.
const SPEED := 1.35 ## Metres per second.
const APART := 0.9 ## Seconds between one helper's start and the next.
const PARTS := 6 ## In each box of the shelf.
const BOXES := 4 ## Loose things in each trip.
const COURIER := "courier"
const PLAYER := "player"
const STAGES: Array[String] = ["", "coming", "loading", "ready", "unloading"]
const RAMP := Vector3(0.45, 0.0, 4.15)
const REST := Vector3(-3.0, 0.0, 4.62) ## By the truck's front, out of the door's way. The next one stands further on.
const REST_STEP := Vector3(-0.7, 0.0, 0.0)
const REACH := 1.7 ## From the front of a rack to whoever moves it: her trolley is in between.
## Where one stands for each thing of the room, and which way it is from there.
const STANDS := {
	"pc": [Vector3(0.25, 0.0, -1.58), Vector3.FORWARD], "tools": [Vector3(0.75, 0.0, -1.58), Vector3.FORWARD],
	"router": [Vector3(2.40, 0.0, 0.08), Vector3.RIGHT], "bed": [Vector3(2.30, 0.0, -1.30), Vector3.RIGHT],
	"cooling": [Vector3(0.9, 0.0, 0.75), Vector3.RIGHT], "fan:0": [Vector3(0.95, 0.0, -1.35), Vector3(0.78, 0.0, -0.62)],
	"fan:1": [Vector3(-1.38, 0.0, -2.05), Vector3.FORWARD],
}
## In a small place what was lying about waits packed in piles beside the door, out of everybody's way.
const PILES: Array[Vector3] = [Vector3(-1.2, 0.0, 2.62), Vector3(-1.2, 0.0, 2.14)]
const SHELF_STANDS: Array[float] = [-0.9, -1.4, -0.4, -1.75]

var enabled := false ## The game turns it on. Off, buy_place and move_to take everything at once.
var stage := "" ## "", "coming" (the truck is on its way), "loading", "ready" (all in the truck) or "unloading".
var from := ""
var to := ""
## {id, kind, title, cart, done, by, parts, uids, gone}. `by` is who has it or goes for it; `gone`, that it is not in its place.
var loads: Array[Dictionary] = []
## who -> {load, clock, at, way, loaded, busy}, and the steps she still has to take: {wait} or {path}, with what happens after.
var helpers := {}
var _left := 0.0 ## Seconds until the truck is here.
var _held := {} ## Who has somebody in her way this frame.


func busy() -> bool:
	return stage != ""


## Whether a thing is not in its place now: in somebody's arms, in the truck or still to be unloaded.
func away(id: String) -> bool:
	return loads.any(func(load: Dictionary) -> bool: return load.id == id and load.gone)


## The parts that are on the shelf right now.
func shelf(sim: GameSim) -> Array[String]:
	var left: Array[String] = sim.inventory.duplicate()
	for load in loads:
		if load.kind == "shelf" and load.gone:
			for id: String in load.parts:
				left.erase(id)
	return left


## Whether a loose item is away, or already packed.
func hides(uid: int) -> bool:
	return loads.any(func(load: Dictionary) -> bool: return (load.gone or _packing()) and uid in load.uids)


func _packing() -> bool:
	return stage in ["loading", "ready"]


# --- What there is to carry ---

func _add(id: String, title: String, cart: bool = false, parts: Array[String] = [], uids: Array[int] = []) -> void:
	loads.append({"id": id, "kind": id.get_slice(":", 0), "title": title, "cart": cart, "done": false, "by": "", "parts": parts, "uids": uids, "gone": stage == "unloading"})


## Everything that moves from `from` to `to`, in the order it is carried. `items` are the loose things that come, in theirs.
func _make_loads(sim: GameSim, items: Array[Dictionary]) -> void:
	loads.clear()
	# More frames than this never left the place where they were.
	for frame in mini(sim.rack.frames, mini(Places.racks(from), Places.racks(to))):
		var inside: Array[String] = []
		for slot in Rack._slots(frame + 1).slice(frame * (1 + Rack.BAYS * (1 + Rack.CARDS))):
			if sim.rack.part_in(slot) != "":
				inside.append(sim.rack.part_in(slot))
		_add("rack:%d" % frame, Lang.t("RACK %d", [frame + 1]), true, inside)
	if sim.cooling_unit and _comes("cooling", sim):
		_add("cooling", Lang.t("COOLING"), true)
	var pc: Array[String] = []
	for slot in Rig.SLOTS:
		if sim.rig.part_in(slot) != "":
			pc.append(sim.rig.part_in(slot))
	if not pc.is_empty():
		_add("pc", Lang.t("COMPUTER"), false, pc)
	for i in sim.box_fans:
		if _comes("fan%d" % i, sim):
			_add("fan:%d" % i, Lang.t("FAN %d", [i + 1]))
	var parts: Array[String] = sim.inventory.duplicate()
	parts.sort_custom(func(a: String, b: String) -> bool: return [PartDB.category(a), a] < [PartDB.category(b), b])
	for i in ceili(parts.size() / float(PARTS)):
		_add("shelf:%d" % i, Lang.t("PARTS %d", [i + 1]), false, parts.slice(i * PARTS, (i + 1) * PARTS))
	if _comes("duster", sim) or _comes("paste", sim):
		_add("tools", Lang.t("TOOLS"))
	if _comes("router", sim):
		_add("router", Lang.t("INTERNET"))
	_add("bed", "BLUBI")
	for i in ceili(items.size() / float(BOXES)):
		var ids: Array[String] = []
		var uids: Array[int] = []
		for item in items.slice(i * BOXES, (i + 1) * BOXES):
			ids.append(item.id)
			uids.append(item.uid)
		_add("loose:%d" % i, Lang.t("BOXES %d", [i + 1]), false, ids, uids)


## A thing of the room comes along unless it was left out in the street or in another place.
func _comes(name: String, sim: GameSim) -> bool:
	return not sim.loose.moved.has(name) or (stage != "unloading" and sim.loose.at_home(sim.loose.moved[name].pos))


# --- The stages ---

## The truck is called. GameSim checks before that one can move.
func start(id: String, sim: GameSim) -> void:
	from = sim.home
	to = id
	_left = COMING
	loads.clear()
	helpers.clear()
	sim._pack_up()
	_enter("coming", sim)


func _enter(p_stage: String, sim: GameSim) -> void:
	stage = p_stage
	_held.clear()
	if stage == "loading":
		_make_loads(sim, Loose.in_order(sim.loose.items_at_home()))
		_call_helpers(sim)
	sim.happened.emit("moving", {"stage": stage})
	sim.changed.emit()


## The player gets in: everything changes place and is still in the truck.
func board(sim: GameSim) -> String:
	if stage != "ready":
		return Lang.t("There is still work to do before leaving.") if busy() else Lang.t("There is no truck here.")
	_empty_hands(sim)
	stage = "unloading"
	var laid := sim._change_home(to)
	var items: Array[Dictionary] = []
	for uid in laid:
		items.append(sim.loose.items[sim.loose.index_of(uid)])
	_make_loads(sim, items)
	_call_helpers(sim)
	sim.happened.emit("moved", {"place": to})
	_enter("unloading", sim)
	return ""


func _finish(sim: GameSim) -> void:
	_empty_hands(sim)
	stage = ""
	loads.clear()
	helpers.clear()
	sim._settled()
	sim.tasks.note("move", sim)
	sim.changed.emit()


## Moves on when nothing is left to carry in this stage.
func _check(sim: GameSim) -> void:
	if stage in ["loading", "unloading"] and loads.all(func(load: Dictionary) -> bool: return load.done):
		if stage == "loading":
			_enter("ready", sim)
		else:
			_finish(sim)


## Finishes this stage at once.
func hurry(sim: GameSim) -> String:
	match stage:
		"coming": _enter("loading", sim)
		"loading", "unloading":
			_empty_hands(sim)
			for load in loads:
				_leave(load)
			for who: String in helpers:
				_rest(who)
			_check(sim)
		"ready": return board(sim)
		_: return Lang.t("Nobody is moving.")
	return ""


func tick(sim: GameSim, delta: float) -> void:
	if stage == "coming":
		_left -= delta
		if _left > 0.0:
			return
		delta = -_left
		_enter("loading", sim)
	if stage in ["loading", "ready", "unloading"]:
		for who: String in helpers.keys():
			if who != COURIER and not who in sim.crew.hired: # She was dismissed: somebody else takes her box.
				if helpers[who].load >= 0:
					loads[helpers[who].load].by = ""
					loads[helpers[who].load].gone = stage == "unloading"
				helpers.erase(who)
			elif not _held.has(who):
				_advance(who, delta, sim)
		_check(sim)
	_held.clear()


# --- The helpers ---

func _call_helpers(sim: GameSim) -> void:
	helpers.clear()
	var names: Array[String] = [COURIER]
	for role in sim.crew.hired:
		if sim.crew.working(role, sim):
			names.append(role)
	for i in names.size():
		helpers[names[i]] = {"load": -1, "clock": 0.0, "at": REST + REST_STEP * i, "way": Vector3.BACK, "loaded": false, "busy": false,
			"rest": REST + REST_STEP * i, "out": PackedVector3Array(), "steps": [{"wait": APART * i}] as Array[Dictionary]}


## Straight to where she waits, with nothing to do.
func _rest(who: String) -> void:
	var helper: Dictionary = helpers[who]
	helper.merge({"load": -1, "clock": 0.0, "at": helper.rest, "way": Vector3.BACK, "loaded": false, "busy": false, "out": PackedVector3Array()}, true)
	helper.steps.clear()


## Somebody is in her way this frame: she waits.
func hold(who: String) -> void:
	_held[who] = true


## The view: the street is not clear yet, so the truck waits.
func delay() -> void:
	_left = COMING


## The next load for her. The courier takes the heavy ones; the others leave them for the end.
func _next(who: String) -> int:
	var second := -1
	for i in loads.size():
		var load := loads[i]
		if load.done or load.by != "":
			continue
		if load.cart == (who == COURIER):
			return i
		if second < 0:
			second = i
	return second


func _advance(who: String, delta: float, sim: GameSim) -> void:
	var helper: Dictionary = helpers[who]
	while delta > 0.0:
		if helper.steps.is_empty() and not _plan(who):
			return
		var step: Dictionary = helper.steps[0]
		var long: float = step.wait if step.has("wait") else _length(step.path) / SPEED
		helper.clock += delta
		if step.has("path"):
			_place(helper, step.path)
		if helper.clock < long:
			return
		delta = helper.clock - long
		helper.clock = 0.0
		helper.steps.pop_front()
		match str(step.get("then", "")):
			"pick":
				helper.loaded = true
				loads[helper.load].gone = true
				sim.changed.emit()
			"drop":
				helper.loaded = false
				_leave(loads[helper.load])
				helper.load = -1
				sim.changed.emit()
			"rest": _rest(who)
		if step.has("look"):
			helper.way = step.look


## Gives her something to do: a load, or the walk to where she waits. False when she is already there.
func _plan(who: String) -> bool:
	var helper: Dictionary = helpers[who]
	var index := _next(who) if stage != "ready" else -1
	var out := PackedVector3Array([helper.at])
	out.append_array(helper.out) # From inside, the way she came.
	helper.out = PackedVector3Array()
	if index < 0:
		if helper.at == helper.rest:
			return false
		out.append(helper.rest)
		helper.steps.append({"path": out, "then": "rest"})
		return true
	var load := loads[index]
	load.by = who
	helper.load = index
	helper.busy = true
	var place := to if stage == "unloading" else from
	var way := route(load.id, place, _packing())
	var back := way.duplicate()
	back.reverse()
	var look := facing(load.id, place, _packing())
	if out[-1] != RAMP:
		out.append(RAMP)
	if stage == "loading":
		out.append_array(way.slice(1))
		helper.steps.append_array([{"path": out, "look": look}, {"wait": HANDS, "then": "pick"}, {"path": back, "look": Vector3.BACK}, {"wait": HANDS, "then": "drop"}])
	else:
		helper.steps.append_array([{"path": out, "look": Vector3.BACK}, {"wait": HANDS, "then": "pick"}, {"path": way, "look": look}, {"wait": HANDS, "then": "drop"}])
		helper.out = back.slice(1)
	return true


static func _length(path: PackedVector3Array) -> float:
	var sum := 0.0
	for i in range(1, path.size()):
		sum += path[i].distance_to(path[i - 1])
	return sum


static func _place(helper: Dictionary, path: PackedVector3Array) -> void:
	var left: float = helper.clock * SPEED
	for i in range(1, path.size()):
		var long := path[i].distance_to(path[i - 1])
		if long < 0.001:
			continue
		helper.way = (path[i] - path[i - 1]) / long
		if left < long:
			helper.at = path[i - 1] + helper.way * left
			return
		left -= long
	helper.at = path[-1]


## It is where it has to be in this stage.
func _leave(load: Dictionary) -> void:
	load.done = true
	load.by = ""
	load.gone = stage == "loading"


# --- The player ---

func take(index: int, sim: GameSim) -> String:
	match stage:
		"": return Lang.t("Nobody is moving.")
		"coming": return Lang.t("The truck is not here yet.")
		"ready": return Lang.t("Everything is in the truck. Get in.")
	if index < 0 or index >= loads.size():
		return Lang.t("It is not there any more.")
	var load := loads[index]
	if load.cart:
		return Lang.t("Too heavy: leave it to Hiyori.")
	if load.done or load.by != "":
		return Lang.t("Somebody already has that one.")
	if sim.hands_full():
		return Lang.t("Your hands are full.")
	load.by = PLAYER
	load.gone = true
	sim.loose.carried = {"kind": "moving", "id": index}
	sim.changed.emit()
	return ""


## Leaves the box: in the truck when loading, in its place when unloading.
func drop(sim: GameSim) -> String:
	if sim.loose.carried.get("kind", "") != "moving":
		return Lang.t("You are not holding anything.")
	_leave(loads[int(sim.loose.carried.id)])
	sim.loose.carried = {}
	sim.changed.emit()
	_check(sim)
	return ""


func _empty_hands(sim: GameSim) -> void:
	if sim.loose.carried.get("kind", "") == "moving":
		sim.loose.carried = {}


# --- The ways ---

## Where one stands to pick a load up (`packing`) or to leave it.
static func stand(load_id: String, place: String, packing: bool = false) -> Vector3:
	var index := int(load_id.get_slice(":", 1)) if ":" in load_id else 0
	match load_id.get_slice(":", 0):
		"rack":
			var rack := Places.rack_at(place, index)
			if not Places.hall(place):
				return Vector3(-0.75, 0.0, 1.3) # The trolley turns here without touching the walls.
			return rack.origin + rack.basis.z * (0.5 + REACH)
		"shelf": return Vector3(-2.45, 0.0, SHELF_STANDS[index % SHELF_STANDS.size()])
		"loose":
			if packing and not Places.hall(place):
				return PILES[index % PILES.size()]
			var middle := Vector3.ZERO
			for i in BOXES:
				middle += Places.arrival(place, index * BOXES + i) / BOXES
			var beside := middle + Vector3(0.0, 0.0, 0.6 if Places.hall(place) else -0.6)
			beside.z = maxf(beside.z, -1.4 if not Places.hall(place) else beside.z) # Not into the bench.
			return beside
	return STANDS[load_id][0]


## Which way the load is from there.
static func facing(load_id: String, place: String, packing: bool = false) -> Vector3:
	match load_id.get_slice(":", 0):
		"rack": return -Places.rack_at(place, int(load_id.get_slice(":", 1))).basis.z
		"shelf": return Vector3.LEFT
		"loose": return Vector3.FORWARD if Places.hall(place) else Vector3.LEFT if packing else Vector3.BACK
	return STANDS[load_id][1]


## From the truck's ramp to stand(), round the furniture.
static func route(load_id: String, place: String, packing: bool = false) -> PackedVector3Array:
	var path := PackedVector3Array([RAMP, Vector3(0.2, 0.0, 3.3), Vector3(0.1, 0.0, 2.2)])
	var goal := stand(load_id, place, packing)
	if Places.hall(place):
		match load_id.get_slice(":", 0):
			"rack": path.append_array([Vector3(-2.9, 0.0, 1.7), Vector3(-9.3, 0.0, 1.7), Vector3(-9.3, 0.0, goal.z)])
			"loose": path.append_array([Vector3(-2.9, 0.0, 1.7), Vector3(-6.2, 0.0, 1.4)])
	elif load_id.begins_with("rack"):
		path = PackedVector3Array([RAMP, Vector3(0.1, 0.0, 3.3), Vector3(-0.35, 0.0, 2.3)])
	elif packing and load_id.begins_with("loose"):
		path = PackedVector3Array([RAMP, Vector3(0.0, 0.0, 3.3), Vector3(-0.5, 0.0, 2.6)])
	path.append(goal)
	return path


# --- Persistence ---

## What is in somebody's arms goes back to where it was.
func to_dict(sim: GameSim) -> Dictionary:
	if not busy():
		return {}
	return {"stage": stage, "from": from, "to": to, "left": _left, "loads": loads.map(func(load: Dictionary) -> Dictionary:
		return {"id": load.id, "done": load.done, "items": load.uids.map(func(uid: int) -> int: return sim.loose.index_of(uid))})}


## The loads are made again from the rest of the save, which has to be loaded first. If they do not match, the stage starts over.
func load_dict(data: Dictionary, sim: GameSim) -> void:
	stage = str(data.get("stage", ""))
	from = str(data.get("from", ""))
	to = str(data.get("to", ""))
	if not stage in STAGES or not from in sim.owned_places or not to in sim.owned_places or from == to or sim.home != (to if stage == "unloading" else from):
		stage = ""
	if stage == "":
		return
	_left = clampf(float(data.get("left", COMING)), 0.0, COMING)
	if stage == "coming":
		return
	var saved: Array = (data.loads as Array).filter(func(entry: Variant) -> bool: return entry is Dictionary) if data.get("loads") is Array else []
	var items := Loose.in_order(sim.loose.items_at_home())
	if stage == "unloading": # Not everything here came in the truck.
		var came: Array[Dictionary] = []
		for entry: Dictionary in saved:
			for index: Variant in entry.get("items", []) if entry.get("items") is Array else []:
				if int(index) >= 0 and int(index) < sim.loose.items.size() and sim.loose.items[int(index)] in items:
					came.append(sim.loose.items[int(index)])
		items = came
	_make_loads(sim, items)
	var ids := loads.map(func(load: Dictionary) -> String: return load.id)
	if ids == saved.map(func(entry: Dictionary) -> String: return str(entry.get("id", ""))):
		for i in loads.size():
			if bool(saved[i].get("done", false)) or stage == "ready":
				_leave(loads[i])
				loads[i].gone = stage != "unloading"
	elif stage == "ready":
		stage = "loading"
	_call_helpers(sim)
