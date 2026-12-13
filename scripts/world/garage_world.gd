class_name GarageWorld
extends Node3D

const ROOM_WIDTH := 8.0
const ROOM_DEPTH := 7.0
const ROOM_HEIGHT := 3.4

var primary_rig: Node = null
var desk_monitor: GarageInteractables.DeskMonitor = null
var breaker_box: GarageInteractables.CircuitBreakerBox = null
var garage_door: GarageInteractables.GarageDoor = null
var garage_router: InfraProps.NetworkRouterProp = null
var wall_outlets: Array[GarageInteractables.WallOutlet] = []

var _shop_light: OmniLight3D
var _fill_light: OmniLight3D
var _delivery_marker: Marker3D


func _ready() -> void:
	_build_environment()
	_build_room_shell()
	_build_lighting()
	_build_workbench_and_pc()
	_build_garage_interactables()
	_build_delivery_zone()
	GameEvents.breaker_state_changed.connect(_on_breaker_state_changed)


func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.24, 0.50, 0.86)
	sky_mat.sky_horizon_color = Color(0.68, 0.80, 0.92)
	sky_mat.ground_bottom_color = Color(0.25, 0.26, 0.28)
	sky_mat.ground_horizon_color = Color(0.55, 0.58, 0.62)
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_ACES

	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.name = "Sunlight"
	sun.rotation_degrees = Vector3(-48.0, 28.0, 0.0)
	sun.light_energy = 1.6
	sun.light_color = Color(1.0, 0.96, 0.88)
	sun.shadow_enabled = true
	add_child(sun)


func _build_room_shell() -> void:
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.32, 0.34, 0.36)
	floor_mat.roughness = 0.88

	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.62, 0.63, 0.61)
	wall_mat.roughness = 0.92

	var ceiling_mat := StandardMaterial3D.new()
	ceiling_mat.albedo_color = Color(0.40, 0.41, 0.43)
	ceiling_mat.roughness = 0.9

	var beam_mat := StandardMaterial3D.new()
	beam_mat.albedo_color = Color(0.20, 0.21, 0.24)
	beam_mat.metallic = 0.45
	beam_mat.roughness = 0.55

	# Concrete floor
	_add_static_box("ConcreteFloor", Vector3(0.0, -0.1, 0.0), Vector3(ROOM_WIDTH, 0.2, ROOM_DEPTH), floor_mat)

	# Driveway apron outside the garage door (Z = +3.5 to +11.5)
	var driveway_mat := StandardMaterial3D.new()
	driveway_mat.albedo_color = Color(0.48, 0.49, 0.50)
	driveway_mat.roughness = 0.92
	_add_static_box("DrivewayApron", Vector3(0.0, -0.12, 7.5), Vector3(10.0, 0.2, 8.0), driveway_mat)

	# Back wall (Z = -3.5)
	_add_static_box("BackWall", Vector3(0.0, ROOM_HEIGHT * 0.5, -ROOM_DEPTH * 0.5 - 0.1), Vector3(ROOM_WIDTH + 0.4, ROOM_HEIGHT, 0.2), wall_mat)

	# Left & Right walls (X = -4.0, +4.0)
	_add_static_box("LeftWall", Vector3(-ROOM_WIDTH * 0.5 - 0.1, ROOM_HEIGHT * 0.5, 0.0), Vector3(0.2, ROOM_HEIGHT, ROOM_DEPTH), wall_mat)
	_add_static_box("RightWall", Vector3(ROOM_WIDTH * 0.5 + 0.1, ROOM_HEIGHT * 0.5, 0.0), Vector3(0.2, ROOM_HEIGHT, ROOM_DEPTH), wall_mat)

	# Front wall with 3.6m x 2.55m opening for GarageDoor
	_add_static_box("FrontWallLeft", Vector3(-2.9, ROOM_HEIGHT * 0.5, ROOM_DEPTH * 0.5 + 0.1), Vector3(2.2, ROOM_HEIGHT, 0.2), wall_mat)
	_add_static_box("FrontWallRight", Vector3(2.9, ROOM_HEIGHT * 0.5, ROOM_DEPTH * 0.5 + 0.1), Vector3(2.2, ROOM_HEIGHT, 0.2), wall_mat)
	_add_static_box("FrontWallHeader", Vector3(0.0, 2.975, ROOM_DEPTH * 0.5 + 0.1), Vector3(3.6, 0.85, 0.2), wall_mat)

	# Ceiling & beams
	_add_static_box("Ceiling", Vector3(0.0, ROOM_HEIGHT + 0.1, 0.0), Vector3(ROOM_WIDTH + 0.4, 0.2, ROOM_DEPTH + 0.4), ceiling_mat)
	for z_beam in [-2.2, 0.0, 2.2]:
		_add_static_box("CeilingBeam_%s" % str(z_beam), Vector3(0.0, ROOM_HEIGHT - 0.09, z_beam), Vector3(ROOM_WIDTH, 0.18, 0.18), beam_mat)


