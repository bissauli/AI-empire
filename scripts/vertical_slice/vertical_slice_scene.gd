class_name VerticalSliceScene
extends Node3D

const SAVE_PATH: String = "user://vertical_slice_save.json"

var feel: FeelConfig = null
var build_root: ContainerModel = null
var connection_graph: ConnectionGraph = ConnectionGraph.new()
var controller: VSBuildController = null
var hud: VSHUD = null
var debug_overlay: VSDebugOverlay = null
var diagnostics_panel: DiagnosticsPanel = null
var pause_menu: PauseMenu = null
var tutorial_overlay: TutorialOverlay = null
var settings: PlayerSettings = PlayerSettings.new()
var vfx_director: VSVFXDirector = null
var world_env: WorldEnvironment = null

var wall_ports: Array[CLPortNode] = []
var rack_actor: VSPartActor = null
var server_actor: VSPartActor = null
var gpu_actor: VSPartActor = null
var cable_actors: Array[CLCableActor] = []
var showcase_actors: Array[VSPartActor] = []

var _recovery_pos: Vector3 = Vector3(1.1, 0.85, -1.5)


func _ready() -> void:
	feel = ResourceLoader.load("res://resources/config/default_feel_config.tres") as FeelConfig
	if feel == null:
		feel = FeelConfig.new()

	_build_environment()
	_build_room_geometry()
	_build_wall_power_pillar()

	vfx_director = VSVFXDirector.new()
	vfx_director.feel = feel
	add_child(vfx_director)

	hud = VSHUD.create_instance()
	add_child(hud)

	controller = VSBuildController.new()
	controller.position = Vector3(0.0, 0.05, 1.8)
	add_child(controller)

	_spawn_vertical_slice_hardware()
	build_root = rack_actor.model
	controller.setup(self, build_root, hud, feel, connection_graph)
	_register_all_actors()
	hud.bind_extra_actions(func() -> void: toggle_diagnostics())

	settings.load_settings()
	settings.apply_to_scene(get_tree(), feel)

	debug_overlay = VSDebugOverlay.new()
	add_child(debug_overlay)
	debug_overlay.setup(
		feel,
		controller,
		rack_actor,
		func() -> void: save_rack(),
		func() -> void: load_rack(),
		func() -> void: reset_room()
	)

	diagnostics_panel = DiagnosticsPanel.create_instance()
	add_child(diagnostics_panel)
	diagnostics_panel.closed.connect(_sync_overlay_state)

	pause_menu = PauseMenu.create_instance()
	add_child(pause_menu)
	pause_menu.setup(feel, settings, {
		"diagnostics": func() -> void: toggle_diagnostics(),
		"save": func() -> void: save_rack(),
		"load": func() -> void: load_rack(),
		"reset": func() -> void: reset_room()
	})
	pause_menu.closed.connect(_sync_overlay_state)
	pause_menu.replay_tutorial_requested.connect(func() -> void:
		if tutorial_overlay != null:
			tutorial_overlay.replay_tutorial()
	)

	tutorial_overlay = TutorialOverlay.create_instance()
	add_child(tutorial_overlay)
	tutorial_overlay.bind_settings(settings)
	tutorial_overlay.start_tutorial(false)


func _is_any_overlay_open() -> bool:
	return (debug_overlay != null and debug_overlay.visible) or (diagnostics_panel != null and diagnostics_panel.visible) or (pause_menu != null and pause_menu.visible)


func _sync_overlay_state() -> void:
	if controller != null:
		controller.set_debug_overlay_open(_is_any_overlay_open())


func toggle_diagnostics() -> void:
	if diagnostics_panel == null:
		return
	var extra: Array[ContainerModel] = []
	for act_v in get_tree().get_nodes_in_group("vs_part_actors"):
		if act_v is VSPartActor and (act_v as VSPartActor).model != null:
			extra.append((act_v as VSPartActor).model)
	diagnostics_panel.refresh(build_root, connection_graph, extra)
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
				reset_room()
				get_viewport().set_input_as_handled()
			KEY_F5:
				save_rack()
				get_viewport().set_input_as_handled()
			KEY_F9:
				load_rack()
				get_viewport().set_input_as_handled()


