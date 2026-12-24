class_name Garage
extends Node3D
## The room and its stations. Everything shown here is derived from the GameSim.

signal terminal_requested

const BENCH_TOP := 0.8
const SHELF_X := -3.2
const SHELF_Z := -0.9
const SHELF_LENGTH := 2.4
const SHELF_LEVELS: Array[float] = [0.5, 0.84, 1.17, 1.5]
const FILL_ORDER: Array[int] = [2, 1, 3, 0] ## Levels nearest to eye height fill first.
const SHELF_GAP := 0.07
const RACK_AT := Vector3(-3.02, 0.0, 1.9)
const COOLING_AT := Vector3(3.2, 0.0, 1.9)
## category -> [rotation in degrees, turn before that rotation] that shows each part's best side on the shelf.
const DISPLAY := {
	"mobo": [Vector3(78, 0, 0), 0.0], "cpu": [Vector3(55, 0, 0), 0.0], "cooler": [Vector3.ZERO, 0.0],
	"ram": [Vector3(-8, 0, 0), 0.0], "ssd": [Vector3(65, 0, 0), -90.0], "gpu": [Vector3(0, 90, 0), 0.0],
	"psu": [Vector3(0, 28, 0), 0.0], "fan": [Vector3(-6, 0, 0), 0.0], "accel": [Vector3(0, 90, 0), 0.0],
	"case": [Vector3(0, 90, 0), 0.0], "switch": [Vector3.ZERO, 0.0], "node": [Vector3.ZERO, 0.0],
}
const OUTLET := Vector3(-0.6, 1.05, -3.0)
const TOOLS_AT := Vector3(0.66, BENCH_TOP, -2.08) ## Duster and thermal paste, to the right of the PC.
const ROUTER_AT := Vector3(3.08, BENCH_TOP, 0.18)
const MESS_AT: Array[Vector3] = [Vector3(-1.5, 0, 0.3), Vector3(-0.6, 0, 1.1), Vector3(0.9, 0, 0.7), Vector3(1.4, 0, 1.6), Vector3(-0.7, 0, 2.3), Vector3(0.6, 0, -0.7)]
const MESS := ["sock", "can", "paper", "peel", "cup", "fish"] ## What lies on each spot.
const FLUFF := 260 ## Specks of dust when everything is covered.

var sim: GameSim
var bench: BenchView
var rack: RackView
var marker := GuideMarker.new()
var outlet_spot: Hotspot
var breaker_spot: Hotspot
var terminal_spot: Hotspot
var door_spot: Hotspot
var return_spot: Hotspot
var shelf_spots: Dictionary = {} ## part id -> Hotspot
var dust_spot: Hotspot
var service_spot: Hotspot
var router_spot: Hotspot
var mess_spots: Array[Hotspot] = []
var crew := CrewView.new()
var delivery := DeliveryView.new()
var _hint := ""
var _hint_left := 0.0
var _fluff: MultiMeshInstance3D
var _router_light: MeshInstance3D
var _shelf := Node3D.new()
var _shelf_key := ""
var _outlet: Node3D
var _fans := Node3D.new()
var _fan_rotors: Array[Node3D] = []
var _door: MeshInstance3D
var _breaker_light: MeshInstance3D
var _cooling: Node3D


func setup(p_sim: GameSim) -> void:
	sim = p_sim
	_build_room()
	_build_bench()
	_build_return_spot()
	_build_shelf()
	_build_desk()
	add_child(_fans)
	add_child(_shelf)
	add_child(marker)
	_build_extras()
	rack = RackView.new()
	rack.position = RACK_AT
	rack.rotation_degrees.y = 90.0
	add_child(rack)
	rack.setup(sim)
	_build_upkeep()
	add_child(crew)
	crew.setup(self)
	add_child(delivery)
	delivery.setup(self)


func _process(delta: float) -> void:
	if not sim.tripped:
		Build3D.spin(_fan_rotors, delta)
	if _hint_left > 0.0:
		_hint_left -= delta
		if _hint_left <= 0.0:
			_aim_marker()
	# These change by themselves, without a player's action to refresh them.
	_fluff.multimesh.visible_instance_count = int(sim.upkeep.dust * FLUFF)
	_router_light.visible = sim.upkeep.online or Time.get_ticks_msec() % 600 < 300


