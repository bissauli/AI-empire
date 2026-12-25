class_name Places
extends RefCounted
## The places one can own on the street. All have the garage's room; they differ in their wiring, their air and how many
## racks fit. The warehouse has a hall behind and beside that room. Positions are in the place's own space.
## `x` is where each stands in the town, `circuit` the breaker's watts as bought and rewired, `wire` what rewiring costs,
## `air` how fast the room loses heat by itself. build_street.py puts their walls at the same `x`.

const LIST := {
	"garage": {"name": "The garage", "x": 0.0, "price": 0.0, "circuit": [650.0, 2400.0], "wire": 500.0, "air": 1.0, "racks": 1, "hall": false},
	"workshop": {"name": "The brick workshop", "x": -11.0, "price": 6000.0, "circuit": [4800.0, 9600.0], "wire": 500.0, "air": 1.5, "racks": 1, "hall": false},
	"warehouse": {"name": "The warehouse", "x": -20.0, "price": 45000.0, "circuit": [15000.0, 40000.0], "wire": 6000.0, "air": 2.5, "racks": 16, "hall": true},
}
const HALL := AABB(Vector3(-12.3, 0.0, -18.9), Vector3(15.7, 2.4, 15.6)) ## Behind the work zone.
const HALL_SIDE := AABB(Vector3(-12.3, 0.0, -3.3), Vector3(8.5, 2.4, 6.2)) ## Beside it.
const RACK_AT := Vector3(-3.02, 0.0, 1.9) ## The only one of a place without a hall, against the wall.
const RACK_ROW := 8
## Where each fitting stands, in the order they fill: [position, yaw in degrees].
const FITTING_AT := {
	"wall_ac": [[Vector3(3.5, 3.0, -9.0), -90.0], [Vector3(-12.4, 3.0, -10.0), 90.0], [Vector3(3.5, 3.0, -12.0), -90.0],
		[Vector3(-12.4, 3.0, -6.5), 90.0], [Vector3(3.5, 3.0, -6.0), -90.0], [Vector3(-12.4, 3.0, -13.5), 90.0]],
	"crac": [[Vector3(-7.4, 0.0, -18.45), 0.0], [Vector3(-5.0, 0.0, -18.45), 0.0], [Vector3(-9.8, 0.0, -18.45), 0.0], [Vector3(-2.6, 0.0, -18.45), 0.0]],
	"battery": [[Vector3(-11.9, 0.0, -15.6), 90.0], [Vector3(-11.9, 0.0, -17.2), 90.0]],
	"generator": [[Vector3(1.6, 0.0, -16.6), 0.0]],
	"aisle": [[Vector3(-4.45, 0.0, -10.0), 0.0]],
}


static func x(id: String) -> float:
	return float(LIST[id].x)


static func hall(id: String) -> bool:
	return bool(LIST[id].hall)


static func racks(id: String) -> int:
	return int(LIST[id].racks)


## Where a rack stands; its front is its +Z. In the hall, two rows that face each other over the cold aisle.
static func rack_at(id: String, frame: int) -> Transform3D:
	if not hall(id):
		return _stand(RACK_AT, 90.0)
	var second := frame >= RACK_ROW
	return _stand(Vector3(-7.25 + 0.8 * (frame % RACK_ROW), 0.0, -8.4 if second else -11.6), 180.0 if second else 0.0)


static func fitting_at(id: String, index: int) -> Transform3D:
	var spot: Array = FITTING_AT[id][index]
	return _stand(spot[0], spot[1])


static func _stand(at: Vector3, yaw_deg: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(yaw_deg)), at)


## The floor one can stand on, the room first.
static func insides(id: String) -> Array[AABB]:
	var list: Array[AABB] = [Loose.ROOM]
	if hall(id):
		list.append_array([HALL, HALL_SIDE])
	return list


static func is_inside(id: String, at: Vector3) -> bool:
	return insides(id).any(func(box: AABB) -> bool: return box.grow(0.001).has_point(at))


## Where the movers leave box number `index`, in tidy rows. In the hall the back row fills first, four boxes a trip.
static func arrival(id: String, index: int) -> Vector3:
	if hall(id):
		var again := index / 40 # Past the marked floor they go in the gaps.
		var spot := index % 40
		return Vector3(-4.22 - 0.56 * (spot % 8) - 0.05 * again, 0.0, -2.55 + 0.7 * (spot / 8) + 0.12 * (again % 3))
	var turn := index / 36
	var place := index % 36
	return Loose.DOOR_AT + Vector3((place % 6) * 0.58 + 0.05 * turn, 0.0, -(place / 6) * 0.7 - 0.12 * (turn % 3))


## The turn that makes a box left there show its label to the room.
static func arrival_yaw(id: String) -> float:
	return 0.0 if hall(id) else PI
