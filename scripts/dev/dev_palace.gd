class_name DevPalace
extends Node3D

const FEEL_CONFIG_PATH: String = "res://resources/config/default_feel_config.tres"
const LAB_PROPS_DIR: String = "res://assets/props/lab"
const MODELS_DIRS: Array[String] = ["res://assets/models", "res://assets/models/parts"]
const SPAWN_POS: Vector3 = Vector3(0.0, 0.05, 5.5)

var _feel: FeelConfig = null
var _player_body: CharacterBody3D = null
var _camera_rig: CameraRig = CameraRig.new()
var _room_movement: RoomMovement = RoomMovement.new()

var _pedestal_mat: StandardMaterial3D = null
var _accent_mat: StandardMaterial3D = null


func _ready() -> void:
	BuildInput.ensure_default_actions()
	if ResourceLoader.exists(FEEL_CONFIG_PATH):
		_feel = ResourceLoader.load(FEEL_CONFIG_PATH) as FeelConfig
	if _feel == null:
		_feel = FeelConfig.new()

	_init_materials()
	_build_studio_environment()
	_build_studio_floor_and_walls()
	_build_player()
	_build_zone_1_registered_parts()
	_build_zone_2_lab_props()
	_build_zone_3_glb_library()
	_build_dev_banner()

	if not OS.has_feature("web") and DisplayServer.get_name() != "headless":
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func _physics_process(delta: float) -> void:
	if _player_body == null:
		return
	_room_movement.step(_player_body, delta, false)
	_camera_rig.update_feedback(delta, false, false, _player_body.velocity.length())


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		var kc := (event as InputEventKey).keycode
		if kc == KEY_ESCAPE:
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
			get_viewport().set_input_as_handled()
			return
		elif kc == KEY_F1:
			_reset_player()
			get_viewport().set_input_as_handled()
			return
		elif kc == KEY_F9:
			get_tree().change_scene_to_file("res://scenes/vertical_slice.tscn")
			get_viewport().set_input_as_handled()
			return
		elif kc == KEY_F10:
			get_tree().change_scene_to_file("res://scenes/cable_lab.tscn")
			get_viewport().set_input_as_handled()
			return

	if _player_body != null and _camera_rig.handle_room_mouse_look(event, _player_body, _feel):
		get_viewport().set_input_as_handled()


func _reset_player() -> void:
	if _player_body == null:
		return
	_player_body.global_position = SPAWN_POS
	_player_body.rotation = Vector3.ZERO
	_player_body.velocity = Vector3.ZERO


func _init_materials() -> void:
	_pedestal_mat = StandardMaterial3D.new()
	_pedestal_mat.albedo_color = Color(0.18, 0.20, 0.24)
	_pedestal_mat.roughness = 0.78

	_accent_mat = StandardMaterial3D.new()
	_accent_mat.albedo_color = Color(0.12, 0.45, 0.78)
	_accent_mat.roughness = 0.55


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
	_add_static_box("StudioFloor", Vector3(0.0, -0.1, 0.0), Vector3(44.0, 0.2, 40.0), floor_mat)

	var grid_mat := StandardMaterial3D.new()
	grid_mat.albedo_color = Color(0.32, 0.36, 0.42)
	grid_mat.roughness = 0.85
	for gx in range(-20, 21, 2):
		_add_static_box("GridX_%d" % gx, Vector3(float(gx), 0.002, 0.0), Vector3(0.03, 0.004, 38.0), grid_mat, false)
	for gz in range(-18, 19, 2):
		_add_static_box("GridZ_%d" % gz, Vector3(0.0, 0.002, float(gz)), Vector3(42.0, 0.004, 0.03), grid_mat, false)

	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.32, 0.35, 0.40)
	wall_mat.roughness = 0.90
	_add_static_box("NorthWall", Vector3(0.0, 2.5, -20.0), Vector3(44.0, 5.0, 0.3), wall_mat)
	_add_static_box("SouthWall", Vector3(0.0, 2.5, 20.0), Vector3(44.0, 5.0, 0.3), wall_mat)
	_add_static_box("WestWall", Vector3(-22.0, 2.5, 0.0), Vector3(0.3, 5.0, 40.0), wall_mat)
	_add_static_box("EastWall", Vector3(22.0, 2.5, 0.0), Vector3(0.3, 5.0, 40.0), wall_mat)


