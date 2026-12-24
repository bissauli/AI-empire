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

const BEHIND := 0.0925 ## Depth of the space behind the case's tray, where cables disappear.

var count := 0
var _in_case := false
var _made: Dictionary = {} ## name -> [signature, Cable]
var _wanted: Dictionary = {} ## name -> [signature, spec]
var _queue: Array[String] = [] ## Wanted cables still to be built, one per frame.


## Rebuilds only the cables whose ends changed. New ones grow into place when `animate` is set.
func refresh(bench: BenchView, outlet: Transform3D, animate: bool) -> void:
	_wanted.clear()
	_in_case = bench.in_case()
	if _in_case:
		_plan_case(bench, outlet)
	else:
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
			edge = minf(edge, bench.seat(slot).origin.x + Build3D.bounds(card).position.x)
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


## In a case the cables come out of the tray's grommets, next to where they plug in, and the rest runs behind it.
## Waypoints are in the case's space: X from the glass to the tray, Y up, Z to the front.
func _plan_case(bench: BenchView, outlet: Transform3D) -> void:
	var rig := bench.sim.rig
	var mobo := bench.part_node("mobo")
	var psu := bench.part_node("psu")
	var ssd := bench.part_node("ssd")
	var into := BenchView.CASE_AT.affine_inverse()
	var black: Array = [Color("101010")]
	var look: Array = LOOKS.get(rig.part_in("psu"), LOOKS["psu_hearth_300"])
	var id := "case" + rig.part_in("mobo")
	if psu != null and bench.sim.plugged:
		var inlet := port(psu, "PORT_ac")
		var away := inlet.origin + inlet.basis.y.normalized() * 0.08
		_want("mains", "case" + rig.part_in("psu"), inlet, outlet, ["c13", "wall"], Cable.Style.ROUND, 1, 1, 0.0, 0.0041, [Color("0f0f10")],
			[away + Vector3(0, -0.02, 0), Vector3(away.x - 0.05, 0.004, away.z - 0.09), Vector3(lerpf(away.x, outlet.origin.x, 0.6), 0.004, lerpf(away.z, outlet.origin.z, 0.55)),
			Vector3(outlet.origin.x + 0.03, 0.02, outlet.origin.z + 0.1), Vector3(outlet.origin.x + 0.004, outlet.origin.y * 0.55, outlet.origin.z + 0.075)], 0.047)
	if psu != null and mobo != null:
		_from_tray("atx24", id + rig.part_in("psu"), Vector2(0.352, 0.0635), port(mobo, "PORT_atx24"), "atx24", look[0], 12, 2, PITCH, look[1], look[2], [Vector3(0.05, 0.352, 0.0635), Vector3(0.028, 0.345, 0.056)])
		_from_tray("eps8", id + rig.part_in("psu"), Vector2(0.446, -0.152), port(mobo, "PORT_eps8"), "eps8", look[0], 4, 2, PITCH, look[1], look[2], [Vector3(0.055, 0.443, -0.152), Vector3(0.034, 0.434, -0.149)])
	if ssd != null and port(ssd, "PORT_data") != Transform3D.IDENTITY:
		var data := into * port(ssd, "PORT_data")
		if mobo != null:
			_want("sata_data", id + rig.part_in("ssd"), port(mobo, "PORT_sata"), BenchView.CASE_AT * Transform3D(Basis(Vector3(0, 1, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1)), Vector3(BEHIND, 0.172, 0.066)),
				["sata_data", ""], Cable.Style.RIBBON, 2, 1, 0.0032, 0.0019, [Color("a81712")], _placed([Vector3(0.05, 0.182, 0.083), Vector3(0.062, 0.175, 0.074)]))
			_from_tray("sata_out", id + rig.part_in("ssd"), Vector2(0.37, 0.064), port(ssd, "PORT_data"), "sata_data", Cable.Style.RIBBON, 2, 1, 0.0032, 0.0019, [Color("a81712")],
				[Vector3(0.05, 0.4, 0.064), Vector3(0.05, 0.445, 0.08), Vector3(data.origin.x - 0.004, 0.458, data.origin.z - 0.012)])
		if psu != null:
			var power := into * port(ssd, "PORT_power")
			_from_tray("sata_power", id + rig.part_in("psu") + rig.part_in("ssd"), Vector2(0.36, 0.062), port(ssd, "PORT_power"), "sata_power", look[0], 5, 1, 0.0036, float(look[1]) * 0.9, look[2],
				[Vector3(0.038, 0.4, 0.063), Vector3(0.038, 0.45, 0.088), Vector3(power.origin.x - 0.006, 0.463, power.origin.z - 0.01)])
	if mobo != null:
		if bench.part_node("cooler") != null:
			var lead := port(bench.part_node("cooler"), "PORT_lead")
			var header := port(mobo, "PORT_cpufan")
			_want("cooler", id + rig.part_in("cooler"), header, lead, ["fan4", ""], Cable.Style.ROUND, 4, 1, 0.0014, 0.0007, [Color("101010"), Color("d8b400"), Color("2c8a3c"), Color("2450b0")],
				[lead.origin.lerp(header.origin, 0.5) + Vector3(0.0, 0.012, 0.012)])
		if rig.fans() > 0:
			_from_tray("fan", id, Vector2(0.38, 0.06), port(mobo, "PORT_fan"), "fan4", Cable.Style.RIBBON, 4, 1, 0.0016, 0.0007, black, [Vector3(0.055, 0.378, 0.058)])
	for slot: String in ["fan"] + Rig.CASE_FANS:
		var fan := bench.part_node(slot)
		if fan == null or slot == "fan3": # The lowest one is behind the cover of the power supply.
			continue
		var lead := into * port(fan, "PORT_lead")
		var hole := Vector2(0.446, -0.086)
		var via: Array[Vector3] = []
		if slot in ["fan1", "fan2"]:
			hole = Vector2(0.255 if slot == "fan1" else 0.165, 0.066)
			via = [Vector3(0.074, hole.x, 0.076), Vector3(0.078, hole.x + 0.004, 0.11), Vector3(0.07, lead.origin.y - 0.014, lead.origin.z - 0.004)]
		elif slot == "fan":
			hole = Vector2(0.446, -0.152)
			via = [Vector3(0.074, 0.436, -0.166), Vector3(0.079, 0.37, -0.176), Vector3(0.05, lead.origin.y - 0.008, lead.origin.z + 0.008)]
		else:
			hole.y = [-0.086, -0.152, -0.01][int(slot.right(1)) - 4]
			via = [Vector3(0.06, 0.446, hole.y)]
		_from_tray("lead_" + slot, id + rig.part_in(slot), hole, port(fan, "PORT_lead"), "", Cable.Style.RIBBON, 4, 1, 0.0016, 0.0007, black, via)
	if psu == null:
		return
	for slot: String in ["gpu0", "gpu1"]:
		var gpu := bench.part_node(slot)
		if gpu == null:
			continue
		var plug := PartDB.text(rig.part_in(slot), "plug")
		var box := into * gpu.transform * Build3D.bounds(gpu)
		for i in 2:
			var to := port(gpu, "PORT_pwr%d" % i)
			if to == Transform3D.IDENTITY:
				continue
			var end := into * to
			# The first card is fed from above. The second one has no room below, so its cable goes round its front end.
			var above := slot == "gpu0"
			var height := 0.34 if above else 0.165
			var level := box.end.y + 0.03
			var front := maxf(box.end.z, 0.055) + 0.022 + 0.01 * i
			var via: Array[Vector3] = [Vector3(0.05, lerpf(height, level, 0.4), 0.07 + 0.01 * i), Vector3(0.01, level, lerpf(0.075, end.origin.z, 0.4)), Vector3(end.origin.x * 0.6, level, lerpf(0.075, end.origin.z, 0.8)),
				Vector3(maxf(end.origin.x - 0.026, -0.1), lerpf(level, end.origin.y, 0.5), end.origin.z)]
			if not above:
				via = [Vector3(0.076, height, lerpf(0.07, front, 0.4)), Vector3(0.04, height - 0.004, front), Vector3(box.position.x * 0.5, end.origin.y, front), Vector3(maxf(end.origin.x - 0.028, -0.1), end.origin.y, lerpf(front, end.origin.z, 0.45))]
			_from_tray("gpu_%s_%d" % [slot, i], id + rig.part_in("psu") + rig.part_in(slot), Vector2(height, 0.066 + 0.01 * i), to, plug if plug != "" else "pcie8", look[0], 6 if plug != "" else 4, 2, 0.003 if plug != "" else PITCH,
				float(look[1]) * (0.85 if plug != "" else 1.0), look[2], via)


