class_name HardwareMeshFactory
extends RefCounted

static func build_mesh(part_id: String) -> Node3D:
	var spec: Dictionary = PartCatalog.get_part(part_id)
	var glb_path: String = str(spec.get("mesh_glb_path", ""))
	if glb_path != "" and ResourceLoader.exists(glb_path):
		var scene := ResourceLoader.load(glb_path) as PackedScene
		if scene != null:
			var inst := scene.instantiate()
			if inst is Node3D:
				_tag_glb_nodes(inst)
				return inst as Node3D

	var slot_type: int = int(spec.get("slot_type", PartCatalog.SlotType.UPGRADE))
	var base_color: Color = spec.get("color", Color(0.25, 0.27, 0.30))
	var accent_color: Color = spec.get("accent_color", Color(0.25, 0.75, 1.0))
	var tier: int = int(spec.get("tier", 1))

	match slot_type:
		PartCatalog.SlotType.CASE:
			return _build_case(base_color, accent_color)
		PartCatalog.SlotType.MOTHERBOARD:
			return _build_motherboard(base_color, accent_color)
		PartCatalog.SlotType.CPU:
			return _build_cpu(base_color, accent_color)
		PartCatalog.SlotType.CPU_COOLER:
			return _build_cpu_cooler(base_color, accent_color, tier)
		PartCatalog.SlotType.RAM:
			return _build_ram(base_color, accent_color)
		PartCatalog.SlotType.STORAGE:
			return _build_storage(base_color, accent_color)
		PartCatalog.SlotType.GPU:
			return _build_gpu(base_color, accent_color, tier)
		PartCatalog.SlotType.PSU:
			return _build_psu(base_color, accent_color)
		PartCatalog.SlotType.CASE_FAN:
			return _build_case_fan(base_color, accent_color)
		PartCatalog.SlotType.CABLE:
			return _build_cable(base_color, accent_color)
		PartCatalog.SlotType.COOLING_PROP:
			return _build_box_fan(base_color, accent_color)
		PartCatalog.SlotType.INFRA_PROP:
			return _build_infra_prop(str(spec.get("prop_kind", "power_strip")), base_color, accent_color)
		_:
			var root := Node3D.new()
			root.add_child(_box(Vector3(0.16, 0.16, 0.16), Vector3.ZERO, _mat(base_color, 0.2, 0.5)))
			return root

static func build_delivery_box(part_name: String) -> Node3D:
	var root := Node3D.new()
	root.name = "DeliveryBoxVisual"
	var cardboard := _mat(Color(0.62, 0.45, 0.26), 0.0, 0.88)
	var tape := _mat(Color(0.82, 0.72, 0.46), 0.05, 0.45)
	var label_mat := _mat(Color(0.92, 0.92, 0.90), 0.0, 0.7)

	root.add_child(_box(Vector3(0.28, 0.22, 0.28), Vector3.ZERO, cardboard))
	root.add_child(_box(Vector3(0.284, 0.012, 0.06), Vector3(0.0, 0.11, 0.0), tape))
	root.add_child(_box(Vector3(0.06, 0.05, 0.004), Vector3(0.05, 0.03, 0.141), label_mat))

	var label := Label3D.new()
	label.text = part_name
	label.font_size = 24
	label.pixel_size = 0.0018
	label.position = Vector3(0.0, 0.118, 0.0)
	label.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	label.modulate = Color(0.15, 0.12, 0.10)
	root.add_child(label)

	return root