func refresh() -> void:
	var socket := _outlet.transform * Build3D.relative(_outlet, _outlet.find_child("PORT_ac1", true, false) as Node3D)
	bench.refresh(bench.transform.affine_inverse() * socket)
	_refresh_shelf()
	while _fans.get_child_count() < sim.box_fans:
		var side := 1.0 if _fans.get_child_count() == 0 else -1.0
		Build3D.model(_fans, "res://assets/models/prop_box_fan.glb", Vector3(1.45 * side, 0.0, -1.75), -35.0 * side + 180.0)
		_fan_rotors = Build3D.rotors(_fans)
	if rack != null:
		rack.refresh()
		_breaker_light.material_override = Build3D.material(Color("e74c3c") if sim.tripped else Color("2ecc71"), true)
		if sim.cooling_unit and _cooling == null:
			_cooling = Build3D.part(self, "ac_gale_glacier_30")
			_cooling.position = COOLING_AT
			_cooling.rotation_degrees.y = -90.0
			_solid(Vector3(0.47, 1.65, 0.86), COOLING_AT + Vector3(0, 0.82, 0))
	update_door()
	for spot: Hotspot in [outlet_spot, breaker_spot, terminal_spot, door_spot, return_spot, dust_spot, service_spot, router_spot] + mess_spots:
		if spot != null:
			spot.refresh()
	for i in mess_spots.size():
		(mess_spots[i].get_parent() as Node3D).visible = i in sim.upkeep.mess
	if _router_light != null:
		_router_light.material_override = Build3D.material(Color("2ecc71") if sim.upkeep.online else Color("ff3b24"), true)
	crew.refresh()
	_aim_marker()


func update_door() -> void:
	_door.position.y = 3.55 if sim.door_open or delivery.door_needed() else 1.2


## The marker shows what Blubi pointed at for a while, and otherwise the next step.
func _aim_marker() -> void:
	var hinted := guide_spot(_hint) if _hint_left > 0.0 else null
	marker.target = hinted if hinted != null else guide_spot(sim.guide().target)


func hint(target: String, seconds: float) -> void:
	_hint = target
	_hint_left = seconds
	_aim_marker()


## The hotspot a guide target stands for, or null.
func guide_spot(target: String) -> Hotspot:
	var id := target.get_slice(":", 1)
	match target.get_slice(":", 0):
		"part": return shelf_spots.get(id)
		"shelf": return return_spot
		"outlet": return outlet_spot
		"power": return bench.power_spot
		"computer": return terminal_spot
		"breaker": return breaker_spot
		"door": return door_spot
		"delivery": return delivery.spot if delivery.state == DeliveryView.WAITING else null
		"dust": return dust_spot
		"service": return service_spot
		"router": return router_spot
		"mess": return mess_spots[int(id)]
		"crew": return crew.spot(id)
		"bay": return rack.bay_spots[int(id)]
		"panel": return rack.panel_spots[int(id)]
		"slot":
			if not Rack.is_slot(id):
				return bench.spots[id]
			if id == "rack/switch":
				return rack.switch_spot
			return rack.card_spots[id] if id.count("/") == 2 else rack.bay_spots[int(id.get_slice("/", 1))]
	return null


