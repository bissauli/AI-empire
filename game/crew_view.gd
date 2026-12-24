class_name CrewView
extends Node3D
## The crew in the garage. Whoever is available waits at her place; whoever is hired goes where she is needed.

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
## job -> [where to stand, what to look at, what her hands do, the point they work on]
const PLACES := {
	"bench": [Vector3(0.58, 0, -1.60), Vector3(0.36, 0, -2.14), "service", Vector3(0.40, 0.95, -2.03)],
	"dust": [Vector3(-0.42, 0, -1.60), Vector3(-0.30, 0, -2.14), "dust", Vector3(-0.30, 0.95, -2.05)],
	"breaker": [Vector3(1.82, 0, -2.35), Vector3(1.90, 0, -2.9), "breaker", Garage.LEVER_AT],
	"router": [Vector3(2.42, 0, 0.08), Vector3(3.1, 0, 0.08), "plug", Garage.ROUTER_AT + Vector3(-0.085, 0.035, 0.0)],
	"computer": [Vector3(2.3, 0, -1.25), Vector3(3.1, 0, -0.8), "write", Vector3.INF],
	"desk": [Vector3(2.45, 0, 2.4), Vector3(2.45, 0, 3.0), "tablet", Vector3.INF],
	"fan": [Vector3(-1.32, 0, -2.25), Vector3(0.05, 0, -2.14), "measure", Vector3(0.10, 0.95, -2.14)],
}
const SHELF_STAND := -2.50 ## Where the assembler stands to take a part.
const FIT_AT := [Vector3(0.22, 0, -1.58), Vector3(0.15, 0, -2.14)]
const TAKEN := 0.42 ## Share of the job after which the part is in her hands.
const SWEEP := 0.68 ## From the mess to her feet, with the broom in between.

signal talked(role: String)
signal scolded(role: String)

var workers := {} ## role -> Worker
var _garage: Garage
var _tripped := false
var _published := 0


func setup(garage: Garage) -> void:
	_garage = garage
	_tripped = garage.sim.tripped
	_published = garage.sim.published.size()
	garage.sim.happened.connect(_on_happened)


## What frightens them and what makes them happy.
func _on_happened(kind: String, data: Dictionary) -> void:
	match kind:
		"overheated": _all("startle", 1.6)
		"prank": _all("startle", 0.9)
		"stage": _all("cheer", 4.0)
		"hired":
			refresh()
			(workers[data.role] as Worker).cheer(5.0)


func _all(what: String, seconds: float) -> void:
	for worker: Worker in workers.values():
		if what == "cheer" and not worker.hired():
			continue
		worker.call(what, seconds * randf_range(0.85, 1.2))


## Whoever is not known yet is not loaded: the models only cost memory once they are needed.
func refresh() -> void:
	for role in Crew.ORDER:
		if role in _garage.sim.crew.known and not workers.has(role):
			var worker := Worker.new()
			add_child(worker)
			worker.setup(role, _garage, HOMES[role][0], HOMES[role][1])
			worker.talked.connect(func(who: String) -> void: talked.emit(who))
			worker.scolded.connect(func(who: String) -> void: scolded.emit(who))
			workers[role] = worker
	for worker: Worker in workers.values():
		worker.spot.refresh()


func spot(role: String) -> Hotspot:
	return (workers[role] as Worker).spot if workers.has(role) else null


func _process(_delta: float) -> void:
	if _garage.sim.tripped and not _tripped:
		_all("startle", 1.5)
	_tripped = _garage.sim.tripped
	if _garage.sim.published.size() > _published:
		_all("cheer", 6.0)
	_published = _garage.sim.published.size()
	for role: String in workers:
		var worker: Worker = workers[role]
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
		else:
			var place: Array = PLACES[job]
			worker.send(place[0], place[1], place[2], place[3])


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
	worker.send(FIT_AT[0], FIT_AT[1], "install", Vector3(clampf(seat.x, 0.0, 0.40), maxf(seat.y + 0.10, 0.95), clampf(seat.z, -2.14, -2.0)))
