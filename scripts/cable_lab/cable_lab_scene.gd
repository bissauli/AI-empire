class_name CableLabScene
extends Node3D

var feel: FeelConfig = null
var graph: ConnectionGraph = ConnectionGraph.new()
var controller: CableLabController = null
var hud: VSHUD = null
var debug_overlay: VSDebugOverlay = null
var diagnostics_panel: DiagnosticsPanel = null
var pause_menu: PauseMenu = null
var settings: PlayerSettings = PlayerSettings.new()
var vfx_director: VSVFXDirector = null
var dispenser: CLCableDispenser = null
var world_env: WorldEnvironment = null

var _station_nodes: Array[Node3D] = []


func _ready() -> void:
	feel = ResourceLoader.load("res://resources/config/default_feel_config.tres") as FeelConfig
	if feel == null:
		feel = FeelConfig.new()
	GameState.money = maxf(GameState.money, 500.0)

	_build_environment()
	_build_room_shell()

	vfx_director = VSVFXDirector.new()
	vfx_director.feel = feel
	add_child(vfx_director)

	hud = VSHUD.create_instance()
	add_child(hud)

	_build_stations()
	_build_dispenser_and_starter_cables()

	controller = CableLabController.new()
	controller.position = Vector3(0.0, 0.05, 2.0)
	add_child(controller)
	controller.setup(self, graph, hud, dispenser, feel)

	settings.load_settings()
	settings.apply_to_scene(get_tree(), feel)

	debug_overlay = VSDebugOverlay.new()
	add_child(debug_overlay)
	debug_overlay.setup(
		feel,
		null,
		null,
		func() -> void: controller.save_lab(),
		func() -> void: controller.load_lab(),
		func() -> void: reset_lab()
	)

	diagnostics_panel = DiagnosticsPanel.create_instance()
	add_child(diagnostics_panel)
	diagnostics_panel.closed.connect(_sync_overlay_state)

	pause_menu = PauseMenu.create_instance()
	add_child(pause_menu)
	pause_menu.setup(feel, settings, {
		"diagnostics": func() -> void: toggle_diagnostics(),
		"save": func() -> void: controller.save_lab(),
		"load": func() -> void: controller.load_lab(),
		"reset": func() -> void: reset_lab()
	})
	pause_menu.closed.connect(_sync_overlay_state)


func _is_any_overlay_open() -> bool:
	return (debug_overlay != null and debug_overlay.visible) or (diagnostics_panel != null and diagnostics_panel.visible) or (pause_menu != null and pause_menu.visible)


func _sync_overlay_state() -> void:
	if controller != null:
		controller.set_debug_overlay_open(_is_any_overlay_open())


func toggle_diagnostics() -> void:
	if diagnostics_panel == null:
		return
	diagnostics_panel.refresh(null, graph, [])
	diagnostics_panel.toggle_panel()
	_sync_overlay_state()


func toggle_pause() -> void:
	if pause_menu == null:
		return
	if diagnostics_panel != null and diagnostics_panel.visible:
		diagnostics_panel.close_panel()
	pause_menu.toggle_menu()
	_sync_overlay_state()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_debug"):
		if debug_overlay != null:
			debug_overlay.toggle_overlay()
			_sync_overlay_state()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed(&"toggle_diagnostics"):
		toggle_diagnostics()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed(&"toggle_pause"):
		toggle_pause()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		match (event as InputEventKey).keycode:
			KEY_ESCAPE:
				if diagnostics_panel != null and diagnostics_panel.visible:
					diagnostics_panel.close_panel()
					get_viewport().set_input_as_handled()
				elif pause_menu != null and pause_menu.visible:
					pause_menu.close_menu()
					get_viewport().set_input_as_handled()
				elif controller != null and controller.is_idle_for_pause() and not _is_any_overlay_open():
					toggle_pause()
					get_viewport().set_input_as_handled()
			KEY_F1:
				reset_lab()
				get_viewport().set_input_as_handled()
			KEY_F5:
				controller.save_lab()
				get_viewport().set_input_as_handled()
			KEY_F9:
				controller.load_lab()
				get_viewport().set_input_as_handled()


