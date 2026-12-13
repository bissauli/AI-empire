extends Node

var _failures: int = 0
var _lines: Array[String] = []


func _ready() -> void:
	call_deferred("_run")


func _assert(cond: bool, label: String) -> void:
	if cond:
		_lines.append("PASS: " + label)
	else:
		_lines.append("FAIL: " + label)
		_failures += 1


func _run() -> void:
	# 1. Verify all 4 new PartData .tres auto-discovered by PartRegistry
	var new_part_ids := [
		"gpu_varro_titanx",
		"cooler_glacier_aio360",
		"fan_breeze_halo120",
		"chassis_stanza_glass"
	]
	for pid_v in new_part_ids:
		var pid: String = str(pid_v)
		var pd := PartRegistry.get_part(pid)
		_assert(pd != null and pd.use_glb_visual, "PartRegistry loaded '%s' with use_glb_visual=true" % pid)
		if pd != null:
			var packed := pd.get_effective_visual_scene()
			_assert(packed != null, "Loaded GLB PackedScene for '%s'" % pid)
			if packed != null:
				var inst := packed.instantiate()
				var report := PartAssetValidator.validate_scene(inst, pd.visual_scene_path, pd)
				_assert(report.passed and report.errors.is_empty(), "PartAssetValidator passed '%s' (%s)" % [pid, report.format_summary().split("\n")[0]])
				_assert(int(report.stats.get("material_count", 99)) <= 4, "'%s' uses <= 4 materials (got %d)" % [pid, int(report.stats.get("material_count", 0))])
				_assert(int(report.stats.get("mesh_count", 99)) <= 12, "'%s' uses <= 12 meshes (got %d)" % [pid, int(report.stats.get("mesh_count", 0))])
				_assert(int(report.stats.get("light_count", 99)) == 0, "'%s' has 0 Light3D nodes" % pid)
				inst.queue_free()

	# 2. Verify all 14 unified lab props load cleanly and stay within WebGL 2 budgets
	var lab_props := [
		"prop_lab_workbench.glb",
		"prop_lab_power_panel.glb",
		"prop_lab_monitor_station.glb",
		"prop_lab_network_switch.glb",
		"prop_lab_cable_tray_straight.glb",
		"prop_lab_cable_tray_corner.glb",
		"prop_lab_hvac_duct.glb",
		"prop_lab_hvac_ac.glb",
		"prop_lab_parts_shelf.glb",
		"prop_lab_parts_cart.glb",
		"prop_lab_whiteboard.glb",
		"prop_lab_ceiling_light.glb",
		"prop_lab_delivery_box.glb",
		"prop_lab_chair.glb"
	]
	for fname_v in lab_props:
		var fname: String = str(fname_v)
		var ppath: String = "res://assets/props/lab/" + fname
		var ppacked := ResourceLoader.load(ppath) as PackedScene
		_assert(ppacked != null, "Loaded lab prop '%s'" % fname)
		if ppacked != null:
			var pinst := ppacked.instantiate()
			var preport := PartAssetValidator.validate_scene(pinst, ppath)
			_assert(preport.passed, "Lab prop '%s' has 0 errors" % fname)
			_assert(int(preport.stats.get("material_count", 99)) <= 4, "Lab prop '%s' <= 4 materials" % fname)
			_assert(int(preport.stats.get("mesh_count", 99)) <= 12, "Lab prop '%s' <= 12 meshes" % fname)
			_assert(int(preport.stats.get("light_count", 99)) == 0, "Lab prop '%s' has 0 Light3D nodes" % fname)
			pinst.queue_free()

	# 3. Gameplay integration: VSPartActor auto-wiring & compatibility snapping
	var feel := FeelConfig.new()
	var ws_model := ContainerModel.create("chassis_stanza_glass", "test_ws_glass")
	var ws_actor := VSPartActor.new()
	ws_actor.setup(ws_model, feel, true)
	add_child(ws_actor)
	await get_tree().process_frame

	_assert(ws_actor._parsed_asset != null and ws_actor._parsed_asset.used_glb, "chassis_stanza_glass loaded GLB visual")
	_assert(ws_actor._access_panel_node != null, "chassis_stanza_glass auto-wired PANEL_SIDE")
	_assert(ws_actor._power_led_node != null, "chassis_stanza_glass auto-wired LED_POWER")
	_assert(ws_actor.slots.has("gpu_0") and ws_actor.slots.has("gpu_1") and ws_actor.slots.has("cooler_0") and ws_actor.slots.has("fan_0"), "chassis_stanza_glass auto-wired all 4 SOCK_* slots")
	_assert(ws_actor.ports.has("psu_ac_in"), "chassis_stanza_glass auto-wired PORT_PWR_IN")

	# GPU blocked while glass door is closed, succeeds when opened
	var titan_m := ContainerModel.create("gpu_varro_titanx", "test_titanx")
	var blocked_res := (ws_actor.slots["gpu_0"] as BuildSlot).try_attach(titan_m)
	_assert(not blocked_res.ok, "gpu_varro_titanx blocked while PANEL_SIDE is closed")

	ws_model.panel_open = true
	ws_actor.sync_panel_visual(false)
	var ok_gpu := (ws_actor.slots["gpu_0"] as BuildSlot).try_attach(titan_m)
	_assert(ok_gpu.ok and ws_model.is_slot_occupied("gpu_0"), "gpu_varro_titanx installed into chassis_stanza_glass gpu_0")

	var aio_m := ContainerModel.create("cooler_glacier_aio360", "test_aio")
	var ok_aio := (ws_actor.slots["cooler_0"] as BuildSlot).try_attach(aio_m)
	_assert(ok_aio.ok and ws_model.is_slot_occupied("cooler_0"), "cooler_glacier_aio360 installed into cooler_0")

	var fan_m := ContainerModel.create("fan_breeze_halo120", "test_fan")
	var fan_actor := VSPartActor.new()
	fan_actor.setup(fan_m, feel, true)
	add_child(fan_actor)
	await get_tree().process_frame
	_assert(fan_actor._parsed_asset != null and fan_actor._parsed_asset.fan_nodes.size() == 1, "fan_breeze_halo120 auto-wired FAN_0 rotor")
	var ok_fan := (ws_actor.slots["fan_0"] as BuildSlot).try_attach(fan_m)
	_assert(ok_fan.ok and ws_model.is_slot_occupied("fan_0"), "fan_breeze_halo120 installed into fan_0")
	ws_actor.attach_child_actor("fan_0", fan_actor, false)

	# Fan spins when powered on
	ws_model.set_powered(true)
	fan_m.set_powered(true)
	var rot_before := fan_actor._parsed_asset.fan_nodes[0].rotation.y
	fan_actor._process(0.1)
	var rot_after := fan_actor._parsed_asset.fan_nodes[0].rotation.y
	_assert(not is_equal_approx(rot_before, rot_after), "fan_breeze_halo120 FAN_0 spins when powered on")

	# Also verify gpu_varro_titanx fits in 4U Server Chassis
	var srv_m := ContainerModel.create("server_node_4u_gpu", "test_srv_4u")
	srv_m.panel_open = true
	var titan2 := ContainerModel.create("gpu_varro_titanx", "test_titanx_2")
	var ok_srv := CompatibilityEngine.can_install_in_slot(srv_m, "gpu_1", titan2.get_part_data())
	_assert(ok_srv.ok, "gpu_varro_titanx is compatible with server_node_4u_gpu gpu_1")

	ws_actor.queue_free()

	# 4. Instantiate VerticalSliceScene and CableLabScene and verify dressed props
	var vs_packed := ResourceLoader.load("res://scenes/vertical_slice.tscn") as PackedScene
	var vs := vs_packed.instantiate() as VerticalSliceScene
	get_tree().root.add_child(vs)
	await get_tree().process_frame
	_assert(vs.get_node_or_null("LabEnvironmentProps") != null, "VerticalSliceScene has LabEnvironmentProps")
	_assert(vs.get_node_or_null("LabWorkbenchVisual") != null, "VerticalSliceScene has unified LabWorkbenchVisual")
	_assert(vs.showcase_actors.size() == 4, "VerticalSliceScene spawned all 4 new showcase VSPartActors")
	vs.queue_free()

	var cl_packed := ResourceLoader.load("res://scenes/cable_lab.tscn") as PackedScene
	var cl := cl_packed.instantiate() as CableLabScene
	get_tree().root.add_child(cl)
	await get_tree().process_frame
	_assert(cl.get_node_or_null("LabEnvironmentProps") != null, "CableLabScene has LabEnvironmentProps")
	_assert(cl.get_node_or_null("LabWorkbenchVisual") != null, "CableLabScene has unified LabWorkbenchVisual")
	cl.queue_free()

	_finish()


func _finish() -> void:
	_lines.append("TOTAL FAILURES: %d" % _failures)
	print("\n".join(_lines))
	get_tree().quit(_failures)
