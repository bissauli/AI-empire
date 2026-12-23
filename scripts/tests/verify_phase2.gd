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


func _verify_session_state() -> void:
	var initial := GameState.money
	GameState.money = 20.0
	var changes: Array[float] = []
	var record := func(amount: float) -> void: changes.append(amount)
	GameEvents.money_changed.connect(record)

	for invalid in [-1.0, INF, -INF, NAN]:
		_assert(not GameState.spend_money(invalid), "Reject invalid purchase amount %s" % str(invalid))
		GameState.add_money(invalid)
		GameState.money = invalid
	_assert(not GameState.spend_money(21.0), "Reject purchases above the balance")
	GameState.money = 20.0
	GameState.add_money(0.0)
	_assert(GameState.money == 20.0 and changes.is_empty(), "Invalid or unchanged balances emit no events")
	_assert(GameState.spend_money(5.0) and GameState.money == 15.0, "Purchase debits the exact price")
	GameState.add_money(2.0)
	_assert(GameState.money == 17.0 and changes == [15.0, 17.0], "Each debit and credit emits the new balance once")
	GameEvents.money_changed.disconnect(record)
	GameState.money = initial
	_assert(GameState.money == initial, "Restore session balance")

	for action in [&"interact", &"drop", &"rotate_part", &"build_mode", &"move_rig"]:
		_assert(not InputMap.has_action(action), "Retired action %s stays unregistered" % action)


