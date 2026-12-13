class_name DevPalace
extends Node3D

var primary_rig: PCRig
var secondary_rig: PCRig
var desk_monitor: GarageInteractables.DeskMonitor
var garage_router: InfraProps.NetworkRouterProp
var wall_outlets: Array[GarageInteractables.WallOutlet] = []

var player: PlayerController
var power_thermal_sim: PowerThermalSim
var ai_manager: AIManager
var ollama_bridge: OllamaBridge
var ai_empire_os: AIEmpireOS
var player_hud: PlayerHUD
var pc_workbench_mode: PCWorkbenchMode
var pc_build_overlay: PCBuildOverlay

var _pad_items: Array[Dictionary] = []

func _ready() -> void:
	_build_studio_environment()
	_build_studio_floor_and_walls()
	_build_station_1_pc_lab()
	_build_parts_gallery()
	_build_station_2_cable_lab()
	_build_station_3_enterprise_showcase()
	_build_station_4_ai_terminal()
	_build_station_5_server_rack_bay()
	_build_station_6_props_gallery()
	_build_station_7_audio_board()
	_wire_systems()
	_build_dev_banner()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		var kc := (event as InputEventKey).keycode
		if kc == KEY_F1:
			reset_station_1()
			get_viewport().set_input_as_handled()
		elif kc == KEY_F9:
			get_tree().change_scene_to_file("res://scenes/main.tscn")
			get_viewport().set_input_as_handled()

func _build_studio_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.14, 0.19, 0.27)
	sky_mat.sky_horizon_color = Color(0.28, 0.34, 0.42)
	sky_mat.ground_bottom_color = Color(0.08, 0.09, 0.11)
	sky_mat.ground_horizon_color = Color(0.20, 0.23, 0.28)
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.68, 0.76)
	env.ambient_light_energy = 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.85
	env.glow_enabled = false

	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun1 := DirectionalLight3D.new()
	sun1.rotation_degrees = Vector3(-52.0, 32.0, 0.0)
	sun1.light_energy = 0.78
	sun1.light_color = Color(1.0, 0.97, 0.93)
	sun1.shadow_enabled = true
	add_child(sun1)

	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-35.0, -145.0, 0.0)
	fill.light_energy = 0.24
	fill.light_color = Color(0.78, 0.86, 1.0)
	add_child(fill)

func _build_studio_floor_and_walls() -> void:
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.24, 0.26, 0.30)
	floor_mat.roughness = 0.88
	_add_static_box("StudioFloor", Vector3(0.0, -0.1, 1.5), Vector3(36.0, 0.2, 30.0), floor_mat)

	var grid_mat := StandardMaterial3D.new()
	grid_mat.albedo_color = Color(0.32, 0.36, 0.42)
	grid_mat.roughness = 0.85
	for gx in range(-16, 17, 2):
		_add_static_box("GridX_%d" % gx, Vector3(float(gx), 0.002, 1.5), Vector3(0.03, 0.004, 28.0), grid_mat, false)
	for gz in range(-12, 15, 2):
		_add_static_box("GridZ_%d" % gz, Vector3(0.0, 0.002, float(gz)), Vector3(34.0, 0.004, 0.03), grid_mat, false)

	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.32, 0.35, 0.40)
	wall_mat.roughness = 0.90
	_add_static_box("NorthWall", Vector3(0.0, 2.5, -13.5), Vector3(36.0, 5.0, 0.3), wall_mat)
	_add_static_box("SouthWall", Vector3(0.0, 2.5, 16.5), Vector3(36.0, 5.0, 0.3), wall_mat)
	_add_static_box("WestWall", Vector3(-18.0, 2.5, 1.5), Vector3(0.3, 5.0, 30.0), wall_mat)
	_add_static_box("EastWall", Vector3(18.0, 2.5, 1.5), Vector3(0.3, 5.0, 30.0), wall_mat)