func _build_lighting() -> void:
	var fixture_mat := StandardMaterial3D.new()
	fixture_mat.albedo_color = Color(0.95, 0.95, 0.92)
	fixture_mat.emission_enabled = true
	fixture_mat.emission = Color(1.0, 0.95, 0.85)
	fixture_mat.emission_energy_multiplier = 1.5

	var fixture := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(1.4, 0.06, 0.22)
	fixture.mesh = fm
	fixture.material_override = fixture_mat
	fixture.position = Vector3(0.0, ROOM_HEIGHT - 0.24, -0.4)
	add_child(fixture)

	_shop_light = OmniLight3D.new()
	_shop_light.name = "ShopLight"
	_shop_light.position = Vector3(0.0, ROOM_HEIGHT - 0.35, -0.4)
	_shop_light.light_energy = 2.6
	_shop_light.omni_range = 11.0
	_shop_light.light_color = Color(1.0, 0.96, 0.90)
	_shop_light.shadow_enabled = true
	add_child(_shop_light)

	_fill_light = OmniLight3D.new()
	_fill_light.name = "WorkbenchFillLight"
	_fill_light.position = Vector3(0.0, 2.1, -2.1)
	_fill_light.light_energy = 0.85
	_fill_light.omni_range = 5.5
	_fill_light.light_color = Color(0.85, 0.92, 1.0)
	add_child(_fill_light)