## A cable that starts behind the tray at `hole` (height, depth) and ends in `to`. `via` is in the case's space.
func _from_tray(key: String, signature: String, hole: Vector2, to: Transform3D, plug: String, style: Cable.Style, cols: int, rows: int, pitch: float, radius: float, colors: Array, via: Array[Vector3]) -> void:
	var from := BenchView.CASE_AT * Transform3D(Basis(Vector3(0, 1, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1)), Vector3(BEHIND, hole.x, hole.y))
	_want(key, signature, from, to, ["", plug], style, cols, rows, pitch, radius, colors, _placed(via))


static func _placed(points: Array[Vector3]) -> Array[Vector3]:
	var result: Array[Vector3] = []
	for point in points:
		result.append(BenchView.CASE_AT * point)
	return result


## The transform of a PORT_* marker in the space of the part's parent, or IDENTITY if it has none.
static func port(part: Node3D, port_name: String) -> Transform3D:
	var marker := part.find_child(port_name, true, false) as Node3D
	return part.transform * Build3D.relative(part, marker) if marker != null else Transform3D.IDENTITY


func _want(key: String, signature: String, from: Transform3D, to: Transform3D, plugs: Array, style: Cable.Style, cols: int, rows: int, pitch: float, radius: float, colors: Array, via: Array[Vector3], neck: float = 0.011) -> void:
	_wanted[key] = [signature, {"from": from, "to": to, "plugs": plugs, "style": style, "cols": cols, "rows": rows, "pitch": pitch, "radius": radius,
		"colors": colors, "via": via, "neck": neck, "ground": Callable() if _in_case and key != "mains" else _flat if _in_case else _ground}]


static func _flat(_point: Vector3) -> float:
	return 0.0


static func _ground(point: Vector3) -> float:
	return TRAY if absf(point.x) < 0.385 and absf(point.z) < 0.175 else 0.0