func _build_station_1_pc_lab() -> void:
	var bench_z := -3.2
	var bench_y := 0.80
	_add_zone_label("STATION 1: PC BUILDING LAB (PHASE 1)", Vector3(0.0, 2.55, bench_z - 0.55), Color(0.12, 0.45, 0.88), 52)

	var top_mat := StandardMaterial3D.new()
	top_mat.albedo_color = Color(0.52, 0.38, 0.25)
	top_mat.roughness = 0.65
	var leg_mat := StandardMaterial3D.new()
	leg_mat.albedo_color = Color(0.18, 0.20, 0.24)
	leg_mat.metallic = 0.55

	_add_static_box("LabWorkbenchTop", Vector3(0.0, bench_y - 0.03, bench_z), Vector3(3.6, 0.06, 1.1), top_mat)
	for lx in [-1.65, 1.65]:
		for lz in [bench_z - 0.45, bench_z + 0.45]:
			_add_static_box("LabBenchLeg", Vector3(lx, (bench_y - 0.06) * 0.5, lz), Vector3(0.08, bench_y - 0.06, 0.08), leg_mat)

	# Backboard for Power Outlets & Router
	var board_mat := StandardMaterial3D.new()
	board_mat.albedo_color = Color(0.22, 0.24, 0.28)
	_add_static_box("LabBackboard", Vector3(0.0, bench_y + 0.48, bench_z - 0.52), Vector3(3.4, 0.90, 0.05), board_mat)

	for ox in [-0.25, 0.25]:
		var outlet := GarageInteractables.WallOutlet.new()
		outlet.position = Vector3(ox, bench_y + 0.36, bench_z - 0.48)
		add_child(outlet)
		wall_outlets.append(outlet)

	garage_router = InfraProps.NetworkRouterProp.new()
	garage_router.position = Vector3(-1.15, bench_y + 0.02, bench_z - 0.35)
	add_child(garage_router)

	# Primary & Secondary Empty PC Rigs
	primary_rig = PCRig.new()
	primary_rig.name = "DevPCRig_Mid"
	primary_rig.rig_id = "dev_rig_1"
	add_child(primary_rig)
	primary_rig.position = Vector3(-0.48, bench_y, bench_z + 0.04)
	primary_rig.install_part_by_id("case_stanza_mid")

	secondary_rig = PCRig.new()
	secondary_rig.name = "DevPCRig_Scrap"
	secondary_rig.rig_id = "dev_rig_2"
	add_child(secondary_rig)
	secondary_rig.position = Vector3(0.65, bench_y, bench_z + 0.04)
	secondary_rig.install_part_by_id("case_stanza_scrap")

	# Reset Pedestal beside workbench
	var reset_ped := _DevResetPedestal.new()
	reset_ped.palace = self
	reset_ped.position = Vector3(2.25, 0.0, bench_z + 0.2)
	add_child(reset_ped)