func _build_player() -> void:
	_player_body = CharacterBody3D.new()
	_player_body.name = "DevPalacePlayer"
	_player_body.position = SPAWN_POS
	add_child(_player_body)
	_camera_rig.build(_player_body, _feel, 4.5)


func _build_zone_1_registered_parts() -> void:
	var parts := PartRegistry.get_all_parts()
	_add_zone_label("ZONE 1: ACTIVE REGISTERED PARTS (%d)" % parts.size(), Vector3(0.0, 3.1, -6.5), Color(0.28, 0.72, 1.0), 48)

	var cols := 4
	var spacing := 2.4
	var start_x := -0.5 * float(cols - 1) * spacing
	var start_z := -4.0

	for i in range(parts.size()):
		var part := parts[i]
		var col := i % cols
		var row := int(i / cols)
		var px := start_x + float(col) * spacing
		var pz := start_z - float(row) * 2.8
		var ped_h := 0.75
		_add_pedestal("PartPed_%s" % part.id, Vector3(px, 0.0, pz), Vector3(1.4, ped_h, 1.4))

		var parsed := PartAssetLoader.load_part_visual(part)
		if parsed.root != null:
			add_child(parsed.root)
			_seat_on_pedestal(parsed.root, Vector3(px, ped_h, pz), 1.1)

		var tag_str := "[GLB]" if parsed.used_glb else "[GREYBOX]"
		var caption := "%s\n%s %s" % [part.display_name, part.id, tag_str]
		_add_caption(caption, Vector3(px, ped_h + 0.12, pz + 0.74), 20)


func _build_zone_2_lab_props() -> void:
	var files := _list_glb_files(LAB_PROPS_DIR)
	_add_zone_label("ZONE 2: LAB ENVIRONMENT PROPS (%d)" % files.size(), Vector3(-11.5, 3.1, -2.0), Color(0.32, 0.85, 0.55), 44)

	var cols := 4
	var spacing := 2.6
	var start_x := -15.5
	var start_z := 1.0

	for i in range(files.size()):
		var fname := files[i]
		var col := i % cols
		var row := int(i / cols)
		var px := start_x + float(col) * spacing
		var pz := start_z - float(row) * 3.0
		var ped_h := 0.30
		_add_pedestal("PropPed_%d" % i, Vector3(px, 0.0, pz), Vector3(1.8, ped_h, 1.8))

		var spawned := LabPropDresser.spawn_prop(self, fname, "ShowcaseProp_%d" % i, Vector3(px, ped_h, pz), Vector3.ZERO, false)
		if spawned != null:
			_seat_on_pedestal(spawned, Vector3(px, ped_h, pz), 1.4)

		_add_caption(fname.trim_suffix(".glb"), Vector3(px, ped_h + 0.10, pz + 0.94), 18)


func _build_zone_3_glb_library() -> void:
	var entries: Array[String] = []
	for dir_path in MODELS_DIRS:
		for fname in _list_glb_files(dir_path):
			entries.append(dir_path.path_join(fname))
	entries.sort()

	_add_zone_label("ZONE 3: TRACKED .GLB LIBRARY (%d)" % entries.size(), Vector3(11.5, 3.1, -4.0), Color(0.95, 0.72, 0.25), 44)

	var cols := 5
	var spacing := 2.1
	var start_x := 7.0
	var start_z := 2.5

	for i in range(entries.size()):
		var full_path := entries[i]
		var col := i % cols
		var row := int(i / cols)
		var px := start_x + float(col) * spacing
		var pz := start_z - float(row) * 2.4
		var ped_h := 0.65
		_add_pedestal("GlbPed_%d" % i, Vector3(px, 0.0, pz), Vector3(1.4, ped_h, 1.4))

		var packed := ResourceLoader.load(full_path) as PackedScene
		if packed != null:
			var inst := packed.instantiate()
			if inst is Node3D:
				var root := inst as Node3D
				PartImportPostProcessor.process_scene(root)
				var col_group := root.get_node_or_null(PartImportPostProcessor.COLLIDER_GROUP_NAME)
				if col_group != null:
					col_group.get_parent().remove_child(col_group)
					col_group.queue_free()
				add_child(root)
				_seat_on_pedestal(root, Vector3(px, ped_h, pz), 1.1)
			elif inst != null:
				inst.queue_free()

		var label_text := full_path.get_file().trim_suffix(".glb")
		_add_caption(label_text, Vector3(px, ped_h + 0.10, pz + 0.74), 16)


