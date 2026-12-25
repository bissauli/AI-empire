class_name CrewView
extends Node3D
## The crew in the garage: whoever is hired goes where she is needed and waits at her place. A candidate comes in
## through the garage door, sits down at the little table and waits for her interview; whoever is not hired leaves.

## role -> [where she waits, what she looks at]. All of it is open floor, so they walk in straight lines.
const HOMES := {
	"engineer": [Vector3(-1.95, 0, -1.45), Vector3(0.2, 0, -1.2)],
	"electrician": [Vector3(2.5, 0, -2.45), Vector3(0.5, 0, -0.5)],
	"cleaner": [Vector3(-1.75, 0, 2.55), Vector3(0, 0, 0)],
	"curator": [Vector3(2.35, 0, 0.75), Vector3(0.8, 0, -0.4)],
	"network": [Vector3(2.3, 0, 1.55), Vector3(0.4, 0, 0.2)],
	"cooler": [Vector3(-2.4, 0, 0.65), Vector3(0, 0, -0.2)],
	"support": [Vector3(2.45, 0, 2.4), Vector3(0, 0, 0)],
	"assembler": [Vector3(-2.5, 0, -2.45), Vector3(0, 0, 0)],
}
## With a hall, whoever minds the machines waits in it.
const HALL_HOMES := {
	"network": [Vector3(-9.0, 0, -8.0), Vector3(-5.0, 0, -10.0)],
	"cooler": [Vector3(-9.0, 0, -13.4), Vector3(-9.0, 0, -18.0)],
}
const DOOR: Array[Vector3] = [Vector3(0.0, 0, 3.4), Vector3(0.0, 0, 2.2)] ## From the street to the room.
const HALL_X := -9.3 ## The free way along the hall, and the point by the opening of the work zone.
const HALL_DOOR := Vector3(-2.9, 0, 1.7)
## job -> [where to stand, what to look at, what her hands do, the point they work on]
const PLACES := {
	"bench": [Vector3(0.58, 0, -1.60), Vector3(0.40, 0, -2.14), "service", Vector3(0.44, 1.02, -2.05)],
	"dust": [Vector3(-0.42, 0, -1.60), Vector3(-0.30, 0, -2.14), "dust", Vector3(-0.30, 1.03, -2.09)],
	"breaker": [Vector3(1.82, 0, -2.35), Vector3(1.90, 0, -2.9), "breaker", Garage.LEVER_AT],
	"router": [Vector3(2.42, 0, 0.08), Vector3(3.1, 0, 0.08), "plug", Garage.ROUTER_AT + Vector3(-0.085, 0.035, 0.0)],
	"computer": [Vector3(2.3, 0, -1.25), Vector3(3.1, 0, -0.8), "write", Vector3.INF],
	"desk": [Vector3(2.45, 0, 2.4), Vector3(2.45, 0, 3.0), "tablet", Vector3.INF],
	"fan": [Vector3(-1.32, 0, -2.25), Vector3(0.05, 0, -2.14), "measure", Vector3(0.10, 1.0, -2.26)],
}
const SHELF_STAND := -2.50 ## Where the assembler stands to take a part.
const FIT_AT := [Vector3(0.22, 0, -1.58), Vector3(0.15, 0, -2.14)]
const TAKEN := 0.42 ## Share of the job after which the part is in her hands.
const SWEEP := 0.68 ## From the mess to her feet, with the broom in between.

const TABLE_AT := Vector3(0, 0, 1.45) ## The little table, on the rug, between two stools.
const TABLE_ROOM := 1.35 ## Metres that the others keep from it.
const STOOL := 0.98 ## Metres from the table to the middle of each stool.
const SEAT_AT := Vector3(-STOOL + Figure.SIT_BACK, 0, 1.45) ## Where a candidate stands before sitting down.
const WAY_IN: Array[Vector3] = [Vector3(-0.35, 0, 4.35), Vector3(-0.35, 0, 3.1), Vector3(-0.72, 0, 2.35), SEAT_AT]
const WAY_OUT: Array[Vector3] = [Vector3(-0.45, 0, 2.45), Vector3(-0.35, 0, 3.1), Vector3(-0.35, 0, 4.35)]

signal talked(role: String)
signal scolded(role: String)
signal interviewed(role: String)

var workers := {} ## role -> Worker
var holding := false ## The player is still sitting with the candidate: nobody gets up yet.
var _ways := {} ## role -> points she still has to walk through, coming or going.
var _table := Node3D.new()
var _solids: Array[StaticBody3D] = []
var _garage: Garage
var _tripped := false
var _published := 0