func _build_parts_gallery() -> void:
	var table_mat := StandardMaterial3D.new()
	table_mat.albedo_color = Color(0.26, 0.29, 0.34)
	table_mat.roughness = 0.78

	# Left Parts Table (Motherboards, CPUs, Coolers, RAM, SSDs)
	_add_static_box("PartsTableLeft", Vector3(-3.3, 0.38, -2.5), Vector3(1.5, 0.76, 3.6), table_mat)
	_add_zone_label("CORE PARTS GALLERY", Vector3(-3.3, 1.45, -2.5), Color(0.15, 0.45, 0.85), 34)

	var left_parts := [
		["mobo_plinth_b1", Vector3(-3.65, 0.79, -3.9), Vector3(0.0, 0.0, 90.0)],
		["mobo_plinth_duo", Vector3(-3.00, 0.79, -3.9), Vector3(0.0, 0.0, 90.0)],
		["cpu_scrap_core", Vector3(-3.65, 0.80, -3.2), Vector3.ZERO],
		["cpu_workhorse_8", Vector3(-3.00, 0.80, -3.2), Vector3.ZERO],
		["cooler_stock", Vector3(-3.65, 0.80, -2.6), Vector3.ZERO],
		["cooler_tower_dual", Vector3(-3.00, 0.83, -2.6), Vector3.ZERO],
		["ram_tally_4", Vector3(-3.65, 0.79, -2.0), Vector3(0.0, 90.0, 90.0)],
		["ram_tally_8", Vector3(-3.35, 0.79, -2.0), Vector3(0.0, 90.0, 90.0)],
		["ram_tally_16", Vector3(-3.05, 0.79, -2.0), Vector3(0.0, 90.0, 90.0)],
		["ram_tally_32", Vector3(-2.75, 0.79, -2.0), Vector3(0.0, 90.0, 90.0)],
		["ssd_burrow_250", Vector3(-3.55, 0.79, -1.3), Vector3(0.0, 0.0, 90.0)],
		["ssd_burrow_1tb", Vector3(-3.00, 0.79, -1.3), Vector3(0.0, 0.0, 90.0)]
	]
	for p in left_parts:
		_create_replenishing_pad(str(p[0]), p[1], p[2])

	# Right Parts Table (GPUs, PSUs, Case Fan, Cables, Extra Case)
	_add_static_box("PartsTableRight", Vector3(3.3, 0.38, -2.5), Vector3(1.5, 0.76, 3.6), table_mat)
	_add_zone_label("GPUS, PSUS & CABLES", Vector3(3.3, 1.45, -2.5), Color(0.85, 0.45, 0.12), 34)

	var right_parts := [
		["gpu_varro_spark", Vector3(2.95, 0.80, -3.9), Vector3(0.0, 0.0, 90.0)],
		["gpu_varro_pulse4", Vector3(3.60, 0.80, -3.9), Vector3(0.0, 0.0, 90.0)],
		["gpu_varro_surge12", Vector3(2.95, 0.80, -3.3), Vector3(0.0, 0.0, 90.0)],
		["gpu_varro_apex40", Vector3(3.60, 0.80, -3.3), Vector3(0.0, 0.0, 90.0)],
		["psu_hearth_300", Vector3(2.95, 0.81, -2.6), Vector3.ZERO],
		["psu_hearth_650", Vector3(3.60, 0.81, -2.6), Vector3.ZERO],
		["psu_hearth_1200", Vector3(2.95, 0.81, -2.0), Vector3.ZERO],
		["fan_breeze_120", Vector3(3.60, 0.82, -2.0), Vector3.ZERO],
		["cable_power_std", Vector3(2.95, 0.79, -1.4), Vector3.ZERO],
		["cable_net_std", Vector3(3.60, 0.79, -1.4), Vector3.ZERO],
		["case_stanza_mid", Vector3(3.30, 0.77, -0.95), Vector3.ZERO]
	]
	for p in right_parts:
		_create_replenishing_pad(str(p[0]), p[1], p[2])

func _create_replenishing_pad(part_id: String, pos: Vector3, rot_deg: Vector3) -> void:
	var item := HardwareItem.new()
	item.part_id = part_id
	item.start_frozen_on_table = true
	add_child(item)
	item.global_position = pos
	item.rotation_degrees = rot_deg
	item.picked_up_from_pad.connect(func(_picked: HardwareItem):
		get_tree().create_timer(1.0).timeout.connect(func():
			if is_inside_tree():
				_create_replenishing_pad(part_id, pos, rot_deg)
		)
	)
	_pad_items.append({"part_id": part_id, "pos": pos, "rot": rot_deg})

func _build_station_2_cable_lab() -> void:
	_add_zone_label("STATION 2: CABLE PHYSICS LAB (PHASE 2)", Vector3(-7.5, 2.2, -1.0), Color(0.20, 0.55, 0.88), 36)
	var ped_mat := StandardMaterial3D.new()
	ped_mat.albedo_color = Color(0.28, 0.31, 0.36)
	ped_mat.roughness = 0.80
	_add_static_box("CableBench", Vector3(-7.5, 0.40, -1.0), Vector3(2.2, 0.80, 1.0), ped_mat)

	var strip := InfraProps.PowerStripProp.new()
	strip.position = Vector3(-7.9, 0.81, -1.0)
	add_child(strip)

	var sw := InfraProps.NetworkSwitchProp.new()
	sw.position = Vector3(-7.1, 0.81, -1.0)
	add_child(sw)

	_create_replenishing_pad("cable_power_long", Vector3(-7.9, 0.84, -0.70), Vector3.ZERO)
	_create_replenishing_pad("cable_net_long", Vector3(-7.1, 0.84, -0.70), Vector3.ZERO)

