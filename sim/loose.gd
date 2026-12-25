class_name Loose
extends RefCounted
## What the player leaves anywhere, in the garage or out in the street: parts, the boxes they arrive in, and the things of the room
## that were moved. An item is {uid, kind, id, open, pos, yaw, h}; `id` is "" for an empty box.

const KINDS := ["part", "box", "flat"]
## Things of the room that can be carried -> who would look for it in its old place.
const PROPS := {"duster": "", "paste": "", "router": "network", "fan0": "cooler", "fan1": "cooler", "cooling": "cooler"}
const ROOM := AABB(Vector3(-3.45, 0.0, -2.95), Vector3(6.9, 2.4, 5.9))
## Where one can walk outside, in the town's space: one block of street, shut at both ends.
const FRONT := AABB(Vector3(-34.5, 0.0, 3.25), Vector3(43.5, 2.4, 5.65))
const DOOR_AT := Vector3(-1.2, 0.0, 2.2) ## Where the courier's boxes are left, in rows towards the room.

var items: Array[Dictionary] = []
var carried := {} ## The box or prop in the hands. Parts are held in GameSim.held.
var moved := {} ## prop name -> {pos, yaw}
var _next := 1
var _home := "garage" ## The place one lives in. The world is measured from it.
var _others: Array[String] = [] ## The other places owned.


func index_of(uid: int) -> int:
	for i in items.size():
		if items[i].uid == uid:
			return i
	return -1


func add(kind: String, id: String, pos: Vector3, yaw: float, open: bool = false, h: float = 0.0) -> void:
	items.append({"uid": _next, "kind": kind, "id": id, "open": open, "pos": keep(pos), "yaw": yaw, "h": h})
	_next += 1


func deliver(ids: Array[String]) -> void:
	for id in ids:
		var spot := DOOR_AT
		for i in 24:
			spot = DOOR_AT + Vector3((i % 6) * 0.58, 0.0, -(i / 6) * 0.7)
			if not items.any(func(item: Dictionary) -> bool: return item.pos.distance_to(spot) < 0.4):
				break
		add("box", id, spot, PI) # The label looks into the room.


## Takes an item out. What was stacked on it comes down.
func remove(index: int) -> Dictionary:
	var item: Dictionary = items.pop_at(index)
	_settle(item.pos, item.h)
	return item


func _settle(base: Vector3, height: float) -> void:
	if height <= 0.0:
		return
	for other in items:
		var at: Vector3 = other.pos
		if Vector2(at.x - base.x, at.z - base.z).length() < 0.3 and absf(at.y - base.y - height) < 0.03:
			other.pos.y = base.y
			_settle(at, other.h)


func to_dict() -> Dictionary:
	var all := items.duplicate()
	if carried.get("kind", "") in KINDS: # What is in the hands is saved where it was picked up.
		all.append(carried)
	var saved: Array = all.map(func(item: Dictionary) -> Dictionary:
		return {"kind": item.kind, "id": item.id, "open": item.open, "pos": _pack(item.pos), "yaw": item.yaw, "h": item.h})
	var places := {}
	for name: String in moved:
		places[name] = {"pos": _pack(moved[name].pos), "yaw": moved[name].yaw}
	return {"items": saved, "moved": places}


func load_dict(data: Dictionary) -> void:
	for saved: Variant in data.get("items", []) if data.get("items") is Array else []:
		if not (saved is Dictionary and str(saved.get("kind", "")) in KINDS):
			continue
		var id := str(saved.get("id", ""))
		if PartDB.has(id) or (id == "" and saved.kind != "part"):
			add(saved.kind, id, keep(_unpack(saved.get("pos"))), float(saved.get("yaw", 0.0)), bool(saved.get("open", false)), float(saved.get("h", 0.0)))
	var places: Variant = data.get("moved", {})
	if places is Dictionary:
		for name: Variant in places:
			if PROPS.has(name) and places[name] is Dictionary:
				moved[name] = {"pos": keep(_unpack(places[name].get("pos"))), "yaw": float(places[name].get("yaw", 0.0))}


