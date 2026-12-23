class_name Cables
extends Node3D
## The cables of the test bench. One exists when both of its ends do; it is display only
## and never affects the rules. All coordinates are metres in bench space.

const PITCH := 0.0042 ## Pin spacing of a power connector.
const TRAY := 0.0122 ## Top of the bench tray; outside it cables lie on the table.
## Wire colours of the captive, unsleeved harness of the cheapest power supply.
const RAINBOW: Array[Color] = [Color("e8a400"), Color("151515"), Color("c21b17"), Color("151515"), Color("e06a10"), Color("e8a400")]
const LOOKS := { ## power supply -> [style, wire radius, colours]
	"psu_hearth_300": [Cable.Style.LOOSE, 0.0013, RAINBOW],
	"psu_hearth_650": [Cable.Style.RIBBON, 0.0014, [Color("161618")]],
	"psu_anvil_850": [Cable.Style.SLEEVED, 0.0016, [Color("dfe2e6"), Color("dfe2e6"), Color("9aa3ad")]],
	"psu_hearth_1200": [Cable.Style.SLEEVED, 0.0016, [Color("17171a"), Color("17171a"), Color("a37a35")]],
}

var count := 0
var _made: Dictionary = {} ## name -> [signature, Cable]
var _wanted: Dictionary = {} ## name -> [signature, spec]
var _queue: Array[String] = [] ## Wanted cables still to be built, one per frame.


## Rebuilds only the cables whose ends changed. New ones grow into place when `animate` is set.
func refresh(bench: BenchView, outlet: Transform3D, animate: bool) -> void:
	_wanted.clear()
	_plan(bench, outlet)
	for key: String in _made.keys():
		if not _wanted.has(key) or _wanted[key][0] != _made[key][0]:
			(_made[key][1] as Node).free()
			_made.erase(key)
	_queue.clear()
	for key: String in _wanted:
		if not _made.has(key):
			_queue.append(key)
	while not animate and not _queue.is_empty():
		_build_next()
	count = _made.size()


## Building a thick harness takes a browser tens of milliseconds, so new cables take turns.
func _process(_delta: float) -> void:
	if not _queue.is_empty():
		_build_next().plug_in(0.3)
		count = _made.size()


func _build_next() -> Cable:
	var key: String = _queue.pop_front()
	var cable := Cable.make(_wanted[key][1])
	add_child(cable)
	_made[key] = [_wanted[key][0], cable]
	return cable


func all() -> Dictionary:
	var result := {}
	for key: String in _made:
		result[key] = _made[key][1]
	return result


func _plan(bench: BenchView, outlet: Transform3D) -> void:
	var rig := bench.sim.rig
	var psu := bench.part_node("psu")
	var mobo := bench.part_node("mobo")
	var ssd := bench.part_node("ssd")
	var fan := bench.part_node("fan")
	var cooler := bench.part_node("cooler")
	if ssd != null and port(ssd, "PORT_data") == Transform3D.IDENTITY:
		ssd = null # An M.2 drive sits on the board and needs no cables.
	if psu != null:
		_power(bench, psu, mobo, ssd)
	if mobo != null and ssd != null:
		_want("sata_data", rig.part_in("mobo") + rig.part_in("ssd"), port(mobo, "PORT_sata"), port(ssd, "PORT_data"), ["sata_data", "sata_data"], Cable.Style.RIBBON, 2, 1, 0.0032, 0.0019, [Color("a81712")],
			[Vector3(0.03, 0.028, 0.152), Vector3(-0.03, 0.02, 0.112), Vector3(-0.1, 0.016, 0.096), Vector3(-0.17, 0.018, 0.094)])
	if mobo != null and fan != null:
		_want("fan", rig.part_in("mobo") + rig.part_in("fan"), port(mobo, "PORT_fan"), port(fan, "PORT_lead"), ["fan4", ""], Cable.Style.RIBBON, 4, 1, 0.0016, 0.0007, [Color("101010")],
			[Vector3(0.235, 0.05, 0.13), Vector3(0.29, 0.016, 0.145), Vector3(0.352, 0.014, 0.1), Vector3(0.362, 0.02, 0.05)])
	if mobo != null and cooler != null:
		var lead := port(cooler, "PORT_lead")
		var header := port(mobo, "PORT_cpufan")
		_want("cooler", rig.part_in("mobo") + rig.part_in("cooler"), header, lead, ["fan4", ""], Cable.Style.ROUND, 4, 1, 0.0014, 0.0007, [Color("101010"), Color("d8b400"), Color("2c8a3c"), Color("2450b0")],
			[lead.origin.lerp(header.origin, 0.5) + Vector3(0.012, 0.012, 0.0)])