func _build_room() -> void:
	var wall := Color("a59f94")
	Build3D.box(self, Vector3(7.2, 0.2, 6.2), Vector3(0, -0.1, 0), Color("6a625a"), true)
	Build3D.box(self, Vector3(7.2, 0.2, 6.2), Vector3(0, 3.1, 0), Color("2b2e31"))
	Build3D.box(self, Vector3(7.2, 3.0, 0.2), Vector3(0, 1.5, -3.1), wall, true)
	# The front wall leaves the door's opening free; the player still cannot walk out.
	for side: float in [-1.0, 1.0]:
		Build3D.box(self, Vector3(2.2, 3.0, 0.2), Vector3(2.5 * side, 1.5, 3.1), wall, true)
	Build3D.box(self, Vector3(2.8, 0.6, 0.2), Vector3(0, 2.7, 3.1), wall, true)
	_solid(Vector3(2.8, 2.4, 0.2), Vector3(0, 1.2, 3.1))
	_build_street()
	Build3D.box(self, Vector3(0.2, 3.0, 6.2), Vector3(-3.6, 1.5, 0), wall, true)
	Build3D.box(self, Vector3(0.2, 3.0, 6.2), Vector3(3.6, 1.5, 0), wall, true)
	Build3D.model(self, "res://assets/props/lab/prop_lab_ceiling_light.glb", Vector3(0, 2.9, -1.4))
	Build3D.model(self, "res://assets/props/lab/prop_lab_whiteboard.glb", Vector3(-1.9, 0.95, -2.96))
	var plan := Build3D.label(self, "1  Build the computer\n2  Plug it in and turn it on\n3  Teach it at the desk", Vector3(-2.52, 1.5, -2.92), 0.085)
	plan.modulate = Color("23415e")
	plan.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT

	_door = Build3D.box(self, Vector3(2.8, 2.4, 0.06), Vector3(0, 1.2, 2.96), Color("8e969c"))

	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0, 2.6, -1.4)
	lamp.omni_range = 5.0
	lamp.light_energy = 0.55
	lamp.light_color = Color("fff1da")
	add_child(lamp)
	var back_lamp := OmniLight3D.new()
	back_lamp.position = Vector3(-0.4, 2.5, 0.6)
	back_lamp.omni_range = 5.0
	back_lamp.light_energy = 0.8
	back_lamp.light_color = Color("e8f0ff")
	add_child(back_lamp)

	# The one shadow-casting light: it grounds the parts on the bench.
	var spot := SpotLight3D.new()
	spot.position = Vector3(-0.5, 2.75, -1.55)
	spot.spot_range = 4.0
	spot.spot_angle = 62.0
	spot.spot_angle_attenuation = 1.6
	spot.light_energy = 1.5
	spot.light_color = Color("fff4e2")
	spot.shadow_enabled = true
	spot.shadow_bias = 0.04
	spot.shadow_normal_bias = 2.0
	spot.shadow_blur = 1.5
	add_child(spot)
	spot.look_at_from_position(spot.position, Vector3(0.05, BENCH_TOP, -2.4), Vector3.UP)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-60, 25, 0)
	sun.light_energy = 0.6
	add_child(sun)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("101214")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("aab4c0")
	environment.ambient_light_energy = 0.75
	environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	# Metallic props are black without something to reflect; the sky is never visible.
	var sky_material := PanoramaSkyMaterial.new()
	sky_material.panorama = load("res://assets/models/textures/workshop.hdr")
	sky_material.energy_multiplier = 2.2
	var sky := Sky.new()
	sky.sky_material = sky_material
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	environment.sky = sky
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)


func _build_bench() -> void:
	_table(Vector3(0, 0, -2.4), Vector2(2.0, 0.9))
	# A light work mat, almost flush with the bench, so dark parts and cables stand out.
	Build3D.box(self, Vector3(1.88, 0.01, 0.82), Vector3(0, BENCH_TOP - 0.0045, -2.38), Color("344d59"))
	bench = BenchView.new()
	bench.position = Vector3(0.05, BENCH_TOP, -2.14)
	add_child(bench)
	bench.setup(sim)

	_outlet = Build3D.model(self, "res://assets/models/prop_wall_outlet.glb", OUTLET)
	Build3D.label(self, "WALL OUTLET", OUTLET + Vector3(0, 0.1, 0.02), 0.03)
	outlet_spot = Hotspot.make(Vector3(0.12, 0.16, 0.1),
		func() -> String: return Lang.t("Unplug the rig") if sim.plugged else Lang.t("Plug the rig into the wall"),
		func() -> String: return sim.toggle_cable())
	outlet_spot.position = OUTLET + Vector3(0, 0, 0.04)
	add_child(outlet_spot)


## Heat and power management.
func _build_extras() -> void:
	Build3D.label(self, "GARAGE DOOR", Vector3(1.75, 1.55, 2.98), 0.07).rotation_degrees.y = 180.0
	Build3D.box(self, Vector3(0.16, 0.2, 0.06), Vector3(1.75, 1.3, 2.97), Color("e0a526"))
	door_spot = Hotspot.make(Vector3(0.3, 0.35, 0.15),
		func() -> String: return Lang.t("Close the garage door") if sim.door_open else Lang.t("Open the garage door (cools the room, lets dust in)"),
		func() -> String: return sim.toggle_door())
	door_spot.position = Vector3(1.75, 1.3, 2.92)
	add_child(door_spot)
	Build3D.model(self, "res://assets/props/lab/prop_lab_power_panel.glb", Vector3(1.75, 0.95, -2.9))
	Build3D.label(self, "BREAKER", Vector3(1.75, 1.75, -2.85), 0.06)
	_breaker_light = Build3D.box(self, Vector3(0.05, 0.05, 0.02), Vector3(1.75, 1.67, -2.82), Color("2ecc71"))
	breaker_spot = Hotspot.make(Vector3(0.45, 0.7, 0.2),
		func() -> String: return Lang.t("Reset the breaker") if sim.tripped else Lang.t("Check the breaker"),
		func() -> String: return sim.reset_breaker())
	breaker_spot.position = Vector3(1.75, 1.3, -2.85)
	add_child(breaker_spot)