func reset_lab() -> void:
	get_tree().reload_current_scene()


func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var smat := ProceduralSkyMaterial.new()
	smat.sky_top_color = Color(0.42, 0.58, 0.78)
	smat.sky_horizon_color = Color(0.80, 0.85, 0.90)
	smat.ground_bottom_color = Color(0.25, 0.27, 0.30)
	smat.ground_horizon_color = Color(0.60, 0.64, 0.68)
	sky.sky_material = smat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = feel.glow_intensity > 0.01
	env.glow_intensity = feel.glow_intensity

	world_env = WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, 32.0, 0.0)
	sun.light_energy = 1.35
	sun.shadow_enabled = true
	add_child(sun)

	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-30.0, -145.0, 0.0)
	fill.light_energy = 0.50
	fill.light_color = Color(0.86, 0.92, 1.0)
	add_child(fill)


func _build_room_shell() -> void:
	var floor_mat := CableMaterialCache.get_mat(Color(0.72, 0.74, 0.78), 0.05, 0.80)
	_add_static_box(self, "Floor", Vector3(0.0, -0.1, 0.0), Vector3(14.0, 0.2, 12.0), floor_mat)
	var wall_mat := CableMaterialCache.get_mat(Color(0.82, 0.84, 0.88), 0.0, 0.88)
	_add_static_box(self, "BackWall", Vector3(0.0, 2.0, -3.5), Vector3(14.0, 4.0, 0.2), wall_mat)

	# Workbench (keep exact collider box; swap visual to unified prop_lab_workbench)
	var top_mat := CableMaterialCache.get_mat(Color(0.48, 0.35, 0.23), 0.05, 0.68)
	var leg_mat := CableMaterialCache.get_mat(Color(0.16, 0.18, 0.22), 0.5, 0.55)
	var wb_body := _add_static_box(self, "WorkbenchTop", Vector3(1.25, 0.77, -1.5), Vector3(2.2, 0.06, 0.95), top_mat)
	var wb_legs: Array[Node3D] = []
	for lx in [0.25, 2.25]:
		for lz in [-1.90, -1.10]:
			wb_legs.append(_add_static_box(self, "BenchLeg", Vector3(lx, 0.37, lz), Vector3(0.07, 0.74, 0.07), leg_mat))
	var wb_prop := LabPropDresser.spawn_prop(self, "prop_lab_workbench.glb", "LabWorkbenchVisual", Vector3(1.25, 0.0, -1.5), Vector3.ZERO, false, Vector3(1.10, 1.0, 1.05))
	if wb_prop != null:
		_hide_mesh_children(wb_body)
		for leg in wb_legs:
			_hide_mesh_children(leg)

	LabPropDresser.dress_shared_lab_environment(self)