func setup(garage: Garage) -> void:
	_garage = garage
	_tripped = garage.sim.tripped
	_published = garage.sim.published.size()
	garage.sim.happened.connect(_on_happened)
	add_child(_table)
	_table.position = TABLE_AT
	for piece: Array in [["side_table", Vector3.ZERO, Vector3(0.44, 0.52, 0.44)], ["stool", Vector3(-STOOL, 0, 0), Vector3(0.32, 0.46, 0.32)], ["stool", Vector3(STOOL, 0, 0), Vector3(0.32, 0.46, 0.32)]]:
		Garage.dressed(_table, piece[0], piece[1])
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		(shape.shape as BoxShape3D).size = piece[2]
		shape.position.y = (piece[2] as Vector3).y * 0.5
		body.position = piece[1]
		body.add_child(shape)
		_table.add_child(body)
		_solids.append(body)
	_table.visible = false
	for body in _solids:
		body.collision_layer = 0


## What frightens them and what makes them happy.
func _on_happened(kind: String, data: Dictionary) -> void:
	match kind:
		"overheated": _all("startle", 1.6)
		"prank": _all("startle", 0.9)
		"stage": _all("cheer", 4.0)
		"hired":
			refresh()
			if workers.has(data.role):
				(workers[data.role] as Worker).cheer(5.0)


func _all(what: String, seconds: float) -> void:
	for worker: Worker in workers.values():
		if what == "cheer" and not worker.hired():
			continue
		worker.call(what, seconds * randf_range(0.85, 1.2))


## The table is out while somebody is coming, here or still on the stool.
func table_out() -> bool:
	return _table.visible


## The garage door has to be open for somebody.
func door_needed() -> bool:
	if _garage.sim.moving.stage == "coming": # They go out to wait for the truck.
		return workers.values().any(func(worker: Worker) -> bool: return worker.hired())
	if workers.values().any(func(worker: Worker) -> bool: return worker.hired() and worker.position.z > 2.6):
		return true
	for role: String in _ways:
		var worker: Worker = workers.get(role)
		if worker != null and (worker.position.z > 2.2 or not role in _garage.sim.crew.hired and _garage.sim.hiring.visitor != role):
			return true
	return false


## The points between two places that keep her out of the walls: the garage door and the way round the hall.
static func way(from: Vector3, to: Vector3, hall: bool) -> Array[Vector3]:
	var a := _zone(from, hall)
	var b := _zone(to, hall)
	if a == b and a != "hall":
		return []
	var points: Array[Vector3] = []
	if a == "hall":
		if from.z < 0.4:
			points.append(Vector3(HALL_X, 0, from.z))
			points.append(Vector3(HALL_X, 0, to.z if b == "hall" else HALL_DOOR.z))
		if b != "hall":
			points.append(HALL_DOOR)
	elif a == "street":
		points.append_array(DOOR)
	if b == "street":
		points.append_array([DOOR[1], DOOR[0]])
	elif b == "hall" and a != "hall":
		points.append(HALL_DOOR)
		if to.z < 0.4:
			points.append_array([Vector3(HALL_X, 0, HALL_DOOR.z), Vector3(HALL_X, 0, to.z)])
	return points


static func _zone(at: Vector3, hall: bool) -> String:
	return "street" if at.z > 3.1 else "hall" if hall and (at.x < -3.6 or at.z < -3.1) else "room"


## Whoever has no business here is not loaded: the models only cost memory once they are needed.
func refresh() -> void:
	var hiring := _garage.sim.hiring
	for role in Crew.ORDER:
		var visits := hiring.arrived() and hiring.visitor == role
		var hired := role in _garage.sim.crew.hired
		if (hired or visits) and not workers.has(role):
			var worker := Worker.new()
			add_child(worker)
			var place: Array = HALL_HOMES[role] if Places.hall(_garage.sim.home) and HALL_HOMES.has(role) and hired else HOMES[role]
			worker.setup(role, _garage, place[0], place[1])
			worker.interviewed.connect(func(who: String) -> void: interviewed.emit(who))
			worker.talked.connect(func(who: String) -> void: talked.emit(who))
			worker.scolded.connect(func(who: String) -> void: scolded.emit(who))
			workers[role] = worker
			if visits:
				worker.position = WAY_IN[0]
				worker.rotation.y = 0.0
				_ways[role] = WAY_IN.slice(1)
			_garage.update_door()
		if not workers.has(role):
			continue
		(workers[role] as Worker).visiting = not hired
		if visits and (workers[role] as Worker).has_meta("leaving"):
			_ways[role] = WAY_IN.slice(2) # She was on her way out.
	for worker: Worker in workers.values():
		worker.spot.refresh()


func spot(role: String) -> Hotspot:
	return (workers[role] as Worker).spot if workers.has(role) else null


