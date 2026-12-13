class_name VSGreyboxMesh
extends RefCounted


static func build_part_visual(part_data: PartData) -> Node3D:
	if part_data == null:
		var empty_root := Node3D.new()
		empty_root.add_child(_box(Vector3(0.2, 0.1, 0.2), Vector3(0.0, 0.05, 0.0), make_standard_mat(Color(0.5, 0.5, 0.5))))
		return empty_root

	match part_data.category:
		PartData.Category.RACK:
			return _build_rack_greybox(part_data)
		PartData.Category.CHASSIS:
			return _build_chassis_greybox(part_data)
		PartData.Category.GPU:
			return _build_gpu_greybox(part_data)
		PartData.Category.CABLE:
			return _build_cable_greybox(part_data)
		_:
			var root := Node3D.new()
			root.name = "PartGreybox"
			var sz := part_data.bounds_size
			root.add_child(_box(sz, part_data.bounds_offset, make_standard_mat(part_data.base_color)))
			return root


static func _build_rack_greybox(pd: PartData) -> Node3D:
	var root := Node3D.new()
	root.name = "RackGreybox"
	var frame_mat := make_standard_mat(pd.base_color, 0.45, 0.50)
	var rail_mat := make_standard_mat(Color(0.26, 0.29, 0.34), 0.65, 0.40)
	var tick_mat := make_standard_mat(pd.accent_color, 0.2, 0.4, true, 0.35)
	var pdu_mat := make_standard_mat(Color(0.09, 0.10, 0.12), 0.3, 0.55)

	var w := 0.64
	var h := 1.98
	var d := 0.90
	var post_w := 0.045

	# Bottom & top frames
	root.add_child(_box(Vector3(w, 0.04, d), Vector3(0.0, 0.02, 0.0), frame_mat))
	root.add_child(_box(Vector3(w, 0.04, d), Vector3(0.0, h - 0.02, 0.0), frame_mat))

	# 4 corner posts
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var px: float = float(sx) * (w * 0.5 - post_w * 0.5)
			var pz: float = float(sz) * (d * 0.5 - post_w * 0.5)
			root.add_child(_box(Vector3(post_w, h - 0.08, post_w), Vector3(px, h * 0.5, pz), frame_mat))

	# Left & right mounting rails + U-tick marks every 4U
	for sx in [-1.0, 1.0]:
		root.add_child(_box(Vector3(0.02, h - 0.12, 0.04), Vector3(sx * 0.235, h * 0.5, 0.39), rail_mat))
		for u in range(1, pd.rack_unit_capacity + 1, 4):
			var uy := pd.rack_u1_offset.y + float(u - 1) * pd.rack_u_height_m
			root.add_child(_box(Vector3(0.024, 0.006, 0.012), Vector3(sx * 0.235, uy, 0.412), tick_mat))

	# Rear vertical PDU strip
	root.add_child(_box(Vector3(0.06, h - 0.24, 0.06), Vector3(0.25, h * 0.5, -0.38), pdu_mat))

	# Top status LED
	var led_mat := make_standard_mat(Color(0.18, 0.20, 0.22), 0.1, 0.3, false, 0.0)
	var led := _box(Vector3(0.08, 0.014, 0.014), Vector3(0.0, h - 0.02, d * 0.5 + 0.002), led_mat)
	led.name = "PowerLED"
	root.add_child(led)

	return root


