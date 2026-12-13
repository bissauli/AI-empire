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
	# 1. Build a synthetic Blender-style exported chassis scene
	var root := Node3D.new()
	root.name = "part_chassis_test_v1"

	var shared_mat := StandardMaterial3D.new()
	shared_mat.albedo_color = Color(0.2, 0.22, 0.26)

	for lod_idx in range(3):
		var lod_mesh := MeshInstance3D.new()
		lod_mesh.name = "Chassis_LOD%d" % lod_idx
		var bm := BoxMesh.new()
		bm.size = Vector3(0.44, 0.176, 0.70)
		lod_mesh.mesh = bm
		lod_mesh.material_override = shared_mat
		lod_mesh.position = Vector3(0.0, 0.088, 0.0)
		root.add_child(lod_mesh)
		lod_mesh.owner = root

	var col_mesh := MeshInstance3D.new()
	col_mesh.name = "COL_chassis_hull"
	var cbm := BoxMesh.new()
	cbm.size = Vector3(0.44, 0.176, 0.70)
	col_mesh.mesh = cbm
	col_mesh.position = Vector3(0.0, 0.088, 0.0)
	root.add_child(col_mesh)
	col_mesh.owner = root

	var sock_gpu := Marker3D.new()
	sock_gpu.name = "SOCK_GPU_0"
	sock_gpu.position = Vector3(-0.07, 0.09, 0.02)
	root.add_child(sock_gpu)
	sock_gpu.owner = root

	var port_pwr := Marker3D.new()
	port_pwr.name = "PORT_PWR_IN"
	port_pwr.position = Vector3(0.15, 0.05, -0.34)
	port_pwr.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	root.add_child(port_pwr)
	port_pwr.owner = root

	var panel := MeshInstance3D.new()
	panel.name = "PANEL_LID"
	var pbm := BoxMesh.new()
	pbm.size = Vector3(0.42, 0.01, 0.66)
	panel.mesh = pbm
	panel.material_override = shared_mat
	panel.position = Vector3(0.0, 0.17, 0.0)
	root.add_child(panel)
	panel.owner = root

	var led := MeshInstance3D.new()
	led.name = "LED_POWER"
	var lbm := BoxMesh.new()
	lbm.size = Vector3(0.012, 0.012, 0.008)
	led.mesh = lbm
	led.position = Vector3(-0.18, 0.10, 0.352)
	root.add_child(led)
	led.owner = root

	var fan := MeshInstance3D.new()
	fan.name = "FAN_0"
	var fbm := BoxMesh.new()
	fbm.size = Vector3(0.08, 0.02, 0.08)
	fan.mesh = fbm
	fan.material_override = shared_mat
	fan.position = Vector3(0.0, 0.08, 0.25)
	root.add_child(fan)
	fan.owner = root

	# 2. Run PartImportPostProcessor
	PartImportPostProcessor.process_scene(root)
	await get_tree().process_frame

	var lod0 := root.find_child("Chassis_LOD0", true, false) as GeometryInstance3D
	var lod1 := root.find_child("Chassis_LOD1", true, false) as GeometryInstance3D
	var lod2 := root.find_child("Chassis_LOD2", true, false) as GeometryInstance3D
	_assert(lod0 != null and is_equal_approx(lod0.visibility_range_end, 6.0), "LOD0 visibility range set (0..6m)")
	_assert(lod1 != null and is_equal_approx(lod1.visibility_range_begin, 6.0) and is_equal_approx(lod1.visibility_range_end, 15.0), "LOD1 visibility range set (6..15m)")
	_assert(lod2 != null and is_equal_approx(lod2.visibility_range_begin, 15.0) and is_equal_approx(lod2.visibility_range_end, 40.0), "LOD2 visibility range set (15..40m)")
	_assert(root.find_child("COL_chassis_hull", true, false) == null, "COL_chassis_hull visual mesh removed after conversion")
	var col_group := root.get_node_or_null("AssetColliders")
	_assert(col_group != null and col_group.get_child_count() == 1 and col_group.get_child(0) is CollisionShape3D, "AssetColliders CollisionShape3D generated")
	_assert(fan.has_meta("spin_fan"), "FAN_0 tagged with spin_fan")
	_assert(sock_gpu.get_meta("asset_marker_kind") == "socket", "SOCK_GPU_0 tagged as socket")
	_assert(port_pwr.get_meta("asset_marker_kind") == "port", "PORT_PWR_IN tagged as port")

	# 3. Save temporary processed PackedScene + PartData .tres
	var temp_scene_path := "res://assets/models/_temp_part_chassis_test_v1.tscn"
	var temp_tres_path := "res://resources/parts/_temp_part_chassis_test.tres"

	var packed := PackedScene.new()
	var pack_err := packed.pack(root)
	_assert(pack_err == OK, "Packed processed Blender-style scene")
	var save_scene_err := ResourceSaver.save(packed, temp_scene_path)
	_assert(save_scene_err == OK, "Saved temporary scene asset")

	var test_pd := PartData.new()
	test_pd.id = "_temp_chassis_pipeline"
	test_pd.display_name = "Pipeline Test 4U Chassis"
	test_pd.category = PartData.Category.CHASSIS
	test_pd.size_u = 4
	test_pd.is_container = true
	test_pd.has_access_panel = true
	test_pd.bounds_size = Vector3(0.44, 0.176, 0.70)
	test_pd.bounds_offset = Vector3(0.0, 0.088, 0.0)
	test_pd.compatibility_tags = ["rack_mountable", "server_chassis"]
	test_pd.visual_scene_path = temp_scene_path
	test_pd.use_glb_visual = true

	var sdef := SlotDef.new()
	sdef.slot_id = "gpu_0"
	sdef.display_name = "PCIe x16 GPU Bay 1"
	sdef.accepted_tags = ["gpu"]
	sdef.size_u = 2
	sdef.socket_empty_name = "SOCK_GPU_0"
	sdef.requires_panel_open = true
	test_pd.provided_slots = [sdef]

	var cdef := ConnectorDef.new()
	cdef.connector_id = "psu_ac_in"
	cdef.display_name = "Server AC Power In"
	cdef.kind = ConnectorDef.Kind.POWER
	cdef.role = ConnectorDef.Role.SINK
	cdef.socket_empty_name = "PORT_PWR_IN"
	test_pd.connectors = [cdef]

	# 4. Run PartAssetValidator (positive + negative Light3D case)
	var v_ok := PartAssetValidator.validate_scene(root, "part_chassis_test_v1.glb", test_pd)
	_assert(v_ok.passed and v_ok.errors.is_empty(), "PartAssetValidator passes valid asset against PartData")

	var bad_light := OmniLight3D.new()
	root.add_child(bad_light)
	var v_bad := PartAssetValidator.validate_scene(root, "part_chassis_test_v1.glb", test_pd)
	_assert(not v_bad.passed and v_bad.errors.size() > 0, "PartAssetValidator rejects Light3D inside part asset")
	root.queue_free()

	var save_tres_err := ResourceSaver.save(test_pd, temp_tres_path)
	_assert(save_tres_err == OK, "Saved temporary PartData .tres")

	# 5. Zero-code PartRegistry discovery + VSPartActor auto-wiring from Empties
	PartRegistry.reload_from_directory()
	var loaded_pd := PartRegistry.get_part("_temp_chassis_pipeline")
	_assert(loaded_pd != null and loaded_pd.use_glb_visual, "PartRegistry loaded new .tres with use_glb_visual=true")

	var model := ContainerModel.create("_temp_chassis_pipeline", "inst_p4_test")
	var actor := VSPartActor.new()
	actor.setup(model, FeelConfig.new(), true)
	add_child(actor)
	await get_tree().process_frame

	_assert(actor._parsed_asset != null and actor._parsed_asset.used_glb, "VSPartActor loaded scene visual via PartAssetLoader")
	_assert(actor.slots.has("gpu_0") and (actor.slots["gpu_0"] as BuildSlot).position.is_equal_approx(Vector3(-0.07, 0.09, 0.02)), "Slot gpu_0 transform came directly from SOCK_GPU_0 Empty")
	_assert(actor.ports.has("psu_ac_in") and (actor.ports["psu_ac_in"] as VSCablePort).position.is_equal_approx(Vector3(0.15, 0.05, -0.34)), "Port psu_ac_in transform came directly from PORT_PWR_IN Empty")
	_assert(actor._access_panel_node != null and actor._power_led_node != null, "VSPartActor auto-wired PANEL_LID and LED_POWER")
	_assert(actor.body != null and actor.body.get_child_count() == 1, "VSPartActor attached custom COL_ hull collider")

	# Install existing GPU into the Blender-positioned slot (open lid first)
	model.panel_open = true
	var gpu_m := ContainerModel.create("gpu_varro_apex40", "inst_p4_gpu")
	var slot_node := actor.slots["gpu_0"] as BuildSlot
	var inst_res := slot_node.try_attach(gpu_m)
	_assert(inst_res.ok and model.is_slot_occupied("gpu_0"), "Existing GPU installs cleanly into Blender-derived slot")

	actor.queue_free()

	# 6. Audit 3 existing .glb files as baseline
	for glb_name in ["rack_corbel_n4.glb", "server_node_4u_gpu.glb", "gpu_varro_apex40.glb"]:
		var gpath: String = "res://assets/models/" + str(glb_name)
		var gpacked := ResourceLoader.load(gpath) as PackedScene
		_assert(gpacked != null, "Loaded existing GLB: " + glb_name)
		if gpacked != null:
			var ginst := gpacked.instantiate()
			var greport := PartAssetValidator.validate_scene(ginst, gpath)
			_lines.append("AUDIT: " + greport.format_summary().split("\n")[0])
			ginst.queue_free()

	# Cleanup temporary files
	for tmp in [temp_scene_path, temp_tres_path]:
		if FileAccess.file_exists(tmp):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
	PartRegistry.reload_from_directory()

	_finish()


func _finish() -> void:
	_lines.append("TOTAL FAILURES: %d" % _failures)
	print("\n".join(_lines))
	get_tree().quit(_failures)