func _power(bench: BenchView, psu: Node3D, mobo: Node3D, ssd: Node3D) -> void:
	var rig := bench.sim.rig
	var unit := rig.part_in("psu")
	var style: Cable.Style = LOOKS[unit][0]
	var radius: float = LOOKS[unit][1]
	var colors: Array = LOOKS[unit][2]
	# The entry-level unit has captive wires, so nothing plugs in at its end.
	var modular := style != Cable.Style.LOOSE
	if bench.sim.plugged:
		var inlet := port(psu, "PORT_ac")
		var wall := bench.outlet
		_want("mains", unit, inlet, wall, ["c13", "wall"], Cable.Style.ROUND, 1, 1, 0.0, 0.0041, [Color("0f0f10")],
			[inlet.origin + Vector3(-0.012, -0.03, -0.1), Vector3(lerpf(inlet.origin.x, wall.origin.x, 0.55), 0.004, inlet.origin.z - 0.2),
			Vector3(wall.origin.x + 0.03, 0.02, wall.origin.z + 0.1), Vector3(wall.origin.x + 0.004, wall.origin.y * 0.55, wall.origin.z + 0.075)], 0.047)
	if mobo != null:
		var board := rig.part_in("mobo")
		_want("atx24", unit + board, port(psu, "PORT_atx24"), port(mobo, "PORT_atx24"), ["atx24" if modular else "", "atx24"], style, 12, 2, PITCH, radius, colors,
			[Vector3(-0.21, 0.03, 0.062), Vector3(-0.14, 0.02, 0.092), Vector3(-0.05, 0.02, 0.108), Vector3(0.02, 0.02, 0.146), Vector3(0.115, 0.024, 0.16), Vector3(0.172, 0.062, 0.146)])
		_want("eps8", unit + board, port(psu, "PORT_eps8"), port(mobo, "PORT_eps8"), ["eps8" if modular else "", "eps8"], style, 4, 2, PITCH, radius, colors,
			[Vector3(-0.232, 0.028, 0.05), Vector3(-0.16, 0.02, 0.03), Vector3(-0.142, 0.02, -0.05), Vector3(-0.11, 0.02, -0.135), Vector3(0.0, 0.02, -0.156), Vector3(0.2, 0.02, -0.156), Vector3(0.264, 0.05, -0.142)])
	if ssd != null:
		_want("sata_power", unit + rig.part_in("ssd"), port(psu, "PORT_sata"), port(ssd, "PORT_power"), ["sata6" if modular else "", "sata_power"], style, 5, 1, 0.0036, radius * 0.9, colors,
			[Vector3(-0.27, 0.05, 0.04), Vector3(-0.2, 0.045, 0.056), Vector3(-0.17, 0.028, 0.085)])
	var outlets := 0
	var edge := 0.1 # Where the fan side of the leftmost card is.
	for slot: String in ["gpu0", "gpu1"]:
		var card := bench.part_node(slot)
		if card != null:
			edge = minf(edge, bench.seat(slot).x + Build3D.bounds(card).position.x)
	for slot: String in ["gpu0", "gpu1"]:
		var gpu := bench.part_node(slot)
		if gpu == null:
			continue
		var plug := PartDB.text(rig.part_in(slot), "plug")
		for i in 2:
			var to := port(gpu, "PORT_pwr%d" % i)
			if to == Transform3D.IDENTITY:
				continue
			# Two sockets on the smaller units: extra plugs share them, like a daisy-chained cable.
			var from := port(psu, "PORT_pcie%d" % outlets)
			if from == Transform3D.IDENTITY:
				from = port(psu, "PORT_pcie%d" % (outlets % 2))
			var crest := to.origin.y + 0.05 + 0.006 * i
			var lane := 0.012 * outlets
			_want("gpu_%s_%d" % [slot, i], unit + rig.part_in(slot) + "%.3f" % edge, from, to, ["pcie8" if modular else "", plug if plug != "" else "pcie8"], style, 6 if plug != "" else 4, 2, 0.003 if plug != "" else PITCH,
				radius * (0.85 if plug != "" else 1.0), colors,
				[Vector3(-0.2, 0.032, 0.046 + lane), Vector3(-0.14, 0.03, 0.052 + lane), Vector3(edge - 0.045, 0.06, lerpf(0.06, to.origin.z, 0.6)),
				Vector3(edge - 0.034, crest - 0.045, to.origin.z), Vector3(lerpf(edge, to.origin.x, 0.45), crest, to.origin.z)])
			outlets += 1


## The transform of a PORT_* marker in the space of the part's parent, or IDENTITY if it has none.
static func port(part: Node3D, port_name: String) -> Transform3D:
	var marker := part.find_child(port_name, true, false) as Node3D
	return part.transform * Build3D.relative(part, marker) if marker != null else Transform3D.IDENTITY


func _want(key: String, signature: String, from: Transform3D, to: Transform3D, plugs: Array, style: Cable.Style, cols: int, rows: int, pitch: float, radius: float, colors: Array, via: Array[Vector3], neck: float = 0.011) -> void:
	_wanted[key] = [signature, {"from": from, "to": to, "plugs": plugs, "style": style, "cols": cols, "rows": rows, "pitch": pitch, "radius": radius,
		"colors": colors, "via": via, "neck": neck, "ground": _ground}]


static func _ground(point: Vector3) -> float:
	return TRAY if absf(point.x) < 0.385 and absf(point.z) < 0.175 else 0.0
