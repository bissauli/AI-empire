class_name BenchView
extends Node3D
## The open test bench: mirrors the rig slots and offers a hotspot per slot.

const SCALE := 2.0
## slot -> [position, hotspot size], in unscaled metres above the bench top.
const LAYOUT := {
	"mobo": [Vector3(0.0, 0.01, 0.0), Vector3(0.28, 0.02, 0.24)],
	"cpu": [Vector3(0.0, 0.05, -0.04), Vector3(0.08, 0.06, 0.08)],
	"cooler": [Vector3(0.0, 0.135, -0.04), Vector3(0.095, 0.11, 0.085)],
	"ram0": [Vector3(0.078, 0.04, -0.02), Vector3(0.024, 0.045, 0.14)],
	"ram1": [Vector3(0.11, 0.04, -0.02), Vector3(0.024, 0.045, 0.14)],
	"ssd": [Vector3(-0.055, 0.027, 0.07), Vector3(0.07, 0.016, 0.1)],
	"gpu0": [Vector3(-0.215, 0.035, 0.0), Vector3(0.12, 0.065, 0.3)],
	"gpu1": [Vector3(-0.345, 0.035, 0.0), Vector3(0.12, 0.065, 0.3)],
	"psu": [Vector3(0.245, 0.047, -0.06), Vector3(0.155, 0.095, 0.15)],
	"fan": [Vector3(0.23, 0.062, 0.11), Vector3(0.125, 0.125, 0.035)],
}
const BUTTON_AT := Vector3(0.11, 0.02, 0.17)

var sim: GameSim
var spots: Dictionary = {} ## slot -> Hotspot
var power_spot: Hotspot
var _ghosts: Dictionary = {}
var _models: Dictionary = {} ## slot -> [part id, node]
var _button: MeshInstance3D


func setup(p_sim: GameSim) -> void:
	sim = p_sim
	Build3D.box(self, Vector3(0.86, 0.004, 0.44) * SCALE, Vector3(-0.04, 0.002, 0.0) * SCALE, Color("1d2b33"))
	for slot: String in LAYOUT:
		var at: Vector3 = LAYOUT[slot][0] * SCALE
		var size: Vector3 = LAYOUT[slot][1] * SCALE
		var ghost := Build3D.box(self, size, at, Color(0.2, 0.9, 1.0, 0.28))
		_ghosts[slot] = ghost
		var spot := Hotspot.make(size, _describe.bind(slot), _use.bind(slot))
		spot.position = at
		add_child(spot)
		spots[slot] = spot
	_button = Build3D.box(self, Vector3(0.035, 0.03, 0.035) * SCALE, BUTTON_AT * SCALE, Color("c0392b"))
	power_spot = Hotspot.make(Vector3(0.05, 0.05, 0.05) * SCALE, _describe_power, func() -> String: return sim.toggle_power())
	power_spot.position = BUTTON_AT * SCALE
	add_child(power_spot)


func slot_position(slot: String) -> Vector3:
	return to_global(LAYOUT[slot][0] * SCALE)


func refresh() -> void:
	for slot: String in LAYOUT:
		var id := sim.rig.part_in(slot)
		var entry: Array = _models.get(slot, ["", null])
		if entry[0] != id:
			if entry[1] != null:
				(entry[1] as Node).queue_free()
			var node: Node3D = null
			if id != "":
				node = Build3D.part(self, id)
				node.scale = Vector3.ONE * SCALE
				node.position = LAYOUT[slot][0] * SCALE
				if slot == "mobo":
					node.rotation_degrees.z = 90.0
			_models[slot] = [id, node]
		(_ghosts[slot] as MeshInstance3D).visible = sim.held != "" and sim.rig.can_install(slot, sim.held) == ""
		(spots[slot] as Hotspot).refresh()
	_button.material_override = Build3D.material(Color("2ecc71") if sim.powered else Color("c0392b"), sim.powered)


func _describe(slot: String) -> String:
	var id := sim.rig.part_in(slot)
	if sim.held == "":
		return "Remove %s" % PartDB.display_name(id) if id != "" else ""
	# Only empty slots of the held part's kind are targets, so big boxes never block others.
	if id != "" or PartDB.category(sim.held) != Rig.slot_category(slot):
		return ""
	return "Install %s in %s" % [PartDB.display_name(sim.held), Rig.SLOT_NAMES[slot]]


func _use(slot: String) -> String:
	return sim.remove(slot) if sim.held == "" else sim.install(slot)


func _describe_power() -> String:
	return "Power off" if sim.powered else "Power on"