static func _pack(at: Vector3) -> Array:
	return [at.x, at.y, at.z]


static func _unpack(data: Variant) -> Vector3:
	if not (data is Array and data.size() == 3):
		return DOOR_AT
	return Vector3(float(data[0]), float(data[1]), float(data[2]))


func settle_in(home: String, owned: Array[String]) -> void:
	_home = home
	_others = owned.filter(func(id: String) -> bool: return id != home)


## Where one can be besides the room: the street, the hall of the place one lives in, and the other places owned, in that order.
func areas() -> Array[AABB]:
	var home_x := Places.x(_home)
	var list: Array[AABB] = [AABB(FRONT.position - Vector3(home_x, 0.0, 0.0), FRONT.size)]
	list.append_array(Places.insides(_home).slice(1))
	for id in _others:
		for box in Places.insides(id):
			# The room of a place reaches out of its door, to the street.
			var out := 0.35 if box == ROOM else 0.0
			list.append(AABB(box.position + Vector3(Places.x(id) - home_x, 0.0, 0.0), box.size + Vector3(0.0, 0.0, out)))
	return list


## What the movers have to carry: a part, or a box with something in it.
static func is_full(item: Dictionary) -> bool:
	return item.kind != "flat" and item.id != ""


## The items worth carrying among `list`, in the order they are laid out: boxes first, then parts, each kind together.
static func in_order(list: Array[Dictionary]) -> Array[Dictionary]:
	var full: Array[Dictionary] = list.filter(is_full)
	full.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var one := [a.kind, PartDB.category(a.id), a.id, a.uid]
		var other := [b.kind, PartDB.category(b.id), b.id, b.uid]
		return one < other)
	return full


func at_home(at: Vector3) -> bool:
	return Places.is_inside(_home, at)


func items_at_home() -> Array[Dictionary]:
	return items.filter(func(item: Dictionary) -> bool: return at_home(item.pos))


## Before a move, still in the old home: what is inside will come along, and what is anywhere else stays where it stands,
## `shift` away in the world of the new home. Returns the uids that come. Things of the room go back to their usual place.
func stay_put(shift: float) -> Array[int]:
	var coming: Array[int] = []
	for item in items:
		if at_home(item.pos):
			coming.append(item.uid)
		else:
			item.pos += Vector3(shift, 0.0, 0.0)
	for name: String in moved.keys():
		if at_home(moved[name].pos):
			moved.erase(name)
		else:
			moved[name].pos += Vector3(shift, 0.0, 0.0)
	return coming


## After a move: the movers recycle the empty boxes that came along and leave the rest in rows, nothing on top of anything.
## Returns the uids laid out, in order.
func tidy(coming: Array[int]) -> Array[int]:
	items = items.filter(func(item: Dictionary) -> bool: return not item.uid in coming or is_full(item))
	var there: Array[Dictionary] = items.filter(func(item: Dictionary) -> bool: return not item.uid in coming)
	var laid: Array[int] = []
	var spot := 0
	for item in in_order(items.filter(func(one: Dictionary) -> bool: return one.uid in coming)):
		for i in 40: # Past what was already standing here.
			if not there.any(func(other: Dictionary) -> bool: return other.pos.distance_to(Places.arrival(_home, spot)) < 0.4):
				break
			spot += 1
		item.pos = Places.arrival(_home, spot)
		item.yaw = Places.arrival_yaw(_home)
		laid.append(item.uid)
		spot += 1
	return laid


## `at` if it is somewhere one can be, and otherwise the nearest point of the room.
func keep(at: Vector3) -> Vector3:
	for area in areas():
		if area.grow(0.001).has_point(at):
			return at
	return at.clamp(ROOM.position, ROOM.end)
