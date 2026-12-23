class_name BenchView
extends Node3D
## The open test bench: mirrors the rig slots and offers a hotspot per slot.

const BOARD := Vector3(0.13, 0.022, 0.0)
## slot -> seat, in metres above the bench top. The board seats repeat the
## SLOT_* markers in the motherboard models (tests compare them).
const LAYOUT := {
	"mobo": BOARD,
	"cpu": BOARD + Vector3(0.0775, 0.0056, -0.027),
	"cooler": BOARD + Vector3(0.0775, 0.0101, -0.027),
	"ram0": BOARD + Vector3(0.0775, 0.0046, 0.042),
	"ram1": BOARD + Vector3(0.0775, 0.0046, 0.062),
	"gpu0": BOARD + Vector3(-0.0325, 0.0046, -0.0325),
	"gpu1": BOARD + Vector3(-0.1135, 0.0046, -0.0325),
	"ssd": Vector3(-0.27, 0.014, 0.106),
	"psu": Vector3(-0.262, 0.012, -0.072),
	"fan": Vector3(0.33, 0.012, -0.015),
}
const M2 := BOARD + Vector3(-0.008, 0.0016, -0.033) ## Seat of drives that plug into the board.
const YAW := {"ssd": -90.0, "fan": -90.0}
const DROP := 0.28 ## Seconds a part takes to slide into its seat.
const GHOST := Color(0.2, 0.9, 1.0, 0.2)
const GHOST_AIMED := Color(0.35, 1.0, 0.45, 0.38)
const BUTTON_AT := Vector3(-0.132, 0.03, 0.138)
const MIN_TARGET := 0.01 ## Smallest hotspot edge, so thin parts stay easy to aim at.

var sim: GameSim
var spots: Dictionary = {} ## slot -> Hotspot
var power_spot: Hotspot
var cables := Cables.new()
var outlet := Transform3D.IDENTITY
var _ghosts: Dictionary = {} ## slot -> node
var _ghost_id := ""
var _models: Dictionary = {} ## slot -> [part id, node]
var _bench: Node3D
var _rotors: Array[Node3D] = []
var _shown := false ## Parts present when the scene opens appear in place, without animation.


func setup(p_sim: GameSim) -> void:
	sim = p_sim
	_bench = Build3D.model(self, "res://assets/models/prop_test_bench.glb", Vector3.ZERO)
	for slot: String in LAYOUT:
		var spot := Hotspot.make(Vector3.ONE * MIN_TARGET, _describe.bind(slot), _use.bind(slot))
		spot.position = LAYOUT[slot]
		spot.visual = part_node.bind(slot)
		add_child(spot)
		spots[slot] = spot
	power_spot = Hotspot.make(Vector3(0.045, 0.03, 0.045), _describe_power, func() -> String: return sim.toggle_power())
	power_spot.position = BUTTON_AT
	add_child(power_spot)
	add_child(cables)


func _process(delta: float) -> void:
	if sim.powered:
		Build3D.spin(_rotors, delta)
	for slot: String in _ghosts:
		Build3D.paint(_ghosts[slot], Build3D.material(GHOST_AIMED if (spots[slot] as Hotspot).hovered else GHOST))


## The installed part's node, or null.
func part_node(slot: String) -> Node3D:
	return _models.get(slot, ["", null])[1]


## Where the part in `slot` (or `id`) sits, in bench space.
func seat(slot: String, id: String = "") -> Vector3:
	return M2 if PartDB.text(id if id != "" else sim.rig.part_in(slot), "seat") == "m2" else LAYOUT[slot]