func _build_station_3_enterprise_showcase() -> void:
	_add_zone_label("STATION 3: RACKS & DATA CENTER ASSETS (PHASE 3)", Vector3(7.5, 2.8, -1.0), Color(0.18, 0.62, 0.48), 36)
	var models := [
		["rack_corbel_n4", Vector3(6.8, 0.0, -3.0), "Corbel N4 42U Rack"],
		["ac_gale_glacier_30", Vector3(8.4, 0.0, -3.0), "Gale Glacier 30 AC"],
		["cooling_brightwire_cdu", Vector3(6.8, 0.0, -0.4), "Brightwire Liquid CDU"],
		["open_frame_rig", Vector3(8.4, 0.0, -0.4), "Open-Frame Multi-GPU Rig"],
		["server_node_4u_gpu", Vector3(6.8, 0.85, 1.8), "4U Multi-GPU AI Blade"],
		["server_node_1u", Vector3(8.4, 0.85, 1.8), "1U Compute Blade"]
	]
	var plinth_mat := StandardMaterial3D.new()
	plinth_mat.albedo_color = Color(0.28, 0.31, 0.36)
	plinth_mat.roughness = 0.80
	for m in models:
		var path := "res://assets/models/%s.glb" % str(m[0])
		if ResourceLoader.exists(path):
			var sc := ResourceLoader.load(path) as PackedScene
			if sc != null:
				var inst := sc.instantiate() as Node3D
				if inst != null:
					inst.position = m[1]
					add_child(inst)
					if float(m[1].y) > 0.1:
						_add_static_box("Plinth_%s" % str(m[0]), Vector3(m[1].x, 0.40, m[1].z), Vector3(0.9, 0.80, 0.9), plinth_mat)
					_add_zone_label(str(m[2]), Vector3(m[1].x, 2.35 if float(m[1].y) < 0.1 else 1.35, m[1].z), Color(0.84, 0.90, 0.96), 26)

func _build_station_4_ai_terminal() -> void:
	_add_zone_label("STATION 4: AI TRAINING TERMINAL (PHASE 4)", Vector3(-3.2, 2.0, 3.6), Color(0.55, 0.30, 0.85), 34)
	var desk_mat := StandardMaterial3D.new()
	desk_mat.albedo_color = Color(0.28, 0.31, 0.36)
	desk_mat.roughness = 0.80
	_add_static_box("AIDesk", Vector3(-3.2, 0.39, 3.6), Vector3(1.4, 0.78, 0.8), desk_mat)

	desk_monitor = GarageInteractables.DeskMonitor.new()
	desk_monitor.linked_rig = primary_rig
	desk_monitor.position = Vector3(-3.2, 0.78, 3.6)
	desk_monitor.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	add_child(desk_monitor)

