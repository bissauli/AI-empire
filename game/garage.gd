class_name Garage
extends Node3D
## The room and its stations. Everything shown here is derived from the GameSim.

signal terminal_requested

const BENCH_TOP := 0.8
const SHELF_X := -3.2
const SHELF_LEVELS: Array[float] = [0.7, 1.08, 1.46]
const PER_LEVEL := 7
const OUTLET := Vector3(1.05, 1.05, -2.9)

var sim: GameSim
var bench: BenchView
var outlet_spot: Hotspot
var breaker_spot: Hotspot
var terminal_spot: Hotspot
var door_spot: Hotspot
var return_spot: Hotspot
var shelf_spots: Dictionary = {} ## part id -> Hotspot
var _shelf := Node3D.new()
var _shelf_key := ""
var _cable := Node3D.new()
var _fans := Node3D.new()
var _door: MeshInstance3D
var _breaker_light: MeshInstance3D


func setup(p_sim: GameSim) -> void:
	sim = p_sim
	_build_room()
	_build_bench()
	_build_shelf()
	_build_desk()
	add_child(_fans)
	add_child(_cable)
	add_child(_shelf)


func refresh() -> void:
	bench.refresh()
	_refresh_shelf()
	_refresh_cable()
	while _fans.get_child_count() < sim.box_fans:
		var side := 1.0 if _fans.get_child_count() == 0 else -1.0
		Build3D.model(_fans, "res://assets/models/prop_box_fan.glb", Vector3(1.45 * side, 0.0, -1.75), -35.0 * side)
	_breaker_light.material_override = Build3D.material(Color("e74c3c") if sim.tripped else Color("2ecc71"), true)
	_door.position.y = 2.95 if sim.door_open else 1.2
	for spot: Hotspot in [outlet_spot, breaker_spot, terminal_spot, door_spot, return_spot]:
		spot.refresh()


func _build_room() -> void:
	var wall := Color("7d8287")
	Build3D.box(self, Vector3(7.2, 0.2, 6.2), Vector3(0, -0.1, 0), Color("46494d"), true)
	Build3D.box(self, Vector3(7.2, 0.2, 6.2), Vector3(0, 3.1, 0), Color("2b2e31"))
	Build3D.box(self, Vector3(7.2, 3.0, 0.2), Vector3(0, 1.5, -3.1), wall, true)
	Build3D.box(self, Vector3(7.2, 3.0, 0.2), Vector3(0, 1.5, 3.1), wall, true)
	Build3D.box(self, Vector3(0.2, 3.0, 6.2), Vector3(-3.6, 1.5, 0), wall, true)
	Build3D.box(self, Vector3(0.2, 3.0, 6.2), Vector3(3.6, 1.5, 0), wall, true)
	Build3D.model(self, "res://assets/props/lab/prop_lab_ceiling_light.glb", Vector3(0, 2.9, -1.4))
	Build3D.model(self, "res://assets/props/lab/prop_lab_whiteboard.glb", Vector3(-1.9, 0.95, -2.96))

	_door = Build3D.box(self, Vector3(2.8, 2.4, 0.06), Vector3(0, 1.2, 2.96), Color("8e969c"))
	Build3D.label(self, "GARAGE DOOR", Vector3(1.75, 1.55, 2.98), 0.07).rotation_degrees.y = 180.0
	Build3D.box(self, Vector3(0.16, 0.2, 0.06), Vector3(1.75, 1.3, 2.97), Color("e0a526"))
	door_spot = Hotspot.make(Vector3(0.3, 0.35, 0.15),
		func() -> String: return "Close the garage door" if sim.door_open else "Open the garage door (cools the room)",
		func() -> String: return sim.toggle_door())
	door_spot.position = Vector3(1.75, 1.3, 2.92)
	add_child(door_spot)

	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0, 2.6, -1.4)
	lamp.omni_range = 5.0
	lamp.light_energy = 0.7
	lamp.light_color = Color("fff1da")
	add_child(lamp)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-60, 25, 0)
	sun.light_energy = 0.9
	add_child(sun)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("101214")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("aab4c0")
	environment.ambient_light_energy = 0.6
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	# Metallic props are black without something to reflect; the sky is never visible.
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("d8dde3")
	sky_material.sky_horizon_color = Color("9aa0a8")
	sky_material.ground_horizon_color = Color("7a7f86")
	sky_material.ground_bottom_color = Color("4a4e54")
	var sky := Sky.new()
	sky.sky_material = sky_material
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	environment.sky = sky
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)