func _build_workbench_and_pc() -> void:
	var desk_z := -2.65
	var desk_top_y := 0.78

	var wood_mat := StandardMaterial3D.new()
	wood_mat.albedo_color = Color(0.45, 0.31, 0.20)
	wood_mat.roughness = 0.72

	var leg_mat := StandardMaterial3D.new()
	leg_mat.albedo_color = Color(0.16, 0.17, 0.20)
	leg_mat.metallic = 0.6

	# Workbench tabletop & legs (wide 2.8m x 1.0m for spacious PC build bay + parts tray)
	_add_static_box("WorkbenchTop", Vector3(0.05, desk_top_y - 0.03, desk_z), Vector3(2.8, 0.06, 1.0), wood_mat)
	for lx in [-1.25, 1.35]:
		for lz in [desk_z - 0.42, desk_z + 0.42]:
			_add_static_box("DeskLeg", Vector3(lx, (desk_top_y - 0.06) * 0.5, lz), Vector3(0.07, desk_top_y - 0.06, 0.07), leg_mat)

	# Mousepad & Keyboard props (far left)
	var pad_mat := StandardMaterial3D.new()
	pad_mat.albedo_color = Color(0.10, 0.11, 0.14)
	_add_static_box("Mousepad", Vector3(-0.82, desk_top_y + 0.004, desk_z + 0.20), Vector3(0.62, 0.008, 0.28), pad_mat)

	var kb_mat := StandardMaterial3D.new()
	kb_mat.albedo_color = Color(0.18, 0.20, 0.24)
	_add_static_box("Keyboard", Vector3(-0.82, desk_top_y + 0.016, desk_z + 0.18), Vector3(0.38, 0.022, 0.14), kb_mat)

	# Starter PCRig in dedicated center Build Bay (open -X side facing left with >1.0m clearance from monitor)
	primary_rig = _instantiate_global_class("PCRig", [
		"res://scripts/hardware/pc_rig.gd",
		"res://scripts/world/pc_rig.gd"
	])
	if primary_rig != null:
		primary_rig.name = "StarterPCRig"
		primary_rig.add_to_group("pc_rigs")
		add_child(primary_rig)
		if primary_rig is Node3D:
			primary_rig.position = Vector3(0.25, desk_top_y, desk_z - 0.04)
			primary_rig.rotation_degrees = Vector3(0.0, 0.0, 0.0)

	# DeskMonitor (far left, clear of PC orbit camera)
	desk_monitor = GarageInteractables.DeskMonitor.new()
	desk_monitor.name = "DeskMonitor"
	desk_monitor.linked_rig = primary_rig
	desk_monitor.position = Vector3(-0.82, desk_top_y, desk_z - 0.18)
	add_child(desk_monitor)

	# Starter parts laid flat & frozen stably in organized Parts Tray on the right half of workbench
	var starter_layout := [
		["mobo_plinth_b1", Vector3(0.76, desk_top_y + 0.03, desk_z - 0.24), Vector3(0.0, 0.0, 90.0)],
		["cpu_scrap_core", Vector3(1.12, desk_top_y + 0.04, desk_z - 0.30), Vector3.ZERO],
		["cooler_stock", Vector3(1.12, desk_top_y + 0.04, desk_z - 0.10), Vector3.ZERO],
		["ram_tally_4", Vector3(0.76, desk_top_y + 0.03, desk_z + 0.02), Vector3(0.0, 90.0, 90.0)],
		["ssd_burrow_250", Vector3(1.12, desk_top_y + 0.03, desk_z + 0.08), Vector3(0.0, 0.0, 90.0)],
		["psu_hearth_300", Vector3(0.76, desk_top_y + 0.05, desk_z + 0.24), Vector3.ZERO],
		["gpu_varro_spark", Vector3(1.12, desk_top_y + 0.04, desk_z + 0.26), Vector3(0.0, 0.0, 90.0)],
		["cable_power_std", Vector3(-0.22, desk_top_y + 0.03, desk_z + 0.30), Vector3.ZERO],
		["cable_net_std", Vector3(-0.46, desk_top_y + 0.03, desk_z + 0.30), Vector3.ZERO]
	]
	for entry in starter_layout:
		_spawn_loose_part(str(entry[0]), entry[1], entry[2], true)


func _populate_starter_rig(rig: Node) -> void:
	var starter_parts := [
		"mobo_plinth_b1",
		"cpu_scrap_core",
		"ram_tally_4",
		"ssd_burrow_250",
		"psu_hearth_300"
	]
	for pid in starter_parts:
		if rig.has_method("install_part_by_id"):
			rig.install_part_by_id(pid)
		elif rig.has_method("install_part"):
			var item := _create_hardware_item(pid)
			if item != null:
				add_child(item)
				rig.install_part(item)


func _spawn_loose_part(part_id: String, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, frozen: bool = false) -> void:
	var item := _create_hardware_item(part_id)
	if item != null and item is Node3D:
		if frozen:
			item.set("start_frozen_on_table", true)
		add_child(item)
		item.global_position = pos
		item.rotation_degrees = rot_deg


func _create_hardware_item(part_id: String) -> Node:
	var item := _instantiate_global_class("HardwareItem", [
		"res://scripts/hardware/hardware_item.gd",
		"res://scripts/world/hardware_item.gd"
	])
	if item == null:
		return null
	if item.has_method("setup"):
		item.setup(part_id)
	else:
		item.set("part_id", part_id)
	return item


