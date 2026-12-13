class_name LabPropDresser
extends RefCounted

const LAB_PROPS_DIR: String = "res://assets/props/lab/"


static func spawn_prop(
	parent: Node3D,
	prop_filename: String,
	node_name: String,
	pos: Vector3,
	rot_deg: Vector3 = Vector3.ZERO,
	add_collider: bool = false,
	prop_scale: Vector3 = Vector3.ONE
) -> Node3D:
	if parent == null:
		return null
	var full_path := LAB_PROPS_DIR + prop_filename
	if not ResourceLoader.exists(full_path):
		return null
	var packed := ResourceLoader.load(full_path) as PackedScene
	if packed == null:
		return null
	var inst := packed.instantiate()
	if not (inst is Node3D):
		if inst != null:
			inst.queue_free()
		return null

	var root := inst as Node3D
	root.name = node_name
	root.position = pos
	root.rotation_degrees = rot_deg
	root.scale = prop_scale

	PartImportPostProcessor.process_scene(root)
	var col_group := root.get_node_or_null(PartImportPostProcessor.COLLIDER_GROUP_NAME)
	if col_group != null:
		if add_collider:
			var sb := StaticBody3D.new()
			sb.name = node_name + "_Collider"
			sb.collision_layer = 1
			sb.collision_mask = 0
			for child in col_group.get_children().duplicate():
				col_group.remove_child(child)
				sb.add_child(child)
			root.add_child(sb)
		col_group.get_parent().remove_child(col_group)
		col_group.queue_free()

	parent.add_child(root)
	return root


static func dress_shared_lab_environment(parent: Node3D) -> void:
	if parent == null:
		return

	var env_group := parent.get_node_or_null("LabEnvironmentProps") as Node3D
	if env_group != null:
		env_group.queue_free()
	env_group = Node3D.new()
	env_group.name = "LabEnvironmentProps"
	parent.add_child(env_group)

	# Back wall (z ~ -3.35) — completely clear of main play corridor
	spawn_prop(env_group, "prop_lab_whiteboard.glb", "LabWhiteboard", Vector3(1.25, 1.15, -3.36), Vector3.ZERO, false)
	spawn_prop(env_group, "prop_lab_hvac_ac.glb", "LabWallAC", Vector3(-2.60, 2.65, -3.28), Vector3.ZERO, false)
	for i in range(3):
		spawn_prop(env_group, "prop_lab_hvac_duct.glb", "LabHVACDuct_%d" % i, Vector3(-2.0 + float(i) * 2.0, 3.25, -3.10), Vector3.ZERO, false)

	# Storage shelf & delivery boxes on right side of lab
	spawn_prop(env_group, "prop_lab_parts_shelf.glb", "LabPartsShelf", Vector3(3.65, 0.0, -2.95), Vector3.ZERO, true)
	spawn_prop(env_group, "prop_lab_delivery_box.glb", "LabDeliveryBox_1", Vector3(4.65, 0.0, -2.85), Vector3(0.0, 12.0, 0.0), true)
	spawn_prop(env_group, "prop_lab_delivery_box.glb", "LabDeliveryBox_2", Vector3(4.65, 0.32, -2.85), Vector3(0.0, -18.0, 0.0), false)

	# Overhead cable trays bridging power panel (-1.85) -> 42U rack (-0.85)
	spawn_prop(env_group, "prop_lab_cable_tray_straight.glb", "LabCableTray_0", Vector3(-1.35, 2.38, -1.50), Vector3.ZERO, false)
	spawn_prop(env_group, "prop_lab_cable_tray_corner.glb", "LabCableTray_Corner", Vector3(-0.45, 2.38, -1.65), Vector3(0.0, 90.0, 0.0), false)

	# Ceiling fluorescent fixtures (emissive only, 0 Light3D nodes)
	spawn_prop(env_group, "prop_lab_ceiling_light.glb", "LabCeilingLight_Left", Vector3(-1.0, 3.65, -1.50), Vector3.ZERO, false)
	spawn_prop(env_group, "prop_lab_ceiling_light.glb", "LabCeilingLight_Right", Vector3(1.4, 3.65, -1.50), Vector3.ZERO, false)

	# Left-side diagnostics desk & rolling parts cart
	spawn_prop(env_group, "prop_lab_workbench.glb", "LabDiagDesk", Vector3(-4.20, 0.0, -2.40), Vector3.ZERO, true, Vector3(0.75, 1.0, 0.85))
	spawn_prop(env_group, "prop_lab_monitor_station.glb", "LabDiagMonitors", Vector3(-4.20, 0.80, -2.45), Vector3.ZERO, false)
	spawn_prop(env_group, "prop_lab_chair.glb", "LabDiagChair", Vector3(-4.20, 0.0, -1.55), Vector3(0.0, 165.0, 0.0), true)
	spawn_prop(env_group, "prop_lab_parts_cart.glb", "LabPartsCart", Vector3(-3.05, 0.0, -1.55), Vector3(0.0, 22.0, 0.0), true)