## What keeps the PC healthy: the duster, the paste, the router and whatever ends up on the floor.
func _build_upkeep() -> void:
	var duster := Build3D.model(self, "res://assets/models/tool_air_duster.glb", TOOLS_AT, 20.0)
	dust_spot = _tool_spot(duster, Vector3(0.09, 0.24, 0.09),
		func() -> String: return Lang.t("Clean the dust (%d%%)", [ceili(sim.upkeep.dust * 100.0)]) if sim.upkeep.dust >= 0.03 else "!" + Lang.t("No dust to clean."),
		func() -> String: return sim.wipe())
	var paste := Build3D.part(self, "tool_thermal_paste")
	paste.position = TOOLS_AT + Vector3(0.15, 0.0, 0.02)
	paste.rotation_degrees.y = 35.0
	service_spot = _tool_spot(paste, Vector3(0.14, 0.05, 0.14),
		func() -> String:
			if sim.upkeep.wear < 0.03:
				return "!" + Lang.t("The PC is in perfect shape.")
			return "!" + Lang.t("Turn the rig off to service it (%d%% worn).", [ceili(sim.upkeep.wear * 100.0)]) if sim.powered else Lang.t("Service the PC (%d%% worn)", [ceili(sim.upkeep.wear * 100.0)]),
		func() -> String: return sim.service())
	Build3D.label(self, "CARE", TOOLS_AT + Vector3(0.08, 0.002, 0.1), 0.028).rotation_degrees.x = -90.0

	var router := Build3D.part(self, "prop_garage_router")
	router.position = ROUTER_AT
	router.rotation_degrees.y = -90.0
	_router_light = Build3D.box(self, Vector3(0.012, 0.012, 0.012), ROUTER_AT + Vector3(-0.09, 0.05, 0), Color("2ecc71"))
	Build3D.label(self, "INTERNET", ROUTER_AT + Vector3(-0.12, 0.002, 0), 0.028).basis = Basis(Vector3.UP, -PI * 0.5) * Basis(Vector3.RIGHT, -PI * 0.5)
	router_spot = _tool_spot(router, Vector3(0.24, 0.2, 0.2),
		func() -> String: return "!" + Lang.t("The internet works.") if sim.upkeep.online else Lang.t("Restart the router"),
		func() -> String: return sim.restart_router())
	for i in MESS_AT.size():
		var item := Build3D.model(self, "res://assets/models/mess_%s.glb" % MESS[i], MESS_AT[i], i * 77.0)
		mess_spots.append(_tool_spot(item, Vector3(0.24, 0.16, 0.24),
			func() -> String: return Lang.t("Pick it up") if i in sim.upkeep.mess else "",
			func() -> String: return sim.pick_up(i)))

	# Dust gathers as specks on the bench and on whatever stands on it.
	var speck := SphereMesh.new()
	speck.radius = 0.0045
	speck.height = 0.004
	speck.radial_segments = 6
	speck.rings = 3
	speck.material = Build3D.material(Color("9b958a"))
	var cloud := MultiMesh.new()
	cloud.transform_format = MultiMesh.TRANSFORM_3D
	cloud.mesh = speck
	cloud.instance_count = FLUFF
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in FLUFF:
		var size := rng.randf_range(0.5, 1.8)
		cloud.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(size, 1.0, size * rng.randf_range(0.5, 1.0))).rotated(Vector3.UP, rng.randf() * TAU), Vector3(rng.randf_range(-0.9, 0.9), 0.0, rng.randf_range(-0.4, 0.38))))
	_fluff = MultiMeshInstance3D.new()
	_fluff.multimesh = cloud
	_fluff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fluff.position = Vector3(0, BENCH_TOP + 0.002, -2.38)
	add_child(_fluff)


func _tool_spot(model: Node3D, size: Vector3, describe: Callable, use: Callable) -> Hotspot:
	var spot := Hotspot.make(size, describe, use)
	spot.position.y = size.y * 0.5
	spot.visual = func() -> Node3D: return model
	model.add_child(spot)
	return spot