func _build_station_5_server_rack_bay() -> void:
	_add_zone_label("STATION 5: IMPORTED SERVER RACKS & MODULES (STAGING — FUTURE BUILDABLES)", Vector3(10.0, 3.1, 8.8), Color(0.12, 0.58, 0.45), 36)
	var tile_path := "res://assets/props/server_racks/datacenter_floor_tile.glb"
	for tx in [7.0, 9.0, 11.0, 13.0]:
		for tz in [7.0, 9.0, 11.0]:
			_spawn_showcase_glb(tile_path, Vector3(tx, 0.0, tz), Vector3.ZERO, "", 0.0)

	var rack_items := [
		["rack_open_door_42u", Vector3(7.0, 0.06, 7.2), "42U Open-Door Rack"],
		["rack_enclosed_42u", Vector3(9.1, 0.06, 7.2), "42U Enclosed Rack"],
		["rack_open_frame_42u", Vector3(11.2, 0.06, 7.2), "42U Open-Frame Rack"],
		["rack_half_cabinet", Vector3(13.3, 0.06, 7.2), "Half-Height Rack"],
	]
	for item in rack_items:
		_spawn_showcase_glb("res://assets/props/server_racks/%s.glb" % str(item[0]), item[1], Vector3(0.0, 180.0, 0.0), str(item[2]), 2.25)

	var plinth_mat := StandardMaterial3D.new()
	plinth_mat.albedo_color = Color(0.28, 0.31, 0.36)
	plinth_mat.roughness = 0.80
	var stack_items := [
		["server_stack_4u_pack", Vector3(6.5, 0.46, 11.0), "4U Server Stack"],
		["server_stack_2u_pack", Vector3(8.3, 0.46, 11.0), "2U Server Stack"],
		["server_stack_1u_pack", Vector3(10.1, 0.46, 11.0), "1U Server Stack"],
		["server_kvm_console", Vector3(11.9, 0.46, 11.0), "Rack KVM Console"],
		["server_blade_enclosure", Vector3(13.7, 0.46, 11.0), "Blade Enclosure"],
	]
	for item in stack_items:
		var pos: Vector3 = item[1]
		_add_static_box("RackPlinth_%s" % str(item[0]), Vector3(pos.x, 0.26, pos.z), Vector3(1.1, 0.40, 1.1), plinth_mat)
		_spawn_showcase_glb("res://assets/props/server_racks/%s.glb" % str(item[0]), pos, Vector3(0.0, 180.0, 0.0), str(item[2]), 1.15)

func _build_station_6_props_gallery() -> void:
	_add_zone_label("STATION 6: GARAGE & SERVER-ROOM PROPS GALLERY (STAGING)", Vector3(-5.0, 3.6, -10.0), Color(0.20, 0.50, 0.85), 36)
	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.30, 0.33, 0.38)
	wall_mat.roughness = 0.88
	_add_static_box("PropsDisplayWall", Vector3(-7.5, 1.6, -11.6), Vector3(10.0, 3.2, 0.20), wall_mat)

	var wall_props := [
		["prop_electric_box", Vector3(-11.2, 1.15, -11.42), Vector3.ZERO, "Breaker Box", 0.90],
		["prop_electric_box_switcher", Vector3(-9.8, 1.35, -11.45), Vector3.ZERO, "Breaker Switch", 0.45],
		["prop_light_switch", Vector3(-8.6, 1.30, -11.48), Vector3.ZERO, "Light Switch", 0.30],
		["prop_keycard_lock", Vector3(-7.4, 1.30, -11.46), Vector3.ZERO, "Keycard Lock", 0.32],
		["prop_keypad_lock", Vector3(-6.2, 1.30, -11.46), Vector3.ZERO, "Keypad Lock", 0.34],
		["prop_cage_light", Vector3(-4.8, 2.35, -11.40), Vector3.ZERO, "Cage Light", 0.35],
		["prop_cctv_camera", Vector3(-3.4, 2.55, -11.35), Vector3.ZERO, "CCTV Camera", 0.40],
		["prop_fluorescent_lamp", Vector3(-7.5, 2.95, -11.25), Vector3.ZERO, "Fluorescent Lamp", 0.30],
		["prop_air_ducts", Vector3(0.5, 2.85, -11.20), Vector3.ZERO, "HVAC Air Ducts", 0.55],
	]
	for p in wall_props:
		_spawn_showcase_glb("res://assets/props/%s.glb" % str(p[0]), p[1], p[2], str(p[3]), float(p[4]))

	var floor_props := [
		["prop_metal_door", Vector3(-12.0, 0.0, -8.8), Vector3.ZERO, "Metal Door", 2.30],
		["prop_storage_shelf", Vector3(-9.8, 0.0, -8.8), Vector3.ZERO, "Storage Shelf", 2.15],
		["prop_pallet", Vector3(-7.0, 0.0, -8.8), Vector3.ZERO, "Pallet", 0.50],
		["prop_crate_01", Vector3(-4.6, 0.0, -8.8), Vector3.ZERO, "Crate 01", 0.85],
		["prop_crate_02", Vector3(-2.8, 0.0, -8.8), Vector3.ZERO, "Crate 02", 0.60],
	]
	for p in floor_props:
		_spawn_showcase_glb("res://assets/props/%s.glb" % str(p[0]), p[1], p[2], str(p[3]), float(p[4]))

	var table_mat := StandardMaterial3D.new()
	table_mat.albedo_color = Color(0.28, 0.31, 0.36)
	table_mat.roughness = 0.80
	_add_static_box("SmallPropsTable", Vector3(2.5, 0.39, -9.2), Vector3(2.2, 0.78, 0.9), table_mat)
	_spawn_showcase_glb("res://assets/props/prop_cctv_monitor.glb", Vector3(2.0, 0.78, -9.2), Vector3.ZERO, "CCTV Monitor", 0.55)
	_spawn_showcase_glb("res://assets/props/prop_security_card.glb", Vector3(3.0, 0.78, -9.2), Vector3.ZERO, "Security Card", 0.25)

