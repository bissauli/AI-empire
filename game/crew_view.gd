class_name CrewView
extends Node3D
## The crew in the garage. Whoever is available waits at her place; whoever is hired goes where she is needed.

## role -> [where she waits, what she looks at]. All of it is open floor, so they walk in straight lines.
const HOMES := {
	"engineer": [Vector3(-1.75, 0, -2.2), Vector3(0.2, 0, -1.2)],
	"electrician": [Vector3(2.5, 0, -2.45), Vector3(0.5, 0, -0.5)],
	"cleaner": [Vector3(-1.75, 0, 2.55), Vector3(0, 0, 0)],
	"curator": [Vector3(2.35, 0, 0.75), Vector3(0.8, 0, -0.4)],
	"network": [Vector3(2.3, 0, 1.6), Vector3(0.4, 0, 0.2)],
}
## job -> [where to stand, what to work on]
const PLACES := {
	"bench": [Vector3(0.62, 0, -1.62), Vector3(0.4, 0, -2.2)], "breaker": [Vector3(1.85, 0, -2.4), Vector3(1.75, 0, -2.9)],
	"router": [Vector3(2.3, 0, 0.3), Vector3(3.1, 0, 0.18)], "computer": [Vector3(2.3, 0, -1.25), Vector3(3.1, 0, -0.8)],
}
const SWEEP_AT := [Vector3(-0.7, 0, -1.62), Vector3(-0.5, 0, -2.2)] ## The cleaner's side of the bench.

signal talked(role: String)

var workers := {} ## role -> Worker
var _garage: Garage


func setup(garage: Garage) -> void:
	_garage = garage


## Whoever is not known yet is not loaded: the models only cost memory once they are needed.
func refresh() -> void:
	for role in Crew.ORDER:
		if role in _garage.sim.crew.known and not workers.has(role):
			var worker := Worker.new()
			add_child(worker)
			worker.setup(role, _garage, HOMES[role][0], HOMES[role][1])
			worker.talked.connect(func(who: String) -> void: talked.emit(who))
			workers[role] = worker
	for worker: Worker in workers.values():
		worker.spot.refresh()


func spot(role: String) -> Hotspot:
	return (workers[role] as Worker).spot if workers.has(role) else null


func _process(_delta: float) -> void:
	for role: String in workers:
		var worker: Worker = workers[role]
		var job := _garage.sim.crew.job(role, _garage.sim)
		if job == "":
			worker.send(Vector3.INF, Vector3.INF)
		elif job.begins_with("mess:"):
			var at := Garage.MESS_AT[int(job.get_slice(":", 1))]
			worker.send(at + (worker.home - at).normalized() * 0.42, at)
		elif role == "cleaner" and job == "bench":
			worker.send(SWEEP_AT[0], SWEEP_AT[1])
		else:
			worker.send(PLACES[job][0], PLACES[job][1])
