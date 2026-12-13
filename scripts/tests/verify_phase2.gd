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

	_lines.append("TOTAL FAILURES: %d" % _failures)
	print("\n".join(_lines))
	get_tree().quit(_failures)