func _list_glb_files(dir_path: String) -> Array[String]:
	var result: Array[String] = []
	var listed := ResourceLoader.list_directory(dir_path)
	if not listed.is_empty():
		for entry in listed:
			var clean := entry.trim_suffix(".import")
			if clean.ends_with(".glb") and not result.has(clean):
				result.append(clean)
		result.sort()
		return result

	var dir := DirAccess.open(dir_path)
	if dir == null:
		return result
	dir.list_dir_begin()
	var fname := dir.get_next()
	while fname != "":
		if not dir.current_is_dir() and fname.ends_with(".glb"):
			result.append(fname)
		fname = dir.get_next()
	dir.list_dir_end()
	result.sort()
	return result


func _seat_on_pedestal(root: Node3D, top_center: Vector3, max_extent: float) -> void:
	var bounds := _compute_visual_aabb(root)
	if bounds.size == Vector3.ZERO:
		root.position = top_center + Vector3(0.0, 0.05, 0.0)
		return
	var longest := maxf(bounds.size.x, maxf(bounds.size.y, bounds.size.z))
	var scale_factor := 1.0
	if longest > max_extent and longest > 0.001:
		scale_factor = max_extent / longest
	root.scale = Vector3.ONE * scale_factor
	var center_offset := Vector3(bounds.get_center().x, bounds.position.y, bounds.get_center().z) * scale_factor
	root.position = top_center - center_offset + Vector3(0.0, 0.01, 0.0)


func _compute_visual_aabb(root: Node3D) -> AABB:
	var combined := AABB()
	var has_bounds := false
	var stack: Array[Dictionary] = [{"node": root, "tf": Transform3D.IDENTITY}]
	while not stack.is_empty():
		var item: Dictionary = stack.pop_back()
		var node := item["node"] as Node
		var tf := item["tf"] as Transform3D
		if node is MeshInstance3D:
			var mi := node as MeshInstance3D
			if mi.mesh != null and mi.visible:
				var aabb := tf * mi.mesh.get_aabb()
				if not has_bounds:
					combined = aabb
					has_bounds = true
				else:
					combined = combined.merge(aabb)
		for child in node.get_children():
			if child is Node3D:
				stack.append({"node": child, "tf": tf * (child as Node3D).transform})
	return combined


func _add_pedestal(node_name: String, base_pos: Vector3, size: Vector3) -> void:
	_add_static_box(node_name, base_pos + Vector3(0.0, size.y * 0.5, 0.0), size, _pedestal_mat)
	_add_static_box(node_name + "_Trim", base_pos + Vector3(0.0, size.y - 0.015, 0.0), Vector3(size.x + 0.02, 0.03, size.z + 0.02), _accent_mat, false)


func _add_static_box(node_name: String, center_pos: Vector3, size: Vector3, mat: Material, with_collision: bool = true) -> void:
	var sb := StaticBody3D.new()
	sb.name = node_name
	sb.position = center_pos
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	sb.add_child(mi)
	if with_collision:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		cs.shape = bs
		sb.add_child(cs)
	add_child(sb)


func _add_zone_label(text: String, pos: Vector3, color: Color, font_size: int = 44) -> void:
	var lbl := Label3D.new()
	lbl.text = text
	lbl.position = pos
	lbl.font_size = font_size
	lbl.modulate = color
	lbl.outline_size = 6
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(lbl)


func _add_caption(text: String, pos: Vector3, font_size: int = 18) -> void:
	var lbl := Label3D.new()
	lbl.text = text
	lbl.position = pos
	lbl.font_size = font_size
	lbl.modulate = Color(0.88, 0.92, 0.98)
	lbl.outline_size = 4
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(lbl)


func _build_dev_banner() -> void:
	var layer := CanvasLayer.new()
	layer.name = "DevBanner"
	add_child(layer)

	var panel := PanelContainer.new()
	panel.position = Vector2(14, 14)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.08, 0.12, 0.82)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", style)
	layer.add_child(panel)

	var lbl := Label.new()
	lbl.text = "DEV PALACE — ACTIVE ASSET SHOWCASE\nWASD Move · Shift Sprint · Esc Cursor · F1 Reset · F9 Vertical Slice · F10 Cable Lab"
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", Color(0.86, 0.92, 1.0))
	panel.add_child(lbl)