static func _build_chassis_greybox(pd: PartData) -> Node3D:
	var root := Node3D.new()
	root.name = "Chassis4UGreybox"
	var body_mat := make_standard_mat(pd.base_color, 0.45, 0.48)
	var dark_mat := make_standard_mat(pd.base_color.darkened(0.35), 0.55, 0.55)
	var rail_mat := make_standard_mat(Color(0.30, 0.34, 0.40), 0.70, 0.35)
	var accent_mat := make_standard_mat(pd.accent_color, 0.2, 0.35, true, 0.65)
	var fan_mat := make_standard_mat(pd.accent_color, 0.3, 0.4)

	var w := 0.44
	var h := 0.176
	var d := 0.70

	# Bottom plate, side walls, rear wall, front bezel
	root.add_child(_box(Vector3(w, 0.014, d), Vector3(0.0, 0.007, 0.0), dark_mat))
	root.add_child(_box(Vector3(0.014, h - 0.014, d), Vector3(-w * 0.5 + 0.007, h * 0.5, 0.0), body_mat))
	root.add_child(_box(Vector3(0.014, h - 0.014, d), Vector3(w * 0.5 - 0.007, h * 0.5, 0.0), body_mat))
	root.add_child(_box(Vector3(w, h - 0.014, 0.016), Vector3(0.0, h * 0.5, -d * 0.5 + 0.008), dark_mat))
	root.add_child(_box(Vector3(w, h - 0.014, 0.024), Vector3(0.0, h * 0.5, d * 0.5 - 0.012), body_mat))

	# Front rack ears
	for sx in [-1.0, 1.0]:
		root.add_child(_box(Vector3(0.024, h - 0.01, 0.016), Vector3(sx * (w * 0.5 + 0.012), h * 0.5, d * 0.5 - 0.008), rail_mat))

	# Interior PCIe guide rails for GPU bays
	root.add_child(_box(Vector3(0.012, 0.018, 0.34), Vector3(-0.08, 0.024, 0.02), rail_mat))
	root.add_child(_box(Vector3(0.012, 0.018, 0.34), Vector3(0.08, 0.024, 0.02), rail_mat))

	# Internal PSU block (rear right)
	root.add_child(_box(Vector3(0.11, 0.086, 0.16), Vector3(0.14, 0.058, -0.25), dark_mat))

	# Front fans
	for fx in [-0.11, 0.11]:
		var fan_mount := Node3D.new()
		fan_mount.position = Vector3(fx, h * 0.5, d * 0.5 + 0.004)
		fan_mount.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		fan_mount.add_child(_build_rotor(0.052, fan_mat))
		root.add_child(fan_mount)

	# Front power button + LED
	var pwr_btn := _box(Vector3(0.028, 0.028, 0.014), Vector3(-0.18, h * 0.5 + 0.03, d * 0.5 + 0.005), accent_mat)
	pwr_btn.name = "PowerButtonMesh"
	root.add_child(pwr_btn)

	var led_mat := make_standard_mat(Color(0.18, 0.18, 0.22), 0.1, 0.3, false, 0.0)
	var led := _box(Vector3(0.018, 0.010, 0.012), Vector3(-0.18, h * 0.5 - 0.01, d * 0.5 + 0.006), led_mat)
	led.name = "PowerLED"
	root.add_child(led)

	# Removable AccessPanel (top lid)
	var panel_mat := StandardMaterial3D.new()
	panel_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	panel_mat.albedo_color = Color(0.24, 0.30, 0.38, 0.55)
	panel_mat.metallic = 0.35
	panel_mat.roughness = 0.20
	var panel := _box(Vector3(w - 0.02, 0.012, d - 0.04), Vector3(0.0, h - 0.006, 0.0), panel_mat)
	panel.name = "AccessPanel"
	root.add_child(panel)

	return root


static func _build_gpu_greybox(pd: PartData) -> Node3D:
	var root := Node3D.new()
	root.name = "GPUGreybox"
	var shroud := make_standard_mat(pd.base_color, 0.45, 0.42)
	var backplate := make_standard_mat(pd.base_color.darkened(0.25), 0.75, 0.30)
	var accent := make_standard_mat(pd.accent_color, 0.2, 0.3, true, 1.1)
	var gold := make_standard_mat(Color(0.88, 0.72, 0.22), 0.9, 0.2)
	var fan_mat := make_standard_mat(Color(0.14, 0.15, 0.18), 0.3, 0.45)

	root.add_child(_box(Vector3(0.11, 0.042, 0.28), Vector3.ZERO, shroud))
	root.add_child(_box(Vector3(0.112, 0.006, 0.28), Vector3(0.0, 0.023, 0.0), backplate))
	root.add_child(_box(Vector3(0.010, 0.012, 0.10), Vector3(0.0, -0.026, -0.02), gold))
	root.add_child(_box(Vector3(0.114, 0.008, 0.22), Vector3(0.0, 0.012, 0.0), accent))

	for fz in [-0.065, 0.065]:
		var fan := _build_rotor(0.042, fan_mat)
		fan.position = Vector3(0.0, -0.024, fz)
		root.add_child(fan)

	return root