func _build_station_7_audio_board() -> void:
	_add_zone_label("STATION 7: AUDIO SOUND BOARD (78 SFX — PRESS [E] TO AUDITION)", Vector3(-8.0, 2.2, 8.5), Color(0.85, 0.45, 0.12), 36)
	var boards := [
		["Build & Snap", "res://assets/audio/build", Vector3(-12.0, 0.0, 8.5), Color(0.22, 0.72, 1.0)],
		["Power & Fans", "res://assets/audio/power", Vector3(-10.0, 0.0, 8.5), Color(0.95, 0.62, 0.15)],
		["UI & Beeps", "res://assets/audio/ui", Vector3(-8.0, 0.0, 8.5), Color(0.30, 0.88, 0.55)],
		["Footsteps", "res://assets/audio/footsteps", Vector3(-6.0, 0.0, 8.5), Color(0.75, 0.55, 0.95)],
		["Doors & Locks", "res://assets/audio/doors", Vector3(-4.0, 0.0, 8.5), Color(0.95, 0.38, 0.32)],
	]
	for b in boards:
		var ped := _DevAudioPedestal.new()
		ped.category_name = str(b[0])
		ped.audio_folder = str(b[1])
		ped.accent_color = b[3]
		ped.position = b[2]
		add_child(ped)

func _spawn_showcase_glb(path: String, pos: Vector3, rot_deg: Vector3, label_text: String, label_y_offset: float) -> void:
	if not ResourceLoader.exists(path):
		return
	var sc := ResourceLoader.load(path) as PackedScene
	if sc == null:
		return
	var inst := sc.instantiate() as Node3D
	if inst == null:
		return
	inst.position = pos
	inst.rotation_degrees = rot_deg
	add_child(inst)
	if label_text != "":
		_add_zone_label(label_text, pos + Vector3(0.0, label_y_offset, 0.0), Color(0.84, 0.90, 0.96), 24)

func _wire_systems() -> void:
	power_thermal_sim = PowerThermalSim.new()
	power_thermal_sim.name = "PowerThermalSim"
	add_child(power_thermal_sim)

	ai_manager = AIManager.new()
	ai_manager.name = "AIManager"
	add_child(ai_manager)

	ollama_bridge = OllamaBridge.new()
	ollama_bridge.name = "OllamaBridge"
	add_child(ollama_bridge)

	player = PlayerController.new()
	player.name = "PlayerController"
	player.position = Vector3(0.0, 0.1, 0.4)
	add_child(player)

	ai_empire_os = AIEmpireOS.new()
	ai_empire_os.name = "AIEmpireOS"
	add_child(ai_empire_os)
	ai_empire_os.setup(ai_manager, ollama_bridge)

	player_hud = PlayerHUD.new()
	player_hud.name = "PlayerHUD"
	add_child(player_hud)
	player_hud.setup(player)

	pc_workbench_mode = PCWorkbenchMode.new()
	pc_workbench_mode.name = "PCWorkbenchMode"
	add_child(pc_workbench_mode)
	pc_workbench_mode.setup(player)

	pc_build_overlay = PCBuildOverlay.new()
	pc_build_overlay.name = "PCBuildOverlay"
	add_child(pc_build_overlay)
	pc_build_overlay.setup(player, pc_workbench_mode)

	GameEvents.part_ordered.connect(func(part_id: String):
		var box := DeliveryBox.new()
		box.part_id = part_id
		box.position = Vector3(0.0, 0.4, 1.5)
		add_child(box)
	)