func _build_bench() -> void:
	Build3D.model(self, "res://assets/props/lab/prop_lab_workbench.glb", Vector3(0, 0, -2.4))
	_solid(Vector3(2.0, BENCH_TOP, 0.9), Vector3(0, BENCH_TOP * 0.5, -2.4))
	bench = BenchView.new()
	bench.position = Vector3(0.05, BENCH_TOP, -2.35)
	add_child(bench)
	bench.setup(sim)

	Build3D.box(self, Vector3(0.16, 0.16, 0.04), OUTLET, Color("e8e4da"))
	Build3D.label(self, "WALL OUTLET", OUTLET + Vector3(0, 0.14, 0.03), 0.045)
	outlet_spot = Hotspot.make(Vector3(0.24, 0.24, 0.12),
		func() -> String: return "Unplug the rig" if sim.plugged else "Plug the rig into the wall",
		func() -> String: return sim.toggle_cable())
	outlet_spot.position = OUTLET + Vector3(0, 0, 0.04)
	add_child(outlet_spot)

	Build3D.model(self, "res://assets/props/lab/prop_lab_power_panel.glb", Vector3(1.75, 0.95, -2.9))
	Build3D.label(self, "BREAKER", Vector3(1.75, 1.75, -2.85), 0.06)
	_breaker_light = Build3D.box(self, Vector3(0.05, 0.05, 0.02), Vector3(1.75, 1.67, -2.82), Color("2ecc71"))
	breaker_spot = Hotspot.make(Vector3(0.45, 0.7, 0.2),
		func() -> String: return "Reset the breaker" if sim.tripped else "Check the breaker",
		func() -> String: return sim.reset_breaker())
	breaker_spot.position = Vector3(1.75, 1.3, -2.85)
	add_child(breaker_spot)


func _build_shelf() -> void:
	for level in SHELF_LEVELS:
		Build3D.box(self, Vector3(0.45, 0.03, 2.0), Vector3(SHELF_X, level - 0.015, -0.6), Color("8a6a45"), true)
	for z: float in [-1.62, 0.42]:
		Build3D.box(self, Vector3(0.45, 1.8, 0.04), Vector3(SHELF_X, 0.9, z), Color("3a3f44"), true)
	Build3D.label(self, "PARTS SHELF", Vector3(SHELF_X, 1.95, -0.6), 0.1).rotation_degrees.y = 90.0
	return_spot = Hotspot.make(Vector3(0.45, 0.3, 2.0),
		func() -> String: return "" if sim.held == "" else "Put %s back on the shelf" % PartDB.display_name(sim.held),
		func() -> String: return sim.shelve())
	return_spot.position = Vector3(SHELF_X, 0.4, -0.6)
	add_child(return_spot)


func _build_desk() -> void:
	Build3D.model(self, "res://assets/props/lab/prop_lab_workbench.glb", Vector3(3.0, 0, -0.6), -90.0)
	_solid(Vector3(0.9, BENCH_TOP, 2.0), Vector3(3.0, BENCH_TOP * 0.5, -0.6))
	Build3D.model(self, "res://assets/props/lab/prop_lab_monitor_station.glb", Vector3(3.05, BENCH_TOP, -0.6), -90.0)
	Build3D.model(self, "res://assets/props/lab/prop_lab_chair.glb", Vector3(2.35, 0, 0.25), 70.0)
	Build3D.label(self, "COMPUTER", Vector3(3.0, 1.45, -0.6), 0.08).rotation_degrees.y = -90.0
	terminal_spot = Hotspot.make(Vector3(0.6, 0.5, 1.0),
		func() -> String: return "Use the computer (shop, training, exams)",
		func() -> String:
			terminal_requested.emit()
			return "")
	terminal_spot.position = Vector3(2.95, BENCH_TOP + 0.25, -0.6)
	add_child(terminal_spot)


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
	var index := 0
	for id: String in counts:
		var at := Vector3(SHELF_X, SHELF_LEVELS[index / PER_LEVEL], -1.45 + 0.28 * (index % PER_LEVEL))
		var holder := Node3D.new()
		holder.position = at + Vector3(0, 0.1, 0)
		holder.rotation_degrees.y = 90.0
		_shelf.add_child(holder)
		var node := Build3D.part(holder, id)
		node.scale = Vector3.ONE * 1.5
		if PartDB.category(id) == "mobo":
			node.rotation_degrees.y = 90.0
			node.scale = Vector3.ONE
		if int(counts[id]) > 1:
			var tag := Build3D.label(_shelf, "x%d" % counts[id], at + Vector3(0.2, 0.05, 0.09), 0.045)
			tag.rotation_degrees.y = 90.0
		var spot := Hotspot.make(Vector3(0.4, 0.22, 0.25),
			func() -> String: return "Pick up %s" % PartDB.display_name(id) if sim.held == "" else "",
			func() -> String: return sim.take(id))
		spot.position = at + Vector3(0, 0.11, 0)
		_shelf.add_child(spot)
		spot.refresh()
		shelf_spots[id] = spot
		index += 1


## A sagging cable from the wall outlet to the PSU while plugged in.
func _refresh_cable() -> void:
	for child in _cable.get_children():
		child.queue_free()
	if not sim.plugged:
		return
	var from := OUTLET + Vector3(0, 0, 0.04)
	var to := bench.slot_position("psu") + Vector3(0, 0, -0.16)
	var sag := (from + to) * 0.5 + Vector3(0, -0.22, 0.05)
	var previous := from
	for i in range(1, 17):
		var t := i / 16.0
		var point := from.lerp(sag, t).lerp(sag.lerp(to, t), t)
		var segment := Build3D.box(_cable, Vector3(0.018, 0.018, previous.distance_to(point) + 0.006), (previous + point) * 0.5, Color("16181a"))
		segment.look_at_from_position(segment.position, point, Vector3.UP)
		previous = point
