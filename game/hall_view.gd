class_name HallView
extends Node3D
## What is bolted to a building with a hall, each machine with its own FittingView, and the hall's board with the heat,
## the servers and the temperature. Everything is derived from the sim.

const BOARD_AT := Vector3(-6.4, 2.95, -5.6)
const EVERY := 0.5

var sim: GameSim
var place := ""
var units := {} ## fitting -> its FittingViews, in the order they fill
var shown := {} ## fitting -> their models
var spots := {} ## fitting -> the Hotspots of the machines
var board: Node3D
var _lines := {} ## Of the board.
var _bar: MeshInstance3D
var _wait := 0.0
var _ready_made := false ## What was there before is not a surprise.


func setup(p_sim: GameSim, p_place: String) -> void:
	sim = p_sim
	place = p_place
	for id: String in Fittings.LIST:
		units[id] = [] as Array[FittingView]
		shown[id] = [] as Array[Node3D]
		spots[id] = [] as Array[Hotspot]
	_build_board()
	refresh()
	_ready_made = true


func refresh() -> void:
	var counts: Dictionary = sim.fittings.counts.get(place, {})
	for id: String in Fittings.LIST:
		for view: FittingView in units[id]:
			view.refresh()
		while units[id].size() < int(counts.get(id, 0)):
			var view := FittingView.new()
			add_child(view)
			view.setup(sim, place, id, units[id].size())
			units[id].append(view)
			shown[id].append(view.model)
			spots[id].append(view.spot)
			if _ready_made and is_inside_tree():
				view.pop()
	_write()


func box_spot(id: String, index: int) -> Hotspot:
	return units[id][index].box_spot if units.has(id) and index >= 0 and index < units[id].size() else null


func _build_board() -> void:
	board = Node3D.new()
	board.position = BOARD_AT
	add_child(board)
	Build3D.box(board, Vector3(3.50, 1.06, 0.05), Vector3.ZERO, Color("0f4c5c"))
	Build3D.box(board, Vector3(3.40, 0.96, 0.02), Vector3(0, 0, 0.022), Color("f4f1ea"))
	for x: float in [-1.55, 1.55]:
		Build3D.box(board, Vector3(0.025, 1.4, 0.025), Vector3(x, 1.2, 0), Color("3a4047"))
	_lines.degrees = Build3D.label(board, "", Vector3(-1.16, 0.02, 0.036), 0.50)
	for name: String in ["heat", "servers"]:
		_lines[name] = Build3D.label(board, "", Vector3(-0.62, 0.25 if name == "heat" else -0.26, 0.036), 0.165)
		_lines[name].horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	Build3D.box(board, Vector3(2.16, 0.12, 0.01), Vector3(0.46, 0.0, 0.034), Color("cfc8b8"))
	_bar = Build3D.box(board, Vector3(1.0, 0.12, 0.01), Vector3(0.0, 0.0, 0.040), Color("2a9d8f"))


## What the board says, from what the sim says.
func _write() -> void:
	board.visible = place == sim.home
	if not board.visible:
		return
	var load := sim.heat_load()
	var limit := sim.heat_limit()
	_lines.degrees.text = "%.0f°" % sim.temperature
	_lines.degrees.modulate = Paper.RED if sim.temperature >= GameSim.THROTTLE_AT else Color("23292e")
	_lines.heat.text = Lang.t("Heat: %s of %s W", [Hud._thousands(load), Hud._thousands(limit)])
	_lines.servers.text = Lang.t("Servers on: %d of %d", [sim.rack.online(), sim.rack.nodes.slice(0, sim.rack.live * Rack.BAYS).filter(func(node: Dictionary) -> bool: return node.id != "").size()])
	var share := clampf(load / limit if limit > 0.0 else 1.0 if load > 0.0 else 0.0, 0.004, 1.0)
	_bar.scale.x = 2.16 * share
	_bar.position.x = -0.62 + 1.08 * share
	_bar.material_override = Build3D.material(Paper.RED if load > limit else Paper.ORANGE if share > Power.STRAINED else Color("2a9d8f"))


func _process(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		_wait = EVERY
		_write()