func _build_shelf() -> void:
	for level in SHELF_LEVELS:
		Build3D.box(self, Vector3(0.45, 0.03, SHELF_LENGTH), Vector3(SHELF_X, level - 0.015, SHELF_Z), Color("8a6a45"), true)
	for side: float in [-1.0, 1.0]:
		Build3D.box(self, Vector3(0.45, 1.95, 0.04), Vector3(SHELF_X, 0.975, SHELF_Z + side * (SHELF_LENGTH * 0.5 + 0.02)), Color("3a3f44"), true)
	Build3D.label(self, "PARTS SHELF", Vector3(SHELF_X, 2.1, SHELF_Z), 0.1).rotation_degrees.y = 90.0


## With a part in hand the whole shelf front is one big target.
func _build_return_spot() -> void:
	return_spot = Hotspot.make(Vector3(0.08, 1.9, SHELF_LENGTH),
		func() -> String: return "" if sim.held == "" else Lang.t("Put %s back", [PartDB.display_name(sim.held)]),
		func() -> String: return sim.shelve())
	return_spot.position = Vector3(SHELF_X + 0.28, 0.95, SHELF_Z)
	add_child(return_spot)


func _build_desk() -> void:
	_table(Vector3(3.0, 0, -0.6), Vector2(0.9, 2.0))
	var station := Build3D.model(self, "res://assets/props/lab/prop_lab_monitor_station.glb", Vector3(3.05, BENCH_TOP, -0.6), -90.0)
	# Lit screens, so the computer is the obvious thing to use across the room.
	for side: float in [-1.0, 1.0]:
		var screen := Node3D.new()
		screen.position = Vector3(0.214 * side, 0.3205, -0.022)
		screen.rotation_degrees.y = -15.0 * side
		station.add_child(screen)
		Build3D.box(screen, Vector3(0.45, 0.2, 0.002), Vector3.ZERO, Color.BLACK).material_override = Build3D.material(Color("12527a") if side < 0.0 else Color("0f3d5c"), true)
		Build3D.label(screen, "AI LAB" if side < 0.0 else "Click to train", Vector3(0, 0, 0.003), 0.055 if side < 0.0 else 0.042).modulate = Color("eaf7ff")
	Build3D.model(self, "res://assets/props/lab/prop_lab_chair.glb", Vector3(2.35, 0, 0.25), 70.0)
	Build3D.label(self, "COMPUTER", Vector3(3.0, 1.45, -0.6), 0.08).rotation_degrees.y = -90.0
	terminal_spot = Hotspot.make(Vector3(0.6, 0.5, 1.0),
		func() -> String: return "" if sim.held != "" else Lang.t("Use the computer"),
		func() -> String:
			terminal_requested.emit()
			return "")
	terminal_spot.position = Vector3(2.95, BENCH_TOP + 0.25, -0.6)
	add_child(terminal_spot)


## What shows through the open door: the drive, a hedge and the sky.
func _build_street() -> void:
	Build3D.box(self, Vector3(30, 0.2, 7.0), Vector3(0, -0.1, 6.7), Color("77787a"))
	Build3D.box(self, Vector3(30, 0.9, 0.3), Vector3(0, 0.45, 8.3), Color("4f6b43"))
	var sky := Build3D.box(self, Vector3(30, 9, 0.1), Vector3(0, 4.0, 10.2), Color.WHITE)
	sky.material_override = Build3D.material(Color("a9d0ea"), true)
	var daylight := OmniLight3D.new()
	daylight.position = Vector3(0.0, 2.8, 4.3)
	daylight.omni_range = 5.0
	daylight.light_energy = 1.1
	daylight.light_color = Color("fff6e8")
	add_child(daylight)


## A wooden top on a steel frame.
func _table(at: Vector3, size: Vector2) -> void:
	Build3D.box(self, Vector3(size.x, 0.045, size.y), at + Vector3(0, BENCH_TOP - 0.0225, 0), Color("8f7350"))
	var steel := Color("2f353b")
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			Build3D.box(self, Vector3(0.05, BENCH_TOP - 0.045, 0.05), at + Vector3(x * (size.x * 0.5 - 0.06), (BENCH_TOP - 0.045) * 0.5, z * (size.y * 0.5 - 0.06)), steel)
	Build3D.box(self, Vector3(size.x - 0.14, 0.03, size.y - 0.14), at + Vector3(0, 0.18, 0), steel)
	_solid(Vector3(size.x, BENCH_TOP, size.y), at + Vector3(0, BENCH_TOP * 0.5, 0))