static func _build_cable_greybox(pd: PartData) -> Node3D:
	var root := Node3D.new()
	root.name = "CableGreybox"
	var cord := make_standard_mat(pd.base_color, 0.1, 0.85)
	var plug := make_standard_mat(pd.accent_color, 0.35, 0.40)

	for i in range(8):
		var angle := float(i) * TAU / 8.0
		var seg := _box(Vector3(0.020, 0.020, 0.062), Vector3(cos(angle) * 0.068, 0.014, sin(angle) * 0.068), cord)
		seg.rotation.y = -angle
		root.add_child(seg)

	root.add_child(_box(Vector3(0.032, 0.026, 0.046), Vector3(-0.068, 0.022, 0.068), plug))
	root.add_child(_box(Vector3(0.032, 0.026, 0.046), Vector3(0.068, 0.022, -0.068), plug))
	return root


static func _build_rotor(radius: float, mat: StandardMaterial3D) -> Node3D:
	var rotor := Node3D.new()
	rotor.name = "FanRotor"
	rotor.set_meta("spin_fan", true)

	var hub_mesh := CylinderMesh.new()
	hub_mesh.top_radius = radius * 0.26
	hub_mesh.bottom_radius = radius * 0.26
	hub_mesh.height = 0.012
	var hub := MeshInstance3D.new()
	hub.mesh = hub_mesh
	hub.material_override = mat
	rotor.add_child(hub)

	for i in range(4):
		var blade := _box(Vector3(radius * 0.72, 0.005, radius * 0.26), Vector3.ZERO, mat)
		var angle := float(i) * PI * 0.5
		blade.position = Vector3(cos(angle) * radius * 0.52, 0.0, sin(angle) * radius * 0.52)
		blade.rotation = Vector3(0.25, -angle, 0.0)
		rotor.add_child(blade)
	return rotor


static func _box(size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	return mi


static func make_standard_mat(
	color: Color,
	metallic: float = 0.25,
	roughness: float = 0.55,
	emissive: bool = false,
	emission_energy: float = 1.0
) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	if emissive:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission_energy
	return m


static func apply_ghost_material(root: Node, color: Color, alpha: float = 0.45) -> void:
	var ghost_mat := StandardMaterial3D.new()
	ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ghost_mat.albedo_color = Color(color.r, color.g, color.b, alpha)
	ghost_mat.emission_enabled = true
	ghost_mat.emission = Color(color.r, color.g, color.b)
	ghost_mat.emission_energy_multiplier = 0.90
	ghost_mat.roughness = 0.35
	_apply_override_recursive(root, ghost_mat)


static func apply_hover_overlay(root: Node, enabled: bool, color: Color = Color(0.28, 0.92, 1.0, 0.24)) -> void:
	if root == null:
		return
	var mat: StandardMaterial3D = null
	if enabled:
		mat = StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = color
		mat.emission_enabled = true
		mat.emission = Color(color.r, color.g, color.b)
		mat.emission_energy_multiplier = 1.15
	_apply_overlay_recursive(root, mat)


static func _apply_override_recursive(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_override = mat
	for child in node.get_children():
		_apply_override_recursive(child, mat)


static func _apply_overlay_recursive(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_overlay = mat
	for child in node.get_children():
		_apply_overlay_recursive(child, mat)