static func _build_case(base_color: Color, accent_color: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "CaseVisual"
	var chassis := _mat(base_color, 0.45, 0.55)
	var dark_metal := _mat(base_color.darkened(0.35), 0.5, 0.6)
	var mesh_front := _mat(Color(0.10, 0.11, 0.13), 0.2, 0.8)
	var accent := _mat(accent_color, 0.2, 0.35, true, 0.6)

	# Feet
	for fx in [-0.09, 0.09]:
		for fz in [-0.18, 0.18]:
			root.add_child(_box(Vector3(0.03, 0.02, 0.04), Vector3(fx, 0.01, fz), dark_metal))

	# Bottom & Top panels (bottom at y = 0.02, top at y = 0.47)
	root.add_child(_box(Vector3(0.24, 0.02, 0.46), Vector3(0.0, 0.03, 0.0), chassis))
	root.add_child(_box(Vector3(0.24, 0.02, 0.46), Vector3(0.0, 0.47, 0.0), chassis))

	# Right panel (motherboard tray side, +X) & Back panel (-Z)
	root.add_child(_box(Vector3(0.02, 0.42, 0.46), Vector3(0.11, 0.25, 0.0), chassis))
	root.add_child(_box(Vector3(0.24, 0.42, 0.02), Vector3(0.0, 0.25, -0.22), dark_metal))

	# Front bezel (+Z) with accent strip
	root.add_child(_box(Vector3(0.24, 0.46, 0.025), Vector3(0.0, 0.25, 0.225), mesh_front))
	root.add_child(_box(Vector3(0.015, 0.38, 0.01), Vector3(-0.10, 0.25, 0.238), accent))

	# Open-left frame pillars
	root.add_child(_box(Vector3(0.018, 0.42, 0.025), Vector3(-0.11, 0.25, 0.205), dark_metal))
	root.add_child(_box(Vector3(0.018, 0.42, 0.025), Vector3(-0.11, 0.25, -0.205), dark_metal))

	# Removable Side Panel (-X)
	var glass_mat := StandardMaterial3D.new()
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.albedo_color = Color(0.14, 0.18, 0.24, 0.42)
	glass_mat.metallic = 0.25
	glass_mat.roughness = 0.15
	var side_panel := _box(Vector3(0.012, 0.42, 0.42), Vector3(-0.118, 0.25, 0.0), glass_mat)
	side_panel.name = "SidePanel"
	root.add_child(side_panel)

	# Power button & PowerLED on top-front
	root.add_child(_box(Vector3(0.03, 0.012, 0.03), Vector3(-0.06, 0.482, 0.18), dark_metal))
	var led_mat := _mat(Color(0.2, 0.2, 0.2), 0.1, 0.3, false, 0.0)
	var led := _box(Vector3(0.016, 0.008, 0.016), Vector3(-0.06, 0.488, 0.18), led_mat)
	led.name = "PowerLED"
	root.add_child(led)

	return root

static func _build_motherboard(base_color: Color, accent_color: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "MotherboardVisual"
	var pcb := _mat(base_color, 0.15, 0.65)
	var slot_mat := _mat(Color(0.08, 0.08, 0.10), 0.2, 0.5)
	var heatsink := _mat(accent_color.darkened(0.25), 0.75, 0.35)
	var gold := _mat(Color(0.85, 0.72, 0.25), 0.85, 0.25)

	# PCB slab (vertical in YZ plane, mounts on +X tray)
	root.add_child(_box(Vector3(0.014, 0.28, 0.24), Vector3.ZERO, pcb))

	# CPU socket
	root.add_child(_box(Vector3(0.008, 0.065, 0.065), Vector3(-0.01, 0.04, -0.01), gold))

	# VRM heatsinks (top & rear)
	root.add_child(_box(Vector3(0.024, 0.028, 0.11), Vector3(-0.016, 0.11, -0.01), heatsink))
	root.add_child(_box(Vector3(0.024, 0.09, 0.028), Vector3(-0.016, 0.04, -0.09), heatsink))

	# 2 RAM slot rails
	root.add_child(_box(Vector3(0.01, 0.11, 0.008), Vector3(-0.01, 0.04, 0.055), slot_mat))
	root.add_child(_box(Vector3(0.01, 0.11, 0.008), Vector3(-0.01, 0.04, 0.075), slot_mat))

	# 2 PCIe slot rails
	root.add_child(_box(Vector3(0.012, 0.01, 0.12), Vector3(-0.011, -0.045, -0.03), slot_mat))
	root.add_child(_box(Vector3(0.012, 0.01, 0.12), Vector3(-0.011, -0.095, -0.03), slot_mat))

	return root

static func _build_cpu(base_color: Color, accent_color: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "CPUVisual"
	var substrate := _mat(Color(0.10, 0.35, 0.22), 0.15, 0.5)
	var ihs := _mat(Color(0.75, 0.77, 0.80), 0.85, 0.25)
	var fin_mat := _mat(base_color, 0.7, 0.35)
	var fan_mat := _mat(accent_color, 0.3, 0.4)

	# Substrate + IHS + finned cooler block
	root.add_child(_box(Vector3(0.055, 0.006, 0.055), Vector3(0.0, -0.025, 0.0), substrate))
	root.add_child(_box(Vector3(0.044, 0.008, 0.044), Vector3(0.0, -0.018, 0.0), ihs))
	root.add_child(_box(Vector3(0.075, 0.034, 0.075), Vector3(0.0, 0.004, 0.0), fin_mat))

	# Top fan hub
	var fan := _build_rotor(0.032, fan_mat)
	fan.position = Vector3(0.0, 0.026, 0.0)
	root.add_child(fan)

	return root

static func _build_cpu_cooler(base_color: Color, accent_color: Color, tier: int = 1) -> Node3D:
	var root := Node3D.new()
	root.name = "CPUCoolerVisual"
	var fin_mat := _mat(base_color, 0.72, 0.32)
	var copper_mat := _mat(Color(0.82, 0.45, 0.24), 0.85, 0.25)
	var fan_mat := _mat(accent_color, 0.30, 0.38, tier >= 2, 0.45)
	var shroud_mat := _mat(Color(0.14, 0.16, 0.20), 0.35, 0.45)

	if tier >= 2:
		# Dual-Tower Copper Cooler
		root.add_child(_box(Vector3(0.044, 0.008, 0.044), Vector3(0.0, -0.022, 0.0), copper_mat))
		for hx in [-0.014, 0.014]:
			for hz in [-0.012, 0.012]:
				root.add_child(_box(Vector3(0.005, 0.088, 0.005), Vector3(hx, 0.024, hz), copper_mat))
		# Twin fin towers
		root.add_child(_box(Vector3(0.030, 0.068, 0.084), Vector3(0.0, 0.032, -0.024), fin_mat))
		root.add_child(_box(Vector3(0.030, 0.068, 0.084), Vector3(0.0, 0.032, 0.024), fin_mat))
		# Side fan shroud + spinning rotor
		root.add_child(_box(Vector3(0.016, 0.072, 0.072), Vector3(0.0, 0.032, 0.056), shroud_mat))
		var fan_mount := Node3D.new()
		fan_mount.position = Vector3(0.0, 0.032, 0.064)
		fan_mount.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		fan_mount.add_child(_build_rotor(0.032, fan_mat))
		root.add_child(fan_mount)
	else:
		# Stock Radial Cooler
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.040
		cyl.bottom_radius = 0.042
		cyl.height = 0.030
		var fins := MeshInstance3D.new()
		fins.mesh = cyl
		fins.material_override = fin_mat
		fins.position = Vector3(0.0, 0.0, 0.0)
		root.add_child(fins)

		root.add_child(_box(Vector3(0.044, 0.006, 0.044), Vector3(0.0, -0.017, 0.0), copper_mat))
		var fan := _build_rotor(0.034, fan_mat)
		fan.position = Vector3(0.0, 0.020, 0.0)
		root.add_child(fan)

	return root

static func _build_ram(base_color: Color, accent_color: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "RAMVisual"
	var body := _mat(base_color, 0.4, 0.45)
	var strip := _mat(accent_color, 0.25, 0.3, true, 0.45)
	var gold := _mat(Color(0.88, 0.72, 0.22), 0.9, 0.2)

	root.add_child(_box(Vector3(0.010, 0.038, 0.12), Vector3.ZERO, body))
	root.add_child(_box(Vector3(0.011, 0.008, 0.12), Vector3(0.0, 0.018, 0.0), strip))
	root.add_child(_box(Vector3(0.006, 0.006, 0.11), Vector3(0.0, -0.021, 0.0), gold))

	return root

static func _build_storage(base_color: Color, accent_color: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "StorageVisual"
	var body := _mat(base_color, 0.35, 0.5)
	var label := _mat(accent_color, 0.2, 0.35, true, 0.25)

	root.add_child(_box(Vector3(0.07, 0.012, 0.10), Vector3.ZERO, body))
	root.add_child(_box(Vector3(0.055, 0.003, 0.07), Vector3(0.0, 0.007, 0.0), label))

	return root

static func _build_gpu(base_color: Color, accent_color: Color, tier: int) -> Node3D:
	var root := Node3D.new()
	root.name = "GPUVisual"
	var fan_count: int = clampi(tier, 1, 3)
	var length_z: float = 0.15 + float(fan_count - 1) * 0.055

	var shroud := _mat(base_color, 0.45, 0.45)
	var backplate := _mat(base_color.darkened(0.25), 0.75, 0.3)
	var accent := _mat(accent_color, 0.2, 0.3, true, 1.1)
	var fan_mat := _mat(Color(0.12, 0.13, 0.16), 0.3, 0.45)
	var gold := _mat(Color(0.88, 0.72, 0.22), 0.9, 0.2)

	# Shroud + backplate + PCIe edge
	root.add_child(_box(Vector3(0.105, 0.036, length_z), Vector3.ZERO, shroud))
	root.add_child(_box(Vector3(0.106, 0.005, length_z), Vector3(0.0, 0.020, 0.0), backplate))
	root.add_child(_box(Vector3(0.006, 0.010, 0.08), Vector3(0.055, 0.0, -0.02), gold))

	# Glowing accent strip facing -X (visible through open case side)
	root.add_child(_box(Vector3(0.006, 0.010, length_z * 0.82), Vector3(-0.054, 0.006, 0.0), accent))

	# 1, 2, or 3 fan hubs on underside (-Y)
	for i in range(fan_count):
		var z_off: float = 0.0
		if fan_count > 1:
			z_off = lerpf(-length_z * 0.30, length_z * 0.30, float(i) / float(fan_count - 1))
		var fan := _build_rotor(0.032, fan_mat)
		fan.position = Vector3(0.0, -0.020, z_off)
		root.add_child(fan)

	return root

static func _build_psu(base_color: Color, accent_color: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "PSUVisual"
	var body := _mat(base_color, 0.5, 0.55)
	var label := _mat(accent_color, 0.15, 0.4)
	var grill := _mat(Color(0.08, 0.08, 0.10), 0.3, 0.7)

	root.add_child(_box(Vector3(0.15, 0.086, 0.14), Vector3.ZERO, body))
	root.add_child(_box(Vector3(0.004, 0.055, 0.10), Vector3(-0.076, 0.0, 0.0), label))
	root.add_child(_box(Vector3(0.10, 0.005, 0.10), Vector3(0.0, 0.044, 0.0), grill))
	# Rear AC socket nub (-Z)
	root.add_child(_box(Vector3(0.036, 0.026, 0.014), Vector3(0.03, -0.01, -0.075), grill))

	return root

static func _build_case_fan(base_color: Color, accent_color: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "CaseFanVisual"
	var frame := _mat(base_color, 0.35, 0.55)
	var rotor_mat := _mat(accent_color, 0.25, 0.35, true, 0.35)

	# Outer square frame bars (in XZ plane)
	root.add_child(_box(Vector3(0.12, 0.024, 0.014), Vector3(0.0, 0.0, 0.053), frame))
	root.add_child(_box(Vector3(0.12, 0.024, 0.014), Vector3(0.0, 0.0, -0.053), frame))
	root.add_child(_box(Vector3(0.014, 0.024, 0.092), Vector3(0.053, 0.0, 0.0), frame))
	root.add_child(_box(Vector3(0.014, 0.024, 0.092), Vector3(-0.053, 0.0, 0.0), frame))

	var rotor := _build_rotor(0.044, rotor_mat)
	root.add_child(rotor)

	return root

static func _build_cable(base_color: Color, accent_color: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "CableVisual"
	var cord := _mat(base_color, 0.1, 0.85)
	var plug := _mat(accent_color, 0.4, 0.4)

	# Coiled cord ring
	for i in range(8):
		var angle := float(i) * TAU / 8.0
		var seg := _box(Vector3(0.022, 0.022, 0.065), Vector3(cos(angle) * 0.07, 0.0, sin(angle) * 0.07), cord)
		seg.rotation.y = -angle
		root.add_child(seg)

	# Two plug ends
	root.add_child(_box(Vector3(0.036, 0.028, 0.05), Vector3(-0.07, 0.02, 0.07), plug))
	root.add_child(_box(Vector3(0.036, 0.028, 0.05), Vector3(0.07, 0.02, -0.07), plug))

	return root

static func _build_box_fan(base_color: Color, accent_color: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "BoxFanVisual"
	var frame := _mat(base_color, 0.15, 0.55)
	var grill := _mat(Color(0.20, 0.22, 0.25), 0.3, 0.65)
	var blade := _mat(accent_color, 0.2, 0.4)

	# Base feet (bottom at y = 0)
	root.add_child(_box(Vector3(0.46, 0.03, 0.18), Vector3(0.0, 0.015, 0.0), frame))
	# Outer frame
	root.add_child(_box(Vector3(0.46, 0.035, 0.15), Vector3(0.0, 0.462, 0.0), frame))
	root.add_child(_box(Vector3(0.035, 0.42, 0.15), Vector3(-0.212, 0.245, 0.0), frame))
	root.add_child(_box(Vector3(0.035, 0.42, 0.15), Vector3(0.212, 0.245, 0.0), frame))

	# Protective grill bars (front & back)
	for i in range(-3, 4):
		var y_pos: float = 0.245 + float(i) * 0.05
		root.add_child(_box(Vector3(0.39, 0.008, 0.008), Vector3(0.0, y_pos, 0.072), grill))
		root.add_child(_box(Vector3(0.39, 0.008, 0.008), Vector3(0.0, y_pos, -0.072), grill))

	# 4-blade rotor oriented so local Y is along Z airflow axis
	var rotor_mount := Node3D.new()
	rotor_mount.position = Vector3(0.0, 0.245, 0.0)
	rotor_mount.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	var rotor := _build_rotor(0.175, blade)
	rotor_mount.add_child(rotor)
	root.add_child(rotor_mount)

	return root

static func _build_rotor(radius: float, mat: StandardMaterial3D) -> Node3D:
	var rotor := Node3D.new()
	rotor.name = "FanRotor"
	rotor.set_meta("spin_fan", true)

	var hub_mesh := CylinderMesh.new()
	hub_mesh.top_radius = radius * 0.26
	hub_mesh.bottom_radius = radius * 0.26
	hub_mesh.height = 0.014
	var hub := MeshInstance3D.new()
	hub.mesh = hub_mesh
	hub.material_override = mat
	rotor.add_child(hub)

	for i in range(4):
		var blade := _box(Vector3(radius * 0.72, 0.006, radius * 0.26), Vector3.ZERO, mat)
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

static func _mat(
	color: Color,
	metallic: float = 0.2,
	roughness: float = 0.6,
	emissive: bool = false,
	emission_energy: float = 0.5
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

static func _build_infra_prop(prop_kind: String, base_color: Color, accent_color: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "InfraPropVisual"
	if prop_kind == "power_strip":
		var body := _mat(base_color, 0.1, 0.5)
		var outlet := _mat(Color(0.15, 0.15, 0.18), 0.2, 0.6)
		var led := _mat(accent_color, 0.1, 0.3, true, 1.2)
		root.add_child(_box(Vector3(0.44, 0.042, 0.11), Vector3(0.0, 0.021, 0.0), body))
		root.add_child(_box(Vector3(0.025, 0.01, 0.02), Vector3(-0.17, 0.045, 0.0), led))
		for i in range(4):
			root.add_child(_box(Vector3(0.045, 0.01, 0.045), Vector3(-0.09 + float(i) * 0.085, 0.044, 0.0), outlet))
	else:
		var body := _mat(base_color, 0.45, 0.42)
		var accent := _mat(accent_color, 0.2, 0.3, true, 1.2)
		root.add_child(_box(Vector3(0.34, 0.048, 0.14), Vector3(0.0, 0.024, 0.0), body))
		root.add_child(_box(Vector3(0.28, 0.01, 0.008), Vector3(0.0, 0.03, 0.072), accent))
	return root

static func apply_ghost_material(root: Node, color: Color) -> void:
	var ghost_mat := StandardMaterial3D.new()
	ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ghost_mat.albedo_color = Color(color.r, color.g, color.b, 0.42)
	ghost_mat.emission_enabled = true
	ghost_mat.emission = Color(color.r, color.g, color.b)
	ghost_mat.emission_energy_multiplier = 0.85
	ghost_mat.roughness = 0.35
	_apply_mat_recursive(root, ghost_mat)

static func _tag_glb_nodes(node: Node) -> void:
	if node.name.begins_with("FanRotor"):
		node.set_meta("spin_fan", true)
	for child in node.get_children():
		_tag_glb_nodes(child)

static func _apply_mat_recursive(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_override = mat
	for child in node.get_children():
		_apply_mat_recursive(child, mat)