func _build_garage_interactables() -> void:
	# CircuitBreakerBox on left wall
	breaker_box = GarageInteractables.CircuitBreakerBox.new()
	breaker_box.name = "CircuitBreakerBox"
	breaker_box.position = Vector3(-ROOM_WIDTH * 0.5 + 0.07, 1.45, -0.5)
	breaker_box.rotation_degrees = Vector3(0.0, 90.0, 0.0)
	add_child(breaker_box)

	# 2 WallOutlets behind workbench on back wall
	for x_pos in [0.55, 1.10]:
		var outlet := GarageInteractables.WallOutlet.new()
		outlet.name = "WallOutlet_%s" % str(x_pos)
		outlet.position = Vector3(x_pos, 0.95, -ROOM_DEPTH * 0.5 + 0.02)
		add_child(outlet)
		wall_outlets.append(outlet)

	# Wall label for outlets
	_add_wall_label("POWER 15A", Vector3(0.82, 1.18, -ROOM_DEPTH * 0.5 + 0.03), Color(1.0, 0.72, 0.22))

	# Garage Router mounted on small shelf on back wall above desk
	var shelf_mat := StandardMaterial3D.new()
	shelf_mat.albedo_color = Color(0.28, 0.22, 0.16)
	_add_static_box("RouterShelf", Vector3(-0.92, 1.24, -ROOM_DEPTH * 0.5 + 0.12), Vector3(0.55, 0.03, 0.24), shelf_mat)
	garage_router = InfraProps.NetworkRouterProp.new()
	garage_router.name = "GarageRouter"
	garage_router.position = Vector3(-0.92, 1.26, -ROOM_DEPTH * 0.5 + 0.12)
	add_child(garage_router)
	_add_wall_label("ROUTER (LAN)", Vector3(-0.92, 1.56, -ROOM_DEPTH * 0.5 + 0.05), Color(0.30, 0.86, 1.0))

	# GarageDoor on front wall
	garage_door = GarageInteractables.GarageDoor.new()
	garage_door.name = "GarageDoor"
	garage_door.position = Vector3(0.0, 0.0, ROOM_DEPTH * 0.5 + 0.06)
	add_child(garage_door)


func _build_delivery_zone() -> void:
	_delivery_marker = Marker3D.new()
	_delivery_marker.name = "DeliveryZone"
	_delivery_marker.position = Vector3(0.0, 0.42, 2.25)
	add_child(_delivery_marker)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.72, 0.15)
	mat.roughness = 0.8
	var pad := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(1.4, 0.012, 1.0)
	pad.mesh = pm
	pad.material_override = mat
	pad.position = Vector3(0.0, 0.006, 2.25)
	add_child(pad)


func _on_breaker_state_changed(tripped: bool, _cur: float, _max: float) -> void:
	if _shop_light != null:
		_shop_light.light_energy = 0.35 if tripped else 2.6
	if _fill_light != null:
		_fill_light.light_energy = 0.15 if tripped else 0.85


func _add_static_box(node_name: String, pos: Vector3, size: Vector3, mat: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	col.shape = box
	body.add_child(col)

	var mesh_inst := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	mesh_inst.mesh = box_mesh
	mesh_inst.material_override = mat
	body.add_child(mesh_inst)

	add_child(body)
	return body


func _instantiate_global_class(target_class: String, fallback_paths: Array[String]) -> Node:
	for entry in ProjectSettings.get_global_class_list():
		if str(entry.get("class", "")) == target_class:
			var script_res := load(str(entry.get("path", "")))
			if script_res != null and script_res.can_instantiate():
				return script_res.new()
	for path in fallback_paths:
		if ResourceLoader.exists(path):
			var script_res := load(path)
			if script_res != null and script_res.can_instantiate():
				return script_res.new()
	return null


func _add_wall_label(text: String, pos: Vector3, col: Color) -> void:
	var lbl := Label3D.new()
	lbl.text = text
	lbl.position = pos
	lbl.font_size = 36
	lbl.pixel_size = 0.0025
	lbl.modulate = col
	lbl.outline_size = 6
	add_child(lbl)


func get_primary_rig() -> Node:
	return primary_rig


func get_delivery_spawn_pos() -> Vector3:
	if _delivery_marker != null:
		return _delivery_marker.global_position
	return Vector3(0.0, 0.42, 2.25)