func refresh(p_outlet: Transform3D) -> void:
	outlet = p_outlet
	var added: Array[String] = []
	for slot: String in LAYOUT:
		var id := sim.rig.part_in(slot)
		var entry: Array = _models.get(slot, ["", null])
		if entry[0] != id:
			if entry[1] != null:
				(entry[1] as Node).free()
			var node: Node3D = null
			if id != "":
				node = Build3D.part(self, id)
				added.append(slot)
			_models[slot] = [id, node]
		# Also ends any landing animation, so cables measure the final position.
		if part_node(slot) != null:
			_seat(part_node(slot), slot, id)
	_rotors.clear()
	for slot: String in LAYOUT:
		if part_node(slot) != null:
			_rotors.append_array(Build3D.rotors(part_node(slot)))
			Build3D.set_lit(part_node(slot), sim.powered)
	_refresh_ghosts()
	for slot: String in LAYOUT:
		_fit_spot(slot)
	Build3D.set_lit(_bench, sim.powered, Color("ff3b24"))
	cables.refresh(self, outlet, _shown)
	if _shown:
		for slot in added:
			_drop_in(slot)
	_shown = true


func _seat(node: Node3D, slot: String, id: String) -> void:
	node.position = seat(slot, id)
	node.rotation_degrees.y = 0.0 if node.position == M2 else YAW.get(slot, 0.0)


## The part comes down into its seat; the sound lands with it.
func _drop_in(slot: String) -> void:
	var node := part_node(slot)
	var home := node.position
	node.position = home + Vector3(0, 0.05 if slot in ["cpu", "ssd"] else 0.11, 0)
	var tween := node.create_tween()
	tween.tween_property(node, "position", home, DROP).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tween.tween_callback(Sfx.play.bind("seat"))


## Shows the held part as a hologram in every slot that would take it.
func _refresh_ghosts() -> void:
	if _ghost_id != sim.held:
		for node: Node3D in _ghosts.values():
			node.free()
		_ghosts.clear()
		_ghost_id = sim.held
		if sim.held != "":
			for slot: String in LAYOUT:
				if Rig.slot_category(slot) == PartDB.category(sim.held):
					var ghost := Build3D.part(self, sim.held)
					_seat(ghost, slot, sim.held)
					_ghosts[slot] = ghost
	for slot: String in _ghosts:
		(_ghosts[slot] as Node3D).visible = sim.rig.part_in(slot) == "" and sim.install_blocker(slot) == ""


## Hugs the part that is in the slot, or the one that could go there.
func _fit_spot(slot: String) -> void:
	var spot: Hotspot = spots[slot]
	var node := part_node(slot)
	if node == null:
		node = _ghosts.get(slot)
	if node != null:
		var box := Build3D.bounds(node)
		var size := box.size.max(Vector3.ONE * MIN_TARGET)
		if slot == "mobo":
			size.y = 0.02
			box.position.y = -0.004
			box.size.y = 0.02
		spot.position = node.position if part_node(slot) == null else seat(slot)
		spot.rotation_degrees.y = node.rotation_degrees.y
		spot.fit(size, box.get_center())
	spot.refresh()


func _describe(slot: String) -> String:
	var id := sim.rig.part_in(slot)
	if sim.held == "":
		if id == "":
			return ""
		var stuck := "Turn the rig off first." if sim.powered else sim.rig.can_remove(slot)
		return "Remove %s" % PartDB.display_name(id) if stuck == "" else "!%s: %s" % [PartDB.display_name(id), stuck]
	# Only slots of the held part's kind are targets, so big boxes never block others.
	if PartDB.category(sim.held) != Rig.slot_category(slot):
		return ""
	if slot == "gpu1" and id == "" and PartDB.stat(sim.rig.part_in("mobo"), "gpu_slots") < 2.0:
		return ""
	var reason := sim.install_blocker(slot)
	if reason != "":
		return "!" + reason
	if id != "":
		return "Swap %s for %s" % [PartDB.display_name(id), PartDB.display_name(sim.held)]
	return "Install %s in the %s" % [PartDB.display_name(sim.held), Rig.slot_title(slot, sim.held)]


func _use(slot: String) -> String:
	return sim.remove(slot) if sim.held == "" else sim.install(slot)


func _describe_power() -> String:
	return "Power off" if sim.powered else "Power on"
