class_name Loose
extends RefCounted
## What the player leaves anywhere, in the garage or out in the street: parts, the boxes they arrive in, and the things of the room
## that were moved. An item is {uid, kind, id, open, pos, yaw, h}; `id` is "" for an empty box.

const KINDS := ["part", "box", "flat"]
## Things of the room that can be carried -> who would look for it in its old place.
const PROPS := {"duster": "", "paste": "", "router": "network", "fan0": "cooler", "fan1": "cooler", "cooling": "cooler"}
const ROOM := AABB(Vector3(-3.45, 0.0, -2.95), Vector3(6.9, 2.4, 5.9))
## Where one can walk outside: in front of the garage, up to the fence, and the street that goes up between the houses.
const FRONT := AABB(Vector3(-16.0, 0.0, 3.25), Vector3(32.0, 2.4, 5.65))
const SIDE_STREET := AABB(Vector3(1.55, 0.0, 8.9), Vector3(3.3, 2.4, 27.1))
const DOOR_AT := Vector3(-1.2, 0.0, 2.2) ## Where the courier's boxes are left, in rows towards the room.

var items: Array[Dictionary] = []
var carried := {} ## The box or prop in the hands. Parts are held in GameSim.held.
var moved := {} ## prop name -> {pos, yaw}
var _next := 1
var _home_x := 0.0 ## Where the place one lives in stands in the town. The world is measured from it.
var _others: Array[float] = [] ## The other places owned, in the world's x.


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
			spot = DOOR_AT + Vector3((i % 6) * 0.55, 0.0, -(i / 6) * 0.55)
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
	_home_x = Places.x(home)
	_others.clear()
	for id in owned:
		if id != home:
			_others.append(Places.x(id) - _home_x)


## Where one can be besides the room: the front, the side street and the other places owned, in that order.
func areas() -> Array[AABB]:
	var list: Array[AABB] = [
		AABB(FRONT.position - Vector3(_home_x, 0.0, 0.0), FRONT.size),
		AABB(SIDE_STREET.position - Vector3(_home_x, 0.0, 0.0), SIDE_STREET.size),
	]
	for x in _others:
		list.append(AABB(Vector3(x - 3.45, 0.0, -2.95), Vector3(6.9, 2.4, 6.25)))
	return list


## After a move: what was in the room came along, and what was anywhere else stays where it stood.
func stay_put(shift: float) -> void:
	var things: Array = items + moved.values()
	if carried.has("pos"):
		things.append(carried)
	for thing: Dictionary in things:
		if not ROOM.grow(0.001).has_point(thing.pos):
			thing.pos += Vector3(shift, 0.0, 0.0)


## `at` if it is somewhere one can be, and otherwise the nearest point of the room.
func keep(at: Vector3) -> Vector3:
	for area in areas():
		if area.grow(0.001).has_point(at):
			return at
	return at.clamp(ROOM.position, ROOM.end)