func _register_all_actors() -> void:
	for i in range(wall_ports.size()):
		var wp := wall_ports[i]
		if wp != null:
			wp.bind_graph(connection_graph)
			controller.register_root_port("wall_pillar", "wall_ac_%d" % i, wp)
	for act_v in get_tree().get_nodes_in_group("vs_part_actors"):
		if act_v is VSPartActor:
			controller.register_actor(act_v as VSPartActor)


func save_rack() -> Error:
	if rack_actor == null or rack_actor.model == null:
		return ERR_UNAVAILABLE
	var err := BuildSerializer.save_build_to_file(rack_actor.model, connection_graph, SAVE_PATH)
	if err == OK:
		GameEvents.notification_pushed.emit("Saved rack layout!", "success")
	else:
		GameEvents.notification_pushed.emit("Save failed (%d)" % err, "error")
	return err


func load_rack() -> bool:
	var parsed := BuildSerializer.load_build_dict_from_file(SAVE_PATH)
	var reloaded := BuildSerializer.deserialize_container(parsed)
	if reloaded == null:
		GameEvents.notification_pushed.emit("No saved rack found yet (press F5 to save first).", "warning")
		return false

	_clear_spawned_actors()
	rack_actor = _spawn_actor_from_model(reloaded, true)
	build_root = rack_actor.model
	controller.setup(self, build_root, hud, feel, connection_graph)
	_register_all_actors()

	# Spawn any loose bench parts not already inside the reloaded rack
	if reloaded.find_instance("vs_server_1") == null:
		server_actor = _spawn_actor("server_node_4u_gpu", "vs_server_1", Vector3(0.75, 0.80, -1.5), Vector3.ZERO)
	else:
		server_actor = controller._actor_registry.get("vs_server_1") as VSPartActor

	if reloaded.find_instance("vs_gpu_1") == null:
		gpu_actor = _spawn_actor("gpu_varro_apex40", "vs_gpu_1", Vector3(1.38, 0.83, -1.5), Vector3.ZERO)
	else:
		gpu_actor = controller._actor_registry.get("vs_gpu_1") as VSPartActor

	if parsed.has("connection_graph") and parsed["connection_graph"] is Dictionary:
		BuildSerializer.deserialize_connection_graph(parsed["connection_graph"] as Dictionary, connection_graph)

	var starter_cables := [
		["cable_wall_nema_c13_2_0m", "vs_cable_1", Vector3(1.85, 0.80, -1.68)],
		["cable_iec_c13_c14_1_5m", "vs_cable_2", Vector3(1.85, 0.80, -1.32)]
	]
	var connected_count := connection_graph.edges.size()
	for i in range(maxi(0, starter_cables.size() - connected_count)):
		var entry: Array = starter_cables[i]
		cable_actors.append(_spawn_loose_cable(str(entry[0]), str(entry[1]), entry[2] as Vector3))

	_spawn_showcase_hardware(reloaded)

	controller._sync_cables_from_graph()
	for act_v in controller._actor_registry.values():
		var act := act_v as VSPartActor
		if act != null and is_instance_valid(act):
			act.sync_power_visual()
	if debug_overlay != null:
		debug_overlay.set_rack_actor(rack_actor)
	GameEvents.notification_pushed.emit("Loaded saved rack layout!", "success")
	return true


func reset_room() -> void:
	_clear_spawned_actors()
	_spawn_vertical_slice_hardware()
	build_root = rack_actor.model
	controller.setup(self, build_root, hud, feel, connection_graph)
	_register_all_actors()
	if debug_overlay != null:
		debug_overlay.set_rack_actor(rack_actor)
	GameEvents.notification_pushed.emit("Room reset to starting layout.", "info")