func _process(delta: float) -> void:
	if _garage.sim.tripped and not _tripped:
		_all("startle", 1.5)
	_tripped = _garage.sim.tripped
	if _garage.sim.published.size() > _published:
		_all("cheer", 6.0)
	_published = _garage.sim.published.size()
	_set_table()
	var moving := _garage.moving as MovingView
	if moving != null:
		moving.lead(delta)
	for role: String in workers.keys():
		var worker: Worker = workers[role]
		if not role in _garage.sim.crew.hired:
			_visit(role, worker, delta)
			continue
		if worker._figure.sitting and not holding:
			worker.sit(false)
		if worker.visiting or worker._figure.sat > 0.0:
			continue
		_ways.erase(role)
		if moving != null and moving.leads(role):
			worker.carry("")
			continue
		var job := _garage.sim.crew.job(role, _garage.sim)
		if not job.begins_with("install:"):
			worker.carry("")
		if job == "":
			worker.send(Vector3.INF, Vector3.INF)
		elif job.begins_with("mess:"):
			var at := Garage.MESS_AT[int(job.get_slice(":", 1))]
			worker.send(at + (worker.home - at).normalized() * SWEEP, at, "sweep")
		elif job.begins_with("install:"):
			_assemble(worker, job.get_slice(":", 1), job.get_slice(":", 2))
		elif not PLACES.has(job): # A job that is not shown yet: she stays where she is.
			worker.send(worker.position, worker.position - worker.global_basis.z)
		else:
			var place: Array = PLACES[job]
			worker.send(place[0], place[1], place[2], place[3])


## A candidate, on her way in, on the stool or on her way out.
func _visit(role: String, worker: Worker, delta: float) -> void:
	worker.carry("")
	var stays := _garage.sim.hiring.visitor == role
	if not stays and holding and worker._figure.sitting:
		return
	if not stays and (worker._figure.sitting or not worker.has_meta("leaving")):
		worker.set_meta("leaving", true)
		worker.sit(false)
		_ways[role] = WAY_OUT.duplicate()
		_garage.update_door()
	elif stays:
		worker.remove_meta("leaving")
	var way: Array = _ways.get(role, [])
	if way.is_empty():
		if stays:
			worker.send(SEAT_AT, worker.position + Vector3.RIGHT) # Square to the table, wherever she stopped.
			if worker._figure.sitting:
				worker.position = worker.position.move_toward(SEAT_AT, delta * 0.12)
			elif worker.at_work() and absf(angle_difference(worker.rotation.y, -PI * 0.5)) < 0.06:
				worker.sit(true)
		else:
			_ways.erase(role)
			workers.erase(role)
			worker.queue_free()
			_garage.update_door()
		return
	worker.send(way[0], way[mini(1, way.size() - 1)] if way.size() > 1 else (way[0] as Vector3) + (TABLE_AT - (way[0] as Vector3)) * (1.0 if stays else -1.0))
	if Worker._flat((way[0] as Vector3) - worker.position).length() < 0.16:
		way.pop_front()
		if way.is_empty() and stays:
			_ways.erase(role)


## Brings the table and the stools out, and puts them away. They only stop the player once there is room for them.
func _set_table() -> void:
	var seen := _garage.sim.hiring.visitor != "" or holding or workers.values().any(func(worker: Worker) -> bool: return worker._figure.sat > 0.0)
	if seen != _table.visible:
		_table.visible = seen
		if seen:
			_table.scale = Vector3.ONE * 0.9
			_table.create_tween().tween_property(_table, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var camera := get_viewport().get_camera_3d()
	for body in _solids:
		if not seen:
			body.collision_layer = 0
		elif body.collision_layer == 0 and camera != null and Worker._flat(camera.global_position - body.global_position).length() > 0.75:
			body.collision_layer = 1


## From the shelf to the bench with the real part in her arms.
func _assemble(worker: Worker, slot: String, id: String) -> void:
	var spot: Hotspot = _garage.shelf_spots.get(id)
	if _garage.sim.crew.progress(worker.role) < TAKEN and spot != null:
		var at := spot.global_position
		worker.carry("")
		worker.send(Vector3(SHELF_STAND, 0, at.z), Vector3(-3.2, 0, at.z), "take", Vector3(minf(at.x, -2.98), clampf(at.y, 0.95, 1.45), at.z))
		return
	worker.carry(id)
	if spot != null and _garage.sim.inventory.count(id) == 1:
		(spot.get_parent() as Node3D).visible = false # It is in her hands.
	var seat := _garage.bench.to_global(_garage.bench.seat(slot, id).origin)
	worker.send(FIT_AT[0], FIT_AT[1], "install", Vector3(clampf(seat.x, 0.0, 0.40), clampf(seat.y + 0.12, 0.98, 1.40), clampf(seat.z, -2.14, -2.0)))