func _build_dev_banner() -> void:
	var cl := CanvasLayer.new()
	cl.layer = 12
	add_child(cl)

	var panel := PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.offset_left = -280.0
	panel.offset_right = 280.0
	panel.offset_top = 8.0
	panel.offset_bottom = 38.0
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.10, 0.16, 0.84)
	sb.border_color = Color(0.25, 0.72, 1.0, 0.8)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(6)
	panel.add_theme_stylebox_override("panel", sb)
	cl.add_child(panel)

	var lbl := Label.new()
	lbl.text = "DEV PALACE — STATIONS 1-7: LAB · CABLES · RACKS · PROPS · AUDIO BOARD  |  [F1] Reset PCs  |  [F9] Garage"
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_color_override("font_color", Color(0.35, 0.94, 1.0))
	lbl.add_theme_font_size_override("font_size", 12)
	panel.add_child(lbl)

func reset_station_1() -> void:
	if primary_rig != null:
		primary_rig.reset_to_empty("case_stanza_mid")
	if secondary_rig != null:
		secondary_rig.reset_to_empty("case_stanza_scrap")
	GameEvents.notification_pushed.emit("Station 1 PCs reset to empty!", "info")

func _add_static_box(node_name: String, pos: Vector3, size: Vector3, mat: Material, with_col: bool = true) -> void:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	if with_col:
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		col.shape = box
		body.add_child(col)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	body.add_child(mi)
	add_child(body)

func _add_zone_label(text: String, pos: Vector3, col: Color, font_size: int) -> void:
	var lbl := Label3D.new()
	lbl.text = text
	lbl.position = pos
	lbl.font_size = font_size
	lbl.pixel_size = 0.004
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = col
	lbl.outline_size = 6
	add_child(lbl)


class _DevResetPedestal extends StaticBody3D:
	var palace: DevPalace = null

	func _ready() -> void:
		collision_layer = 3
		collision_mask = 1
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.45, 0.95, 0.45)
		col.shape = box
		col.position = Vector3(0.0, 0.475, 0.0)
		add_child(col)

		var ped := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.40, 0.90, 0.40)
		ped.mesh = pm
		ped.position = Vector3(0.0, 0.45, 0.0)
		var pmat := StandardMaterial3D.new()
		pmat.albedo_color = Color(0.18, 0.22, 0.28)
		ped.material_override = pmat
		add_child(ped)

		var btn := MeshInstance3D.new()
		var bm := CylinderMesh.new()
		bm.top_radius = 0.09
		bm.bottom_radius = 0.11
		bm.height = 0.05
		btn.mesh = bm
		btn.position = Vector3(0.0, 0.925, 0.0)
		var bmat := StandardMaterial3D.new()
		bmat.albedo_color = Color(0.95, 0.35, 0.22)
		bmat.emission_enabled = true
		bmat.emission = Color(0.95, 0.35, 0.22)
		bmat.emission_energy_multiplier = 1.4
		btn.material_override = bmat
		add_child(btn)

		var lbl := Label3D.new()
		lbl.text = "RESET PCs"
		lbl.position = Vector3(0.0, 1.15, 0.0)
		lbl.font_size = 28
		lbl.pixel_size = 0.0025
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.modulate = Color(1.0, 0.45, 0.30)
		add_child(lbl)

	func get_interaction_prompt(_player: Node = null) -> String:
		return "[E] Reset Station 1 PCs to Empty"

	func interact(_player: Node = null) -> void:
		if palace != null:
			palace.reset_station_1()