func _clear_spawned_actors() -> void:
	if controller != null:
		controller.clear_transient_state()
	connection_graph = ConnectionGraph.new()
	for i in range(wall_ports.size()):
		var wp := wall_ports[i]
		if wp != null:
			wp.bind_graph(connection_graph)
	for act_v in get_tree().get_nodes_in_group("vs_part_actors"):
		var act := act_v as VSPartActor
		if act != null and is_instance_valid(act):
			act.remove_from_group("vs_part_actors")
			act.queue_free()
	for cab_v in get_tree().get_nodes_in_group("cl_cable_actors"):
		var cab := cab_v as CLCableActor
		if cab != null and is_instance_valid(cab):
			cab.remove_from_group("cl_cable_actors")
			cab.queue_free()
	rack_actor = null
	server_actor = null
	gpu_actor = null
	cable_actors.clear()
	showcase_actors.clear()


func _spawn_actor_from_model(m: ContainerModel, is_loose: bool) -> VSPartActor:
	var act := VSPartActor.new()
	act.setup(m, feel, is_loose, connection_graph)
	add_child(act)
	controller.register_actor(act)
	for sid_v in m.installed_slots.keys():
		var sid := str(sid_v)
		var child_m := m.installed_slots[sid] as ContainerModel
		if child_m != null:
			var child_act := _spawn_actor_from_model(child_m, false)
			act.attach_child_actor(sid, child_act, false)
	return act


func _process(_delta: float) -> void:
	if world_env != null and world_env.environment != null and feel != null:
		world_env.environment.glow_enabled = feel.glow_intensity > 0.01
		world_env.environment.glow_intensity = feel.glow_intensity
	# FS-4.2: Out-of-bounds recovery watchdog
	for act_v in get_tree().get_nodes_in_group("vs_part_actors"):
		var act := act_v as VSPartActor
		if act != null and act.is_loose and act != controller.carried_actor and act.global_position.y < feel.world_min_y:
			act.global_position = _recovery_pos
			act.model.world_position = _recovery_pos
			GameEvents.notification_pushed.emit("Recovered %s back to workbench." % act.part_data.display_name, "info")
	for cab_v in get_tree().get_nodes_in_group("cl_cable_actors"):
		var cab := cab_v as CLCableActor
		if cab != null and cab.is_loose and cab != controller.carried_cable and cab.global_position.y < feel.world_min_y:
			cab.global_position = _recovery_pos
			var cname := cab.cable_data.display_name if cab.cable_data != null else "Cable"
			GameEvents.notification_pushed.emit("Recovered %s back to workbench." % cname, "info")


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
	env.tonemap_exposure = 1.05
	env.glow_enabled = feel == null or feel.glow_intensity > 0.01
	env.glow_intensity = feel.glow_intensity if feel != null else 0.35
	env.glow_bloom = 0.08
	env.glow_hdr_threshold = 1.05
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.04
	env.adjustment_saturation = 1.06

	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	world_env = we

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