func _build_stations() -> void:
	# 1. Wall Power Pillar
	var wall_station := _make_station("WallPowerPillar", Vector3(-1.95, 0.0, -1.5))
	var pmat := CableMaterialCache.get_mat(Color(0.22, 0.24, 0.28), 0.35, 0.55)
	var pbody := _add_static_box(wall_station, "PillarBody", Vector3(0.0, 0.65, 0.0), Vector3(0.26, 1.30, 0.26), pmat, wall_station)
	var ppanel := LabPropDresser.spawn_prop(wall_station, "prop_lab_power_panel.glb", "LabPowerPanelVisual", Vector3(0.0, 0.58, 0.0), Vector3(0.0, 90.0, 0.0), false)
	if ppanel != null:
		_hide_mesh_children(pbody)
	_add_label(wall_station, "WALL 120V/240V", Vector3(0.0, 1.46, 0.0), Color(0.95, 0.62, 0.15))
	_add_port(wall_station, "wall", "out_1", "port_wall_nema_5_15", Vector3(0.14, 0.85, 0.0), Vector3(0.0, 90.0, 0.0))
	_add_port(wall_station, "wall", "out_2", "port_wall_nema_5_15", Vector3(0.14, 1.05, 0.0), Vector3(0.0, 90.0, 0.0))

	# 2. 42U Rack Station (PDU + 10G Switch + 4U Server)
	var rack_station := _make_station("RackNetworkStation", Vector3(-0.85, 0.0, -1.5))
	var rmat := CableMaterialCache.get_mat(Color(0.14, 0.16, 0.20), 0.45, 0.50)
	_add_static_box(rack_station, "RackFrame", Vector3(0.0, 0.98, 0.0), Vector3(0.64, 1.96, 0.82), rmat, rack_station)
	_add_label(rack_station, "RACK + TOR SWITCH + SERVER", Vector3(0.0, 2.15, 0.0), Color(0.22, 0.88, 0.65))

	# Rack PDU ports (front/side accessible for quick lab wiring)
	_add_port(rack_station, "rack_pdu", "pdu_in", "port_iec_c14_inlet", Vector3(-0.22, 0.42, 0.42), Vector3.ZERO)
	_add_port(rack_station, "rack_pdu", "pdu_c13_1", "port_iec_c13_outlet", Vector3(-0.22, 0.58, 0.42), Vector3.ZERO)
	_add_port(rack_station, "rack_pdu", "pdu_c13_2", "port_iec_c13_outlet", Vector3(-0.22, 0.72, 0.42), Vector3.ZERO)
	_add_port(rack_station, "rack_pdu", "pdu_c19_1", "port_iec_c19_outlet", Vector3(-0.22, 0.88, 0.42), Vector3.ZERO)

	# ToR Switch (upper rack)
	LabPropDresser.spawn_prop(rack_station, "prop_lab_network_switch.glb", "ToRSwitchVisual", Vector3(0.0, 1.44, 0.16), Vector3.ZERO, false)
	_add_port(rack_station, "tor_switch", "eth_1g", "port_rj45_1g", Vector3(-0.08, 1.48, 0.42), Vector3.ZERO)
	_add_port(rack_station, "tor_switch", "eth_10g", "port_rj45_10g", Vector3(0.04, 1.48, 0.42), Vector3.ZERO)
	_add_port(rack_station, "tor_switch", "fiber_0", "port_lc_duplex_om4", Vector3(0.16, 1.48, 0.42), Vector3.ZERO)
	_add_port(rack_station, "tor_switch", "sfp_0", "port_sfp_plus_cage", Vector3(0.26, 1.48, 0.42), Vector3.ZERO)

	# 4U Server (mid rack)
	_add_port(rack_station, "rack_server", "psu_c14", "port_iec_c14_inlet", Vector3(-0.08, 1.05, 0.42), Vector3.ZERO)
	_add_port(rack_station, "rack_server", "psu_c20", "port_iec_c20_inlet", Vector3(0.04, 1.05, 0.42), Vector3.ZERO)
	_add_port(rack_station, "rack_server", "nic_10g", "port_rj45_10g", Vector3(0.14, 1.05, 0.42), Vector3.ZERO)
	_add_port(rack_station, "rack_server", "fiber_0", "port_lc_duplex_om4", Vector3(0.22, 1.05, 0.42), Vector3.ZERO)
	_add_port(rack_station, "rack_server", "sfp_0", "port_sfp_plus_cage", Vector3(0.29, 1.05, 0.42), Vector3.ZERO)

	# 3. Open Desktop PC Station on left half of workbench
	var pc_station := _make_station("DesktopPCBench", Vector3(0.60, 0.80, -1.5))
	var pc_mat := CableMaterialCache.get_mat(Color(0.18, 0.22, 0.28), 0.35, 0.50)
	_add_static_box(pc_station, "OpenBenchTray", Vector3(0.0, 0.14, 0.0), Vector3(0.46, 0.28, 0.40), pc_mat, pc_station)
	LabPropDresser.spawn_prop(pc_station, "prop_lab_monitor_station.glb", "MonitorStationVisual", Vector3(0.0, 0.28, -0.05), Vector3.ZERO, false, Vector3(0.45, 0.45, 0.45))
	_add_label(pc_station, "DESKTOP PC & MONITOR", Vector3(0.0, 0.56, 0.0), Color(0.32, 0.86, 1.0))

	_add_port(pc_station, "pc_psu", "atx_out", "port_psu_atx_out", Vector3(-0.14, 0.08, 0.21), Vector3.ZERO)
	_add_port(pc_station, "pc_psu", "pcie_out", "port_psu_pcie_out", Vector3(-0.04, 0.08, 0.21), Vector3.ZERO)
	_add_port(pc_station, "pc_mobo", "atx_24", "port_atx_24pin", Vector3(0.08, 0.16, 0.21), Vector3.ZERO)
	_add_port(pc_station, "pc_mobo", "sata_0", "port_sata_data", Vector3(0.18, 0.16, 0.21), Vector3.ZERO)
	_add_port(pc_station, "pc_gpu", "pcie_8", "port_pcie_8pin", Vector3(0.02, 0.24, 0.21), Vector3.ZERO)
	_add_port(pc_station, "pc_gpu", "pwr_12v", "port_pcie_12vhpwr", Vector3(0.12, 0.24, 0.21), Vector3.ZERO)
	_add_port(pc_station, "pc_gpu", "dp_out", "port_displayport", Vector3(-0.14, 0.24, 0.21), Vector3.ZERO)
	_add_port(pc_station, "pc_ssd", "sata_in", "port_sata_data", Vector3(0.18, 0.08, 0.21), Vector3.ZERO)
	_add_port(pc_station, "pc_monitor", "dp_in", "port_displayport", Vector3(-0.14, 0.36, 0.21), Vector3.ZERO)