func _solid(size: Vector3, at: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = at
	add_child(body)


## One display model and hotspot per distinct part, with a count.
func _refresh_shelf() -> void:
	var counts := {}
	for id in PartDB.all():
		var amount := sim.inventory.count(id)
		if amount > 0:
			counts[id] = amount
	var key := str(counts)
	if key == _shelf_key:
		for spot: Hotspot in shelf_spots.values():
			spot.refresh()
		return
	_shelf_key = key
	shelf_spots.clear()
	for child in _shelf.get_children():
		_shelf.remove_child(child)
		child.queue_free()
	# Lay the parts out left to right, starting a new level when one is full.
	var rows: Array[Array] = [[]]
	var widths: Array[float] = [0.0]
	var pallet: Array[Array] = []
	for id: String in counts:
		var holder := Node3D.new()
		holder.rotation_degrees.y = 90.0
		_shelf.add_child(holder)
		var pose: Array = DISPLAY[PartDB.category(id)]
		var node := Build3D.part(holder, id)
		node.basis = Basis.from_euler(pose[0] * PI / 180.0) * Basis(Vector3.UP, deg_to_rad(pose[1]))
		Build3D.set_lit(node, false)
		# In the holder's space X runs along the shelf and Z points at the player.
		var box := Build3D.bounds(holder)
		var center := box.get_center()
		node.position -= Vector3(center.x, box.position.y, center.z)
		if PartDB.category(id) in ["node", "case"]:
			pallet.append([id, holder, box.size])
			continue
		if widths[-1] + box.size.x + SHELF_GAP > SHELF_LENGTH and rows.size() < SHELF_LEVELS.size():
			rows.append([])
			widths.append(0.0)
		rows[-1].append([id, holder, box.size])
		widths[-1] += box.size.x + SHELF_GAP
	for level in rows.size():
		var along := -widths[level] * 0.5
		for entry: Array in rows[level]:
			var size: Vector3 = entry[2]
			along += (size.x + SHELF_GAP) * 0.5
			# Fronts line up near the edge, so tall parts do not hide their neighbours.
			var middle := Vector3(SHELF_X + 0.2 - size.z * 0.5, SHELF_LEVELS[FILL_ORDER[level]], SHELF_Z - along)
			(entry[1] as Node3D).position = middle
			_add_shelf_spot(entry[0], int(counts[entry[0]]), entry[1], size)
			along += (size.x + SHELF_GAP) * 0.5
	# Servers and cases are bigger than the shelf, so they stand on the floor under it.
	for i in pallet.size():
		var size: Vector3 = pallet[i][2]
		var middle := Vector3(maxf(-3.47 + size.z * 0.5, -2.93), 0.01, SHELF_Z + SHELF_LENGTH * 0.5 - 0.35 - i * 0.62)
		(pallet[i][1] as Node3D).position = middle
		_add_shelf_spot(pallet[i][0], int(counts[pallet[i][0]]), pallet[i][1], size)


## Name tag and hotspot of a stored part. `size` is in the holder's space: X along the shelf, Z toward the player.
func _add_shelf_spot(id: String, amount: int, holder: Node3D, size: Vector3) -> void:
	var short := PartDB.display_name(id)
	for suffix: String in [" GPU", " CPU", " RAM", " SSD", " PSU", " Board", " Cooler", " Fan", " Card", " Case"]:
		short = short.trim_suffix(suffix)
	var tag := Build3D.label(holder, short + ("  x%d" % amount if amount > 1 else ""), Vector3.ZERO, 0.021)
	if holder.position.y < 0.1:
		tag.position = Vector3(0, size.y + 0.03, size.z * 0.5 + 0.03)
	else:
		tag.position = Vector3(0, -0.015, SHELF_X + 0.228 - holder.position.x)
	var target := size.max(Vector3(0.04, 0.05, 0.05)) + Vector3(0.02, 0, 0)
	var spot := Hotspot.make(target,
		func() -> String: return "" if sim.held != "" else Lang.t("Pick up %s  (%s)", [PartDB.display_name(id), PartDB.specs(id)]).replace("  ()", ""),
		func() -> String: return sim.take(id))
	spot.position.y = target.y * 0.5
	var model := holder.get_child(0) as Node3D
	spot.visual = func() -> Node3D: return model if is_instance_valid(model) else null
	holder.add_child(spot)
	spot.refresh()
	shelf_spots[id] = spot
