extends Node

var _results: Array[String] = []
var _failures: int = 0
var _finished: bool = false

func _ready() -> void:
	# Hard 10-second watchdog so headless runs can never hang
	get_tree().create_timer(15.0).timeout.connect(_on_watchdog_timeout)
	call_deferred("_run_checks")

func _on_watchdog_timeout() -> void:
	if not _finished:
		_results.append("FAIL: Watchdog timeout after 10s")
		_failures += 1
		_finish(1)

func _assert(cond: bool, label: String) -> void:
	if cond:
		_results.append("PASS: " + label)
	else:
		_results.append("FAIL: " + label)
		_failures += 1

func _run_checks() -> void:
	var tree := get_tree()
	var main_scene := load("res://scenes/main.tscn") as PackedScene
	_assert(main_scene != null, "Load main.tscn")
	if main_scene == null:
		_finish(_failures)
		return

	var main_inst := main_scene.instantiate()
	tree.root.add_child(main_inst)
	await tree.process_frame
	await tree.process_frame

	_assert(main_inst.get_node_or_null("GarageWorld") != null, "GarageWorld instantiated")
	_assert(main_inst.get_node_or_null("PowerThermalSim") != null, "PowerThermalSim instantiated")
	_assert(main_inst.get_node_or_null("AIManager") != null, "AIManager instantiated")
	_assert(main_inst.get_node_or_null("PlayerController") != null, "PlayerController instantiated")
	_assert(main_inst.get_node_or_null("AIEmpireOS") != null, "AIEmpireOS instantiated")
	_assert(main_inst.get_node_or_null("PlayerHUD") != null, "PlayerHUD instantiated")
	_assert(main_inst.get_node_or_null("PCWorkbenchMode") != null, "PCWorkbenchMode instantiated")
	_assert(main_inst.get_node_or_null("PCBuildOverlay") != null, "PCBuildOverlay instantiated")

	# 1. Verify Real ML Models
	var text_lm := TextLMModel.new()
	var init_lm_loss := text_lm.current_loss
	text_lm.train_steps(160, 0.0)
	_assert(text_lm.current_loss < init_lm_loss, "TextLMModel loss decreased (%f -> %f)" % [init_lm_loss, text_lm.current_loss])
	var lm_out: String = str(text_lm.infer("neural networks"))
	_assert(lm_out.length() > 0, "TextLMModel infer produced output: " + lm_out)
	var lm_q0: Dictionary = text_lm.run_exam_question(0)
	_assert(lm_q0.has("passed") and lm_q0.has("actual"), "TextLMModel exam question returns valid dict")

	var mlp := PatternMLPModel.new()
	var init_mlp_loss := mlp.current_loss
	for _b in range(20):
		mlp.train_steps(12, 0.0)
	_assert(mlp.current_loss < init_mlp_loss, "PatternMLPModel loss decreased (%f -> %f)" % [init_mlp_loss, mlp.current_loss])
	_assert(mlp.current_accuracy >= 0.6, "PatternMLPModel accuracy >= 0.6 (%f)" % mlp.current_accuracy)
	var test_grid := PackedFloat32Array()
	test_grid.resize(25)
	for i in range(25):
		test_grid[i] = 1.0 if (i % 5 == 2) else 0.0
	var mlp_res: Dictionary = mlp.infer(test_grid)
	_assert(mlp_res.has("label") and mlp_res.has("probabilities"), "PatternMLPModel infer returns label & probabilities")

	var rl := RLMazeModel.new()
	rl.train_steps(120, 0.0)
	var rl_res: Dictionary = rl.infer(Vector2i(0, 0))
	_assert(rl_res.has("path") and rl_res.has("reached_goal"), "RLMazeModel infer returns path & reached_goal")
	var rl_q0: Dictionary = rl.run_exam_question(0)
	_assert(rl_q0.has("passed"), "RLMazeModel exam question returns passed")

	# 2. Verify Ground-Up PC Build, Holographic Preview & Dual-Cable Pipeline
	var world: GarageWorld = main_inst.get_node("GarageWorld")
	var rig: PCRig = world.get_primary_rig() as PCRig
	_assert(rig != null, "Primary PCRig exists in GarageWorld")
	if rig != null:
		_assert(rig.installed_parts.is_empty(), "Starter PCRig begins empty for ground-up building")

		var boot_errs: Array[String] = rig.diagnose_boot()
		var has_loose_cord := false
		for e in boot_errs:
			if "Loose cord" in e:
				has_loose_cord = true
		_assert(has_loose_cord, "Unplugged PCRig reports Loose cord error")

		# Verify Side Panel blocks internal installs until opened
		var blocked_mobo := HardwareItem.new()
		blocked_mobo.part_id = "mobo_plinth_b1"
		world.add_child(blocked_mobo)
		await tree.process_frame
		_assert(rig.install_part(blocked_mobo) == false, "Installing Motherboard blocked while SidePanel is closed")
		blocked_mobo.queue_free()

		rig.toggle_side_panel(true)
		_assert(rig.side_panel_open == true, "PCRig.toggle_side_panel(true) opens SidePanel")

		# Install all 7 core internal parts from scratch + apply thermal paste + test holographic preview
		var preview_gpu := HardwareItem.new()
		preview_gpu.part_id = "gpu_varro_spark"
		world.add_child(preview_gpu)
		await tree.process_frame
		rig.show_install_preview(preview_gpu)
		rig.clear_install_preview()
		preview_gpu.queue_free()

		for pid in ["mobo_plinth_b1", "cpu_scrap_core"]:
			var part_item := HardwareItem.new()
			part_item.part_id = pid
			world.add_child(part_item)
			await tree.process_frame
			var ok_inst := rig.install_part(part_item)
			_assert(ok_inst, "Installed %s into empty PCRig" % pid)

		var paste_res := rig.apply_thermal_paste()
		_assert(bool(paste_res.get("ok", false)) == true, "Applied Thermal Paste to CPU")

		for pid in ["cooler_stock", "ram_tally_4", "ssd_burrow_250", "psu_hearth_300", "gpu_varro_spark"]:
			var part_item := HardwareItem.new()
			part_item.part_id = pid
			world.add_child(part_item)
			await tree.process_frame
			var ok_inst := rig.install_part(part_item)
			_assert(ok_inst, "Installed %s into PCRig" % pid)

		# Connect Black Power Cable: PCRig -> WallOutlet
		var outlet: GarageInteractables.WallOutlet = world.wall_outlets[0]
		var p_cable := PowerCable3D.new()
		p_cable.configure("cable_power_std", "power", 2.6)
		world.add_child(p_cable)
		p_cable.attach_ports(rig.power_port, outlet.cable_port)
		_assert(rig.is_power_energized(), "PCRig energized via PowerCable3D -> WallOutlet")

		# Verify boot blocked before internal PSU cables
		var pre_cable_boot: Dictionary = rig.toggle_power()
		_assert(pre_cable_boot.get("powered", false) == false, "PCRig boot blocked before internal PSU cables")

		var connected_internal := rig.connect_all_internal_cables()
		_assert(connected_internal == 3, "Connected all 3 internal PSU cables (24-pin, CPU 8-pin, GPU 8-pin)")

		var boot_res: Dictionary = rig.toggle_power()
		_assert(boot_res.get("powered", false) == true, "PCRig boots cleanly after full PCBS build + internal & external cables")
		_assert(rig.is_network_connected() == false, "PCRig not networked before Blue Network Cable")
		await tree.create_timer(0.25).timeout
		_assert(GameState.active_rig_tf == 0.0, "Un-networked PC contributes 0.0 TF to cluster")

		# Connect Blue Network Cable: PCRig -> GarageRouter
		var router := world.garage_router
		var n_cable := PowerCable3D.new()
		n_cable.configure("cable_net_std", "network", 2.8)
		world.add_child(n_cable)
		n_cable.attach_ports(rig.network_port, router.get_best_open_port("network"))
		_assert(rig.is_network_connected(), "PCRig networked via Blue Network Cable -> GarageRouter")
		await tree.create_timer(0.25).timeout
		_assert(GameState.active_rig_tf >= 1.0, "Networked PCRig pools compute_tf >= 1.0 (%s)" % str(GameState.active_rig_tf))

		# Multi-PC Chaining via PowerStripProp & NetworkSwitchProp
		var strip := InfraProps.PowerStripProp.new()
		world.add_child(strip)
		var sw := InfraProps.NetworkSwitchProp.new()
		world.add_child(sw)
		var rig2 := PCRig.new()
		rig2.rig_id = "rig_2"
		world.add_child(rig2)
		await tree.process_frame
		rig2.toggle_side_panel(true)
		for pid in ["mobo_plinth_b1", "cpu_scrap_core"]:
			rig2.install_part_by_id(pid)
		rig2.apply_thermal_paste()
		for pid in ["cooler_stock", "ram_tally_4", "ssd_burrow_250", "psu_hearth_300", "gpu_varro_spark"]:
			rig2.install_part_by_id(pid)
		rig2.connect_all_internal_cables()

		var c_wall_strip := PowerCable3D.new()
		c_wall_strip.configure("cable_power_std", "power", 2.6)
		world.add_child(c_wall_strip)
		c_wall_strip.attach_ports(strip.input_port, world.wall_outlets[1].cable_port)

		var c_strip_rig2 := PowerCable3D.new()
		c_strip_rig2.configure("cable_power_std", "power", 2.6)
		world.add_child(c_strip_rig2)
		c_strip_rig2.attach_ports(rig2.power_port, strip.get_best_open_port("power", "source"))

		var c_router_sw := PowerCable3D.new()
		c_router_sw.configure("cable_net_std", "network", 2.8)
		world.add_child(c_router_sw)
		c_router_sw.attach_ports(sw.uplink_port, router.get_best_open_port("network"))

		var c_sw_rig2 := PowerCable3D.new()
		c_sw_rig2.configure("cable_net_std", "network", 2.8)
		world.add_child(c_sw_rig2)
		c_sw_rig2.attach_ports(rig2.network_port, sw.get_best_open_port("network", "source"))

		_assert(rig2.is_power_energized(), "2nd PCRig energized through PowerStripProp")
		_assert(rig2.is_network_connected(), "2nd PCRig networked through NetworkSwitchProp")
		rig2.toggle_power()
		await tree.create_timer(0.25).timeout
		_assert(GameState.active_rig_tf >= 2.6, "Multi-PC compute pooling combines TF >= 2.6 (%s)" % str(GameState.active_rig_tf))

		# Unplugging cable cleanly drops power/network state
		var detached_id := c_sw_rig2.detach_and_get_part_id()
		_assert(detached_id == "cable_net_std", "Detaching cable returns exact part_id")
		_assert(rig2.is_network_connected() == false, "Detaching network cable disconnects 2nd PCRig")

	# 3. Verify Circuit Breaker & Thermal Sim
	GameState.circuit_max_watts = 50.0
	await tree.create_timer(0.35).timeout
	_assert(GameState.breaker_tripped == true, "Breaker trips when load exceeds circuit_max_watts")

	GameState.circuit_max_watts = 2400.0
	GameState.breaker_tripped = false
	if rig != null and not rig.is_powered:
		rig.toggle_power()
	GameState.room_temp_c = 80.0
	GameState.garage_door_open = true
	await tree.create_timer(0.35).timeout
	_assert(GameState.room_temp_c < 80.0, "Room cools down when garage door is open (temp=%f)" % GameState.room_temp_c)

	# 4. Verify Delivery Box Spawning & Interactable Prompts
	var before_count: int = world.get_child_count()
	GameEvents.part_ordered.emit("prop_box_fan")
	await tree.process_frame
	_assert(world.get_child_count() == before_count + 1, "Ordering part spawns DeliveryBox in GarageWorld")

	var player: PlayerController = main_inst.get_node("PlayerController") as PlayerController
	_assert(player.raycast.collision_mask == 3, "Player raycast hits layers 1 & 2")
	var rig_prompt := rig.get_interaction_prompt(null, null)
	_assert(rig_prompt.length() > 0, "PCRig.get_interaction_prompt(null, null) works: " + rig_prompt)

	var probe_item := HardwareItem.new()
	probe_item.part_id = "gpu_varro_pulse4"
	world.add_child(probe_item)
	await tree.process_frame
	_assert(probe_item.get_interaction_prompt(player).length() > 0, "HardwareItem.get_interaction_prompt works")

	var probe_box := DeliveryBox.new()
	probe_box.part_id = "ram_tally_8"
	world.add_child(probe_box)
	await tree.process_frame
	_assert(probe_box.get_interaction_prompt(player).length() > 0, "DeliveryBox.get_interaction_prompt works")

	var probe_fan := BoxFanProp.new()
	world.add_child(probe_fan)
	await tree.process_frame
	_assert(probe_fan.get_interaction_prompt(player).length() > 0, "BoxFanProp.get_interaction_prompt works")
	probe_fan.interact(player)
	_assert(probe_fan.is_on == false, "BoxFanProp.interact(player) toggles fan")

	# 5. Verify Wave 1 Blender .glb Assets & Verlet Cable Physics
	var glb_parts := [
		"case_stanza_scrap", "case_stanza_mid",
		"mobo_plinth_b1", "mobo_plinth_duo",
		"cpu_scrap_core", "cpu_workhorse_8",
		"ram_tally_4", "ram_tally_8", "ram_tally_16", "ram_tally_32",
		"ssd_burrow_250", "ssd_burrow_1tb",
		"gpu_varro_spark", "gpu_varro_pulse4", "gpu_varro_surge12", "gpu_varro_apex40",
		"psu_hearth_300", "psu_hearth_650", "psu_hearth_1200",
		"fan_breeze_120", "prop_box_fan", "prop_power_strip", "prop_net_switch",
		"cooler_stock", "cooler_tower_dual"
	]
	for pid in glb_parts:
		var spec := PartCatalog.get_part(pid)
		var gpath := str(spec.get("mesh_glb_path", ""))
		_assert(gpath != "" and ResourceLoader.exists(gpath), "PartCatalog .glb wired & exists: " + pid)
		var mesh_node := HardwareMeshFactory.build_mesh(pid)
		_assert(mesh_node != null, "HardwareMeshFactory builds .glb for " + pid)
		if mesh_node != null:
			mesh_node.queue_free()

	var wave2_extra := [
		"prop_garage_router", "tool_thermal_paste", "tool_screwdriver",
		"rack_corbel_n4", "server_node_1u", "server_node_4u_gpu",
		"open_frame_rig", "ac_gale_glacier_30", "cooling_brightwire_cdu", "prop_workbench"
	]
	for w2_id in wave2_extra:
		var w2_path := "res://assets/models/%s.glb" % w2_id
		_assert(ResourceLoader.exists(w2_path), "Wave 2 .glb exists: " + w2_id)
		var sc := ResourceLoader.load(w2_path) as PackedScene
		_assert(sc != null, "Wave 2 .glb loads as PackedScene: " + w2_id)

	# Verify VerletCableSim gravity sag, floor clamp, and sleep settling
	var vc_test := PowerCable3D.new()
	vc_test.configure("cable_power_std", "power", 2.6)
	world.add_child(vc_test)
	var p_start := Vector3(-0.5, 1.0, 0.0)
	var p_end := Vector3(0.5, 1.0, 0.0)
	vc_test.setup(p_start, p_end)
	_assert(vc_test.verlet_sim != null, "PowerCable3D uses VerletCableSim")
	await tree.create_timer(1.8).timeout
	var mid_idx := vc_test.verlet_sim.node_count / 2
	var mid_y := vc_test.verlet_sim.positions[mid_idx].y
	_assert(mid_y < 1.0 and mid_y >= 0.0, "Verlet cable sags under gravity & stays above floor (mid_y=%.3f)" % mid_y)
	_assert(vc_test.is_settled(), "Verlet cable settles cleanly into sleep state")

	# 6. Verify Phase 1 Rework: Targeted Removal Dependencies, Moveable PC Case, WorkbenchMode & DevPalace
	var dep_fail := rig.remove_part_in_slot("CPU")
	_assert(bool(dep_fail.get("ok", false)) == false, "Cannot remove CPU while CPU_COOLER is mounted")
	var cooler_rem := rig.remove_part_in_slot("CPU_COOLER")
	_assert(bool(cooler_rem.get("ok", false)) == true, "Removed CPU_COOLER directly via remove_part_in_slot")
	var cpu_rem := rig.remove_part_in_slot("CPU")
	_assert(bool(cpu_rem.get("ok", false)) == true, "Removed CPU after CPU_COOLER was removed")

	# Moveable PC Case preserves installed parts while moving
	var pre_move_parts := rig.installed_parts.size()
	rig.prepare_for_pickup()
	_assert(rig.visible == false, "PCRig hides during pickup carry")
	rig.finish_placement(Vector3(0.5, 0.78, -2.5), deg_to_rad(45.0))
	_assert(rig.visible == true and rig.installed_parts.size() == pre_move_parts, "PCRig placement restores visibility & preserves installed parts")

	# PCWorkbenchMode presets & tools
	var wb: PCWorkbenchMode = main_inst.get_node("PCWorkbenchMode") as PCWorkbenchMode
	GameEvents.build_mode_requested.emit(rig)
	await tree.process_frame
	_assert(wb.is_active == true, "PCWorkbenchMode activates on build_mode_requested")
	wb.set_view_preset("rear", true)
	wb.set_view_preset("front", true)
	wb.set_view_preset("top", true)
	wb.set_view_preset("interior", true)
	wb.set_tool(PCWorkbenchMode.Tool.REMOVE)
	wb.set_tool(PCWorkbenchMode.Tool.PASTE)
	wb.set_tool(PCWorkbenchMode.Tool.CABLES)
	wb.set_tool(PCWorkbenchMode.Tool.INSTALL)
	wb.exit_build_mode()
	await tree.process_frame
	_assert(wb.is_active == false, "PCWorkbenchMode exits cleanly")

	# HardwareItem hover & reset_to_empty
	var hi_test := HardwareItem.new()
	hi_test.part_id = "ram_tally_8"
	hi_test.start_frozen_on_table = true
	world.add_child(hi_test)
	await tree.process_frame
	hi_test.set_hovered(true)
	_assert(hi_test.is_hovered == true, "HardwareItem.set_hovered(true) activates hover")
	hi_test.set_hovered(false)
	rig.reset_to_empty("case_stanza_mid")
	_assert(rig.installed_parts.size() == 1 and rig.side_panel_open == false, "PCRig.reset_to_empty resets rig cleanly")

	# Load Dev Palace scene
	var dev_scene := load("res://scenes/dev_palace.tscn") as PackedScene
	_assert(dev_scene != null, "Load dev_palace.tscn")
	if dev_scene != null:
		var dev_inst := dev_scene.instantiate()
		tree.root.add_child(dev_inst)
		await tree.process_frame
		_assert(dev_inst.get("primary_rig") != null, "DevPalace Station 1 primary_rig exists")
		_assert(dev_inst.get("secondary_rig") != null, "DevPalace Station 1 secondary_rig exists")
		_assert(dev_inst.get_node_or_null("PCWorkbenchMode") != null, "DevPalace PCWorkbenchMode exists")
		_assert(dev_inst.get_node_or_null("PCBuildOverlay") != null, "DevPalace PCBuildOverlay exists")
		dev_inst.queue_free()

	_finish(_failures)

func _finish(exit_code: int) -> void:
	if _finished:
		return
	_finished = true
	var summary := "\n".join(_results)
	summary += "\nTOTAL FAILURES: %d\n" % _failures
	var f := FileAccess.open("res://verify_result.txt", FileAccess.WRITE)
	if f != null:
		f.store_string(summary)
		f.close()
	print(summary)
	get_tree().quit(exit_code)