func _build_dispenser_and_starter_cables() -> void:
	dispenser = CLCableDispenser.new()
	dispenser.position = Vector3(2.85, 0.0, -1.4)
	dispenser.rotation_degrees = Vector3(0.0, -25.0, 0.0)
	add_child(dispenser)

	var starter_ids := [
		["cable_wall_nema_c13_2_0m", Vector3(1.15, 0.80, -1.60)],
		["cable_iec_c13_c14_1_5m", Vector3(1.45, 0.80, -1.60)],
		["cable_cat6_blue_1_0m", Vector3(1.75, 0.80, -1.60)],
		["cable_fiber_lc_om4_1_0m", Vector3(2.02, 0.80, -1.60)]
	]
	for i in range(starter_ids.size()):
		var cid := str(starter_ids[i][0])
		var pos := starter_ids[i][1] as Vector3
		var cdata := PartRegistry.get_cable_data(cid)
		if cdata != null:
			var actor := CLCableActor.new()
			actor.setup(cdata, "starter_%d" % i)
			actor.position = pos
			add_child(actor)


func _make_station(s_name: String, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.name = s_name
	n.position = pos
	add_child(n)
	_station_nodes.append(n)
	return n


func _add_port(parent_station: Node3D, container_id: String, port_id: String, port_data_id: String, local_pos: Vector3, local_rot_deg: Vector3) -> CLPortNode:
	var pd := PartRegistry.get_port_data(port_data_id)
	if pd == null:
		return null
	graph.register_port(container_id, port_id, pd)
	var pnode := CLPortNode.new()
	pnode.configure(container_id, port_id, pd, graph)
	pnode.position = local_pos
	pnode.rotation_degrees = local_rot_deg
	parent_station.add_child(pnode)
	return pnode


func _add_static_box(parent: Node3D, b_name: String, pos: Vector3, sz: Vector3, mat: Material, station_meta: Node3D = null) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.name = b_name
	sb.position = pos
	if station_meta != null:
		sb.collision_layer = 1 | 2
		sb.set_meta("cl_station", station_meta)
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = sz
	col.shape = box
	sb.add_child(col)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = mat
	sb.add_child(mi)
	parent.add_child(sb)
	return sb


func _hide_mesh_children(node: Node) -> void:
	if node == null:
		return
	for c in node.get_children():
		if c is MeshInstance3D:
			(c as MeshInstance3D).visible = false


func _add_label(parent: Node3D, text: String, pos: Vector3, col: Color) -> void:
	var lbl := Label3D.new()
	lbl.text = text
	lbl.position = pos
	lbl.font_size = 28
	lbl.pixel_size = 0.0032
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = col
	lbl.outline_size = 5
	parent.add_child(lbl)