func _build_room_geometry() -> void:
	var floor_mat := VSGreyboxMesh.make_standard_mat(Color(0.72, 0.74, 0.78), 0.05, 0.80)
	_add_static_box("Floor", Vector3(0.0, -0.1, 0.0), Vector3(14.0, 0.2, 12.0), floor_mat)

	var grid_mat := VSGreyboxMesh.make_standard_mat(Color(0.55, 0.58, 0.64), 0.0, 0.85)
	for gx in range(-6, 7, 2):
		_add_static_box("GridX_%d" % gx, Vector3(float(gx), 0.002, 0.0), Vector3(0.025, 0.004, 12.0), grid_mat, false)
	for gz in range(-5, 6, 2):
		_add_static_box("GridZ_%d" % gz, Vector3(0.0, 0.002, float(gz)), Vector3(14.0, 0.004, 0.025), grid_mat, false)

	var wall_mat := VSGreyboxMesh.make_standard_mat(Color(0.82, 0.84, 0.88), 0.0, 0.88)
	_add_static_box("BackWall", Vector3(0.0, 2.0, -3.5), Vector3(14.0, 4.0, 0.2), wall_mat)
	_add_static_box("LeftWall", Vector3(-6.5, 2.0, 0.0), Vector3(0.2, 4.0, 12.0), wall_mat)
	_add_static_box("RightWall", Vector3(6.5, 2.0, 0.0), Vector3(0.2, 4.0, 12.0), wall_mat)

	# Workbench (keep exact collider box for raycasts/placement; swap visual to unified prop_lab_workbench)
	var top_mat := VSGreyboxMesh.make_standard_mat(Color(0.48, 0.35, 0.23), 0.05, 0.68)
	var leg_mat := VSGreyboxMesh.make_standard_mat(Color(0.16, 0.18, 0.22), 0.5, 0.55)
	var wb_body := _add_static_box("WorkbenchTop", Vector3(1.25, 0.77, -1.5), Vector3(2.0, 0.06, 0.90), top_mat)
	var wb_legs: Array[Node3D] = []
	for lx in [0.32, 2.18]:
		for lz in [-1.88, -1.12]:
			wb_legs.append(_add_static_box("BenchLeg", Vector3(lx, 0.37, lz), Vector3(0.07, 0.74, 0.07), leg_mat))
	var wb_prop := LabPropDresser.spawn_prop(self, "prop_lab_workbench.glb", "LabWorkbenchVisual", Vector3(1.25, 0.0, -1.5), Vector3.ZERO, false)
	if wb_prop != null:
		_hide_mesh_children(wb_body)
		for leg in wb_legs:
			_hide_mesh_children(leg)

	# Side showcase bench for new buildable hardware
	_add_static_box("ShowcaseBenchTop", Vector3(3.75, 0.77, -1.5), Vector3(1.7, 0.06, 0.90), top_mat)
	var sc_prop := LabPropDresser.spawn_prop(self, "prop_lab_workbench.glb", "LabShowcaseBenchVisual", Vector3(3.75, 0.0, -1.5), Vector3.ZERO, false, Vector3(0.85, 1.0, 0.95))
	if sc_prop != null:
		_hide_mesh_children(get_node("ShowcaseBenchTop"))

	LabPropDresser.dress_shared_lab_environment(self)

	_add_label("WORKBENCH (PARTS)", Vector3(1.25, 1.55, -1.9), Color(0.18, 0.42, 0.78), 32)
	_add_label("42U SERVER RACK", Vector3(-0.85, 2.28, -1.5), Color(0.18, 0.62, 0.45), 32)
	_add_label("WORKSTATION & UPGRADES", Vector3(3.75, 1.55, -1.9), Color(0.85, 0.42, 0.75), 30)


func _build_wall_power_pillar() -> void:
	var pillar_mat := VSGreyboxMesh.make_standard_mat(Color(0.22, 0.24, 0.28), 0.35, 0.55)
	var pillar_body := _add_static_box("PowerPillar", Vector3(-1.85, 0.65, -1.5), Vector3(0.24, 1.30, 0.24), pillar_mat)
	var panel_prop := LabPropDresser.spawn_prop(self, "prop_lab_power_panel.glb", "LabPowerPanelVisual", Vector3(-1.85, 0.58, -1.5), Vector3(0.0, 90.0, 0.0), false)
	if panel_prop != null:
		_hide_mesh_children(pillar_body)
	_add_label("WALL POWER 240V", Vector3(-1.85, 1.48, -1.5), Color(0.95, 0.62, 0.15), 26)

	var wall_pd := PartRegistry.get_port_data("port_wall_nema_5_15")
	for i in range(2):
		var port_id := "wall_ac_%d" % i
		connection_graph.register_port("wall_pillar", port_id, wall_pd)
		var port := CLPortNode.new()
		port.configure("wall_pillar", port_id, wall_pd, connection_graph)
		port.owner_actor = self
		port.position = Vector3(-1.72, 0.82 + float(i) * 0.22, -1.5)
		port.rotation_degrees = Vector3(0.0, 90.0, 0.0)
		add_child(port)
		wall_ports.append(port)