class _DevAudioPedestal extends StaticBody3D:
	var category_name: String = "Audio"
	var audio_folder: String = ""
	var accent_color: Color = Color(0.25, 0.75, 1.0)

	var _clips: Array[String] = []
	var _clip_index: int = 0
	var _player3d: AudioStreamPlayer3D = null
	var _status_lbl: Label3D = null
	var _btn_mat: StandardMaterial3D = null

	func _ready() -> void:
		collision_layer = 3
		collision_mask = 1
		_scan_clips()

		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.55, 0.95, 0.55)
		col.shape = box
		col.position = Vector3(0.0, 0.475, 0.0)
		add_child(col)

		var ped := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.46, 0.90, 0.46)
		ped.mesh = pm
		ped.position = Vector3(0.0, 0.45, 0.0)
		var pmat := StandardMaterial3D.new()
		pmat.albedo_color = Color(0.16, 0.19, 0.24)
		pmat.metallic = 0.4
		pmat.roughness = 0.5
		ped.material_override = pmat
		add_child(ped)

		var btn := MeshInstance3D.new()
		var bm := CylinderMesh.new()
		bm.top_radius = 0.10
		bm.bottom_radius = 0.12
		bm.height = 0.05
		btn.mesh = bm
		btn.position = Vector3(0.0, 0.925, 0.0)
		_btn_mat = StandardMaterial3D.new()
		_btn_mat.albedo_color = accent_color
		_btn_mat.emission_enabled = true
		_btn_mat.emission = accent_color
		_btn_mat.emission_energy_multiplier = 1.2
		btn.material_override = _btn_mat
		add_child(btn)

		var title_lbl := Label3D.new()
		title_lbl.text = "%s (%d)" % [category_name, _clips.size()]
		title_lbl.position = Vector3(0.0, 1.28, 0.0)
		title_lbl.font_size = 28
		title_lbl.pixel_size = 0.0025
		title_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		title_lbl.modulate = accent_color
		title_lbl.outline_size = 6
		add_child(title_lbl)

		_status_lbl = Label3D.new()
		_status_lbl.text = _clips[0].get_file() if not _clips.is_empty() else "(empty)"
		_status_lbl.position = Vector3(0.0, 1.12, 0.0)
		_status_lbl.font_size = 20
		_status_lbl.pixel_size = 0.0025
		_status_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_status_lbl.modulate = Color(0.90, 0.94, 0.98)
		_status_lbl.outline_size = 4
		add_child(_status_lbl)

		_player3d = AudioStreamPlayer3D.new()
		_player3d.max_distance = 12.0
		add_child(_player3d)

	func _scan_clips() -> void:
		_clips.clear()
		if audio_folder == "":
			return
		var da := DirAccess.open(audio_folder)
		if da == null:
			return
		var seen := {}
		da.list_dir_begin()
		var fname := da.get_next()
		while fname != "":
			if not da.current_is_dir():
				var clean := fname
				if clean.to_lower().ends_with(".remap"):
					clean = clean.substr(0, clean.length() - 6)
				if clean.to_lower().ends_with(".ogg") and not seen.has(clean):
					seen[clean] = true
					_clips.append("%s/%s" % [audio_folder, clean])
			fname = da.get_next()
		da.list_dir_end()
		_clips.sort()

	func get_interaction_prompt(_player: Node = null) -> String:
		if _clips.is_empty():
			return "%s (no clips)" % category_name
		var clip_name := _clips[_clip_index].get_file()
		return "[E] Play %s (%d/%d: %s)" % [category_name, _clip_index + 1, _clips.size(), clip_name]

	func interact(_player: Node = null) -> void:
		if _clips.is_empty() or _player3d == null:
			return
		var path := _clips[_clip_index]
		var stream := ResourceLoader.load(path) as AudioStream
		if stream == null:
			stream = AudioStreamOggVorbis.load_from_file(path)
		if stream != null:
			_player3d.stream = stream
			_player3d.play()
		var clip_name := path.get_file()
		if _status_lbl != null:
			_status_lbl.text = "%d/%d: %s" % [_clip_index + 1, _clips.size(), clip_name]
		if _btn_mat != null:
			_btn_mat.emission_energy_multiplier = 2.6
			get_tree().create_timer(0.18).timeout.connect(func():
				if is_instance_valid(_btn_mat):
					_btn_mat.emission_energy_multiplier = 1.2
			)
		GameEvents.notification_pushed.emit("SFX [%s]: %s" % [category_name, clip_name], "info")
		_clip_index = (_clip_index + 1) % _clips.size()