func _run() -> void:
	_verify_session_state()
	# 1. PartRegistry autoload & .tres auto-discovery
	_assert(PartRegistry != null, "PartRegistry autoload exists")
	_assert(PartRegistry.count() >= 4, "PartRegistry auto-loaded >= 4 parts (got %d)" % PartRegistry.count())

	# 2. Validate rack_corbel_n4
	var rack: PartData = PartRegistry.get_part("rack_corbel_n4")
	_assert(rack != null, "Loaded rack_corbel_n4.tres")
	if rack != null:
		_assert(rack.is_rack() == true, "rack_corbel_n4.is_rack() == true")
		_assert(rack.rack_unit_capacity == 42, "rack_corbel_n4 has 42U capacity")
		_assert(rack.connectors.size() == 2, "rack_corbel_n4 has 2 connectors")
		_assert(rack.get_effective_visual_scene() != null, "rack_corbel_n4 visual scene loads")

	# 3. Validate server_node_4u_gpu
	var chassis: PartData = PartRegistry.get_part("server_node_4u_gpu")
	_assert(chassis != null, "Loaded part_chassis_server_4u.tres")
	if chassis != null:
		_assert(chassis.size_u == 4, "server_node_4u_gpu size_u == 4")
		_assert(chassis.is_container == true, "server_node_4u_gpu is_container == true")
		_assert(chassis.provided_slots.size() == 2, "server_node_4u_gpu has 2 provided_slots")
		var gpu0: SlotDef = chassis.get_slot_def("gpu_0")
		_assert(gpu0 != null and gpu0.accepted_tags.has("gpu"), "gpu_0 slot accepts 'gpu' tag")
		_assert(chassis.connectors.size() == 1, "server_node_4u_gpu has 1 connector")

	# 4. Validate gpu_varro_apex40
	var gpu: PartData = PartRegistry.get_part("gpu_varro_apex40")
	_assert(gpu != null, "Loaded part_gpu_varro_apex40.tres")
	if gpu != null:
		_assert(gpu.has_tag("gpu"), "gpu_varro_apex40 has 'gpu' tag")
		_assert(is_equal_approx(gpu.power_draw_w, 450.0), "gpu_varro_apex40 power_draw_w == 450.0")
		_assert(gpu.sound_profile != null, "gpu_varro_apex40 has sound_profile")

	# 5. Validate cable_power_std
	var cable: PartData = PartRegistry.get_part("cable_power_std")
	_assert(cable != null, "Loaded part_cable_power_std.tres")
	if cable != null:
		_assert(cable.is_cable() == true, "cable_power_std.is_cable() == true")
		_assert(cable.placeable_on_surface == true, "cable_power_std is placeable on surface")
		_assert(is_equal_approx(cable.cable_max_length_m, 2.6), "cable_power_std max length == 2.6m")

	# 6. Validate FeelConfig
	var feel_res := ResourceLoader.load("res://resources/config/default_feel_config.tres")
	_assert(feel_res is FeelConfig, "default_feel_config.tres loads as FeelConfig")
	if feel_res is FeelConfig:
		var fc := feel_res as FeelConfig
		_assert(fc.snap_slide_duration_s + fc.snap_settle_duration_s < 0.20, "Snap + settle duration < 200ms (FS-3.6)")

	# 7. Zero-code dynamic registration check
	var custom_part := PartData.new()
	custom_part.id = "test_dynamic_gpu"
	custom_part.display_name = "Test Dynamic GPU"
	custom_part.category = PartData.Category.GPU
	custom_part.compatibility_tags = ["gpu", "pcie_x16"]
	_assert(PartRegistry.register_part(custom_part), "Dynamic PartData registers into PartRegistry")
	_assert(PartRegistry.get_part("test_dynamic_gpu") == custom_part, "PartRegistry.get_part finds dynamic part")
	_assert(PartRegistry.get_parts_with_tag("gpu").has(custom_part), "PartRegistry.get_parts_with_tag finds dynamic part")
	_assert(PartRegistry.unregister_part("test_dynamic_gpu"), "Dynamic part unregisters cleanly")

	# 8. GameEvents typed signals check (both new and legacy)
	var required_signals: Array[StringName] = [
		&"money_changed",
		&"rig_updated",
		&"part_ordered",
		&"build_mode_requested",
		&"interaction_state_changed",
		&"hover_target_changed",
		&"part_picked_up",
		&"part_placed",
		&"slot_part_attached",
		&"slot_part_detached",
		&"slot_attach_rejected",
		&"cable_connected",
		&"cable_disconnected",
		&"container_power_changed",
		&"command_history_changed",
		&"sfx_requested",
		&"vfx_requested"
	]
	for sig in required_signals:
		_assert(GameEvents.has_signal(sig), "GameEvents has signal '%s'" % String(sig))

	# 9. Task 2.2: Rack U-bay placement & collision rules
	var rack_m := ContainerModel.create("rack_corbel_n4", "rack_test_1")
	rack_m.world_position = Vector3(2.0, 0.0, -1.5)
	var chassis_m := ContainerModel.create("server_node_4u_gpu", "srv_4u_1")
	var rack_inst_res := rack_m.install_in_rack_u(1, chassis_m)
	_assert(rack_inst_res.ok, "Installed 4U chassis into rack at U1")
	_assert(rack_m.get_used_u_count() == 4, "Rack used U count == 4 (got %d)" % rack_m.get_used_u_count())
	_assert(rack_m.get_free_u_count() == 38, "Rack free U count == 38 (got %d)" % rack_m.get_free_u_count())
	_assert(rack_m.is_u_free(4) == false and rack_m.is_u_free(5) == true, "Rack U4 occupied, U5 free")

	var chassis_overlap := ContainerModel.create("server_node_4u_gpu", "srv_4u_overlap")
	var overlap_res := rack_m.install_in_rack_u(3, chassis_overlap)
	_assert(not overlap_res.ok and overlap_res.reason.contains("occupied"), "Overlapping U3 install rejected with plain-language reason")

	var chassis_oob := ContainerModel.create("server_node_4u_gpu", "srv_4u_oob")
	var oob_res := rack_m.install_in_rack_u(40, chassis_oob)
	_assert(not oob_res.ok and oob_res.reason.contains("42U"), "Out-of-height U40 install rejected with 42U limit reason")

	var loose_gpu := ContainerModel.create("gpu_varro_apex40", "gpu_loose_test")
	var tag_res := rack_m.install_in_rack_u(10, loose_gpu)
	_assert(not tag_res.ok and tag_res.reason.contains("not rack-mountable"), "Non-rackable GPU rejected from rack bay")

	# 10. Task 2.2: BuildSlot node signals, access-panel check & stats rollup
	var feel_cfg := feel_res as FeelConfig
	var gpu_slot := BuildSlot.new()
	gpu_slot.configure_from_def(chassis_m.get_slot_def("gpu_0"), chassis_m, feel_cfg)
	add_child(gpu_slot)

	var counts := {"attached": 0, "detached": 0, "rejected": 0}
	gpu_slot.part_attached.connect(func(_s: BuildSlot, _p: ContainerModel) -> void: counts["attached"] += 1)
	gpu_slot.part_detached.connect(func(_s: BuildSlot, _p: ContainerModel) -> void: counts["detached"] += 1)
	gpu_slot.attach_rejected.connect(func(_s: BuildSlot, _pd: PartData, _r: String) -> void: counts["rejected"] += 1)

	var gpu_inst := ContainerModel.create("gpu_varro_apex40", "gpu_inst_1")
	var closed_res := gpu_slot.try_attach(gpu_inst)
	_assert(not closed_res.ok and closed_res.reason.to_lower().contains("access panel"), "BuildSlot rejects install when access panel closed")
	_assert(counts["rejected"] == 1, "BuildSlot emitted attach_rejected signal")

	chassis_m.set_panel_open(true)
	var open_res := gpu_slot.try_attach(gpu_inst)
	_assert(open_res.ok and gpu_slot.is_occupied(), "BuildSlot attaches GPU when access panel open")
	_assert(counts["attached"] == 1, "BuildSlot emitted part_attached signal")
	_assert(is_equal_approx(rack_m.get_total_power_draw_w(), 550.0), "Recursive power draw == 550W (15+85+450)")
	_assert(is_equal_approx(rack_m.get_total_compute_tf(), 41.5), "Recursive compute == 41.5 TF (1.5+40.0)")
	_assert(rack_m.get_total_ram_gb() == 32, "Recursive RAM == 32 GB")

	var boot_unpowered := CompatibilityEngine.diagnose_boot(chassis_m, false)
	_assert(boot_unpowered.size() == 1 and boot_unpowered[0].contains("No power"), "diagnose_boot reports missing power when unpowered")
	var boot_powered := CompatibilityEngine.diagnose_boot(chassis_m, true)
	_assert(boot_powered.is_empty(), "diagnose_boot returns empty when powered & GPU installed")

	# 11. Task 2.2: Cable compatibility & CableConnectionData
	var port_pdu_out := rack.get_connector_def("rack_pdu_out_0")
	var port_srv_in := chassis.get_connector_def("psu_ac_in")
	var cab_ok := CompatibilityEngine.can_connect_cable(cable, port_pdu_out, false, rack_m.instance_id, port_srv_in, false, chassis_m.instance_id, 1.2)
	_assert(cab_ok.ok, "Cable compatibility passes for rack PDU -> server PSU at 1.2m")
	var cab_short := CompatibilityEngine.can_connect_cable(cable, port_pdu_out, false, rack_m.instance_id, port_srv_in, false, chassis_m.instance_id, 3.5)
	_assert(not cab_short.ok and cab_short.reason.contains("too short"), "Cable compatibility rejects 3.5m > 2.6m")
	var cab_self := CompatibilityEngine.can_connect_cable(cable, port_pdu_out, false, rack_m.instance_id, port_srv_in, false, rack_m.instance_id, 1.0)
	_assert(not cab_self.ok and cab_self.reason.contains("itself"), "Cable compatibility rejects self-connection")

	var conn := CableConnectionData.create("cab_1", "cable_power_std", rack_m.instance_id, "rack_pdu_out_0", chassis_m.instance_id, "psu_ac_in")
	_assert(rack_m.add_cable(conn), "Added CableConnectionData to rack")
	_assert(rack_m.is_connector_occupied(chassis_m.instance_id, "psu_ac_in"), "Connector marked occupied on rack model")

	# 12. Task 2.2: BuildSerializer Save/Load round-trip
	var save_path := "user://verify_phase2_rack.json"
	var save_err := BuildSerializer.save_to_file(rack_m, save_path)
	_assert(save_err == OK, "BuildSerializer.save_to_file succeeded")
	var reloaded := BuildSerializer.load_from_file(save_path)
	_assert(reloaded != null, "BuildSerializer.load_from_file returned ContainerModel")
	if reloaded != null:
		_assert(reloaded.equals_data(rack_m), "Reloaded rack equals original identically")
		_assert(reloaded.get_used_u_count() == 4, "Reloaded rack preserves 4U occupancy")
		_assert(is_equal_approx(reloaded.get_total_power_draw_w(), 550.0), "Reloaded rack preserves 550W power draw")
		_assert(reloaded.cables.size() == 1, "Reloaded rack preserves 1 cable connection")
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))

	# 13. Task 2.2: BuildSlot.try_detach & zero-code new-part round-trip
	var detach_out := gpu_slot.try_detach()
	var detach_res := detach_out.get("result") as CompatibilityResult
	_assert(detach_res != null and detach_res.ok and not gpu_slot.is_occupied(), "BuildSlot.try_detach empties slot")
	_assert(counts["detached"] == 1, "BuildSlot emitted part_detached signal")

	var zc_gpu := PartData.new()
	zc_gpu.id = "zero_code_gpu"
	zc_gpu.display_name = "Zero-Code GPU"
	zc_gpu.category = PartData.Category.GPU
	zc_gpu.size_u = 2
	zc_gpu.power_draw_w = 200.0
	zc_gpu.compatibility_tags = ["gpu", "pcie_x16"]
	PartRegistry.register_part(zc_gpu)
	var zc_inst := ContainerModel.create("zero_code_gpu", "zc_gpu_1")
	_assert(gpu_slot.try_attach(zc_inst).ok, "Zero-code GPU installs into BuildSlot")
	var zc_json := BuildSerializer.to_json(rack_m)
	var zc_reloaded := BuildSerializer.from_json(zc_json)
	_assert(zc_reloaded != null and zc_reloaded.equals_data(rack_m), "Zero-code GPU build round-trips via JSON")
	PartRegistry.unregister_part("zero_code_gpu")

	# 14. Task 2.3: InteractionStateMachine transitions & nested Esc unwind
	var ism := InteractionStateMachine.new()
	_assert(ism.current_state == InteractionStateMachine.State.IDLE, "InteractionStateMachine starts in IDLE")
	_assert(not ism.transition_to(InteractionStateMachine.State.ROUTING_CABLE), "Invalid direct IDLE -> ROUTING_CABLE blocked")
	_assert(ism.transition_to(InteractionStateMachine.State.HOVERING), "IDLE -> HOVERING succeeds")
	_assert(ism.transition_to(InteractionStateMachine.State.CARRYING), "HOVERING -> CARRYING succeeds")
	_assert(ism.transition_to(InteractionStateMachine.State.ROUTING_CABLE), "CARRYING -> ROUTING_CABLE succeeds")
	_assert(ism.step_back() == InteractionStateMachine.State.CARRYING, "step_back from ROUTING_CABLE returns cable to CARRYING")
	_assert(ism.enter_inspect(rack_m) and ism.inspect_stack.size() == 1, "enter_inspect(rack) sets depth 1")
	_assert(ism.enter_inspect(chassis_m) and ism.inspect_stack.size() == 2 and ism.get_active_inspect_container() == chassis_m, "Nested enter_inspect(chassis) sets depth 2")
	_assert(ism.step_back() == InteractionStateMachine.State.INSPECTING and ism.get_active_inspect_container() == rack_m, "step_back unwinds nested chassis back to rack")
	_assert(ism.step_back() == InteractionStateMachine.State.IDLE and not ism.is_inspecting(), "step_back from rack returns cleanly to IDLE")
	ism.enter_inspect(rack_m)
	ism.force_reset_to_idle()
	_assert(ism.current_state == InteractionStateMachine.State.IDLE and not ism.is_inspecting(), "force_reset_to_idle clears stack & returns to IDLE")

	# 15. Task 2.3: CommandHistory Undo/Redo & Wired Container Move (FS-4.6)
	var rack_u := ContainerModel.create("rack_corbel_n4", "rack_undo_1")
	var chassis_u := ContainerModel.create("server_node_4u_gpu", "srv_undo_1")
	var gpu_u := ContainerModel.create("gpu_varro_apex40", "gpu_undo_1")
	var history := CommandHistory.new()
	history.configure(feel_cfg)

	_assert(history.execute_command(BuildCommands.InstallPartCommand.new(rack_u, "u_1", chassis_u)).ok, "Cmd: Install 4U chassis in U1")
	_assert(history.execute_command(BuildCommands.TogglePanelCommand.new(chassis_u, true)).ok, "Cmd: Open chassis access panel")
	_assert(history.execute_command(BuildCommands.InstallPartCommand.new(chassis_u, "gpu_0", gpu_u)).ok, "Cmd: Install GPU in gpu_0")
	var cab_u := CableConnectionData.create("cab_u1", "cable_power_std", rack_u.instance_id, "rack_pdu_out_0", chassis_u.instance_id, "psu_ac_in")
	_assert(history.execute_command(BuildCommands.ConnectCableCommand.new(rack_u, cab_u)).ok, "Cmd: Connect power cable")
	_assert(history.execute_command(BuildCommands.MoveContainerCommand.new(chassis_u, Vector3(3.0, 0.8, 0.0), Vector3(0.0, 90.0, 0.0), rack_u)).ok, "Cmd: Move wired chassis")
	_assert(chassis_u.world_position.is_equal_approx(Vector3(3.0, 0.8, 0.0)), "Moved chassis has new world_position")
	_assert(rack_u.cables.is_empty(), "Moving wired chassis unplugged attached external cable (FS-4.6)")
	_assert(chassis_u.is_slot_occupied("gpu_0"), "Moving wired chassis preserved internal GPU")

	_assert(history.undo(), "Undo MoveContainerCommand")
	_assert(chassis_u.world_position.is_equal_approx(Vector3.ZERO) and rack_u.cables.size() == 1, "Undo move restored position AND reconnected cable")

	_assert(history.execute_command(BuildCommands.RemovePartCommand.new(chassis_u, "gpu_0")).ok, "Cmd: Remove GPU from gpu_0")
	_assert(not chassis_u.is_slot_occupied("gpu_0"), "GPU removed from gpu_0")

	while history.can_undo():
		_assert(history.undo(), "Undo step succeeded")
	_assert(rack_u.installed_slots.is_empty() and rack_u.cables.is_empty(), "Full undo returns rack to empty state")

	while history.can_redo():
		_assert(history.redo(), "Redo step succeeded")
	_assert(rack_u.is_slot_occupied("u_1") and rack_u.cables.size() == 1 and not chassis_u.is_slot_occupied("gpu_0"), "Full redo restores exact final state")

	var retry := CommandHistory.new()
	var host := ContainerModel.create("server_node_4u_gpu", "retry_host")
	host.panel_open = true
	_assert(retry.execute_command(BuildCommands.InstallPartCommand.new(host, "gpu_0", gpu_u)).ok and retry.undo(), "Prepare retryable GPU placement")
	host.panel_open = false
	_assert(not retry.redo() and retry.get_redo_count() == 1, "Blocked redo stays available")
	host.panel_open = true
	_assert(retry.redo() and host.is_slot_occupied("gpu_0"), "Redo succeeds once the blocker is resolved")

	var trim_hist := CommandHistory.new()
	trim_hist.max_depth = 3
	var trim_chassis := ContainerModel.create("server_node_4u_gpu", "srv_trim")
	for _i in range(5):
		trim_hist.execute_command(BuildCommands.TogglePanelCommand.new(trim_chassis, not trim_chassis.panel_open))
	_assert(trim_hist.get_undo_count() == 3, "CommandHistory trims undo stack to max_depth (3)")

	# 16. Task 2.3: BuildInput desktop InputMap actions
	BuildInput.ensure_default_actions()
	var missing_actions: Array[String] = []
	for act in BuildInput.ALL_ACTIONS:
		if not InputMap.has_action(act):
			missing_actions.append(String(act))
	_assert(missing_actions.is_empty(), "BuildInput registered all %d desktop actions" % BuildInput.ALL_ACTIONS.size())

	# 17. Phase 2 Exit Check: Real .tres file zero-code discovery + populated rack Save/Load
	var temp_tres_path := "res://resources/parts/_temp_exit_check_gpu.tres"
	var temp_tres_content := """[gd_resource type="Resource" script_class="PartData" load_steps=2 format=3]

[ext_resource type="Script" path="res://scripts/build/part_data.gd" id="1_part"]

[resource]
script = ExtResource("1_part")
id = "exit_check_gpu"
display_name = "Exit Check GPU"
category = 7
size_u = 2
power_draw_w = 310.0
compatibility_tags = Array[String](["gpu", "pcie_x16"])
"""
	var tf := FileAccess.open(temp_tres_path, FileAccess.WRITE)
	_assert(tf != null, "Created temporary .tres file for zero-code exit check")
	if tf != null:
		tf.store_string(temp_tres_content)
		tf.close()
	PartRegistry.reload_from_directory()
	_assert(PartRegistry.has_part("exit_check_gpu"), "PartRegistry discovered brand-new .tres file with zero code changes")

	var ec_gpu := ContainerModel.create("exit_check_gpu", "ec_gpu_1")
	_assert(history.execute_command(BuildCommands.InstallPartCommand.new(chassis_u, "gpu_0", ec_gpu)).ok, "Installed .tres-only GPU into chassis")
	var ec_json := BuildSerializer.to_json(rack_u)
	var ec_reloaded := BuildSerializer.from_json(ec_json)
	_assert(ec_reloaded != null and ec_reloaded.equals_data(rack_u), "Populated rack with .tres-only GPU saves & reloads identically")
	_assert(is_equal_approx(ec_reloaded.get_total_power_draw_w(), 410.0), "Reloaded rack total power draw == 410W (15+85+310)")

	if FileAccess.file_exists(temp_tres_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temp_tres_path))
	PartRegistry.reload_from_directory()

	_lines.append("TOTAL FAILURES: %d" % _failures)
	print("\n".join(_lines))
	get_tree().quit(_failures)