func _spawn_vertical_slice_hardware() -> void:
	rack_actor = _spawn_actor("rack_corbel_n4", "vs_rack_1", Vector3(-0.85, 0.0, -1.5), Vector3.ZERO)
	server_actor = _spawn_actor("server_node_4u_gpu", "vs_server_1", Vector3(0.75, 0.80, -1.5), Vector3.ZERO)
	gpu_actor = _spawn_actor("gpu_varro_apex40", "vs_gpu_1", Vector3(1.38, 0.83, -1.5), Vector3.ZERO)

	cable_actors.clear()
	cable_actors.append(_spawn_loose_cable("cable_wall_nema_c13_2_0m", "vs_cable_1", Vector3(1.85, 0.80, -1.68)))
	cable_actors.append(_spawn_loose_cable("cable_iec_c13_c14_1_5m", "vs_cable_2", Vector3(1.85, 0.80, -1.32)))
	_spawn_showcase_hardware(null)


func _spawn_loose_cable(cable_data_id: String, inst_id: String, pos: Vector3) -> CLCableActor:
	var cdata := PartRegistry.get_cable_data(cable_data_id)
	if cdata == null:
		return null
	var actor := CLCableActor.new()
	actor.setup(cdata, inst_id)
	actor.position = pos
	add_child(actor)
	return actor


func _spawn_showcase_hardware(reloaded: ContainerModel) -> void:
	showcase_actors.clear()
	var items := [
		["chassis_stanza_glass", "vs_ws_glass_1", Vector3(3.25, 0.80, -1.50)],
		["gpu_varro_titanx", "vs_gpu_titanx_1", Vector3(3.72, 0.83, -1.50)],
		["cooler_glacier_aio360", "vs_cooler_aio_1", Vector3(4.12, 0.87, -1.55)],
		["fan_breeze_halo120", "vs_fan_halo_1", Vector3(4.12, 0.82, -1.25)],
	]
	for entry in items:
		var pid := str(entry[0])
		var iid := str(entry[1])
		var pos := entry[2] as Vector3
		if PartRegistry.get_part(pid) == null:
			continue
		if reloaded != null and reloaded.find_instance(iid) != null:
			var existing := controller._actor_registry.get(iid) as VSPartActor
			if existing != null:
				showcase_actors.append(existing)
		else:
			showcase_actors.append(_spawn_actor(pid, iid, pos, Vector3.ZERO))


func _spawn_actor(part_id: String, inst_id: String, pos: Vector3, rot_deg: Vector3) -> VSPartActor:
	var m := ContainerModel.create(part_id, inst_id)
	m.world_position = pos
	m.world_rotation_deg = rot_deg
	var act := VSPartActor.new()
	act.setup(m, feel, true, connection_graph)
	add_child(act)
	controller.register_actor(act)
	return act


func _add_static_box(n_name: String, pos: Vector3, sz: Vector3, mat: Material, with_col: bool = true) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = n_name
	body.position = pos
	if with_col:
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = sz
		col.shape = box
		body.add_child(col)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = mat
	body.add_child(mi)
	add_child(body)
	return body


func _hide_mesh_children(node: Node) -> void:
	if node == null:
		return
	for c in node.get_children():
		if c is MeshInstance3D:
			(c as MeshInstance3D).visible = false


func _add_label(text: String, pos: Vector3, col: Color, font_size: int) -> void:
	var lbl := Label3D.new()
	lbl.text = text
	lbl.position = pos
	lbl.font_size = font_size
	lbl.pixel_size = 0.0035
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = col
	lbl.outline_size = 6
	add_child(lbl)
