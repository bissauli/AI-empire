class_name CLCableActor
extends Node3D

var cable_data: CableData = null
var instance_id: String = ""
var is_loose: bool = true

var visual_root: Node3D = null
var body: StaticBody3D = null
var _body_col: CollisionShape3D = null


func _ready() -> void:
	add_to_group("cl_cable_actors")


func setup(p_cable_data: CableData, p_instance_id: String = "") -> void:
	cable_data = p_cable_data
	instance_id = p_instance_id if not p_instance_id.is_empty() else ("loose_%s_%d" % [p_cable_data.id, Time.get_ticks_usec() % 100000])
	name = "CableActor_" + instance_id
	_build_visual()
	_build_collider()


func _build_visual() -> void:
	visual_root = Node3D.new()
	visual_root.name = "VisualRoot"
	add_child(visual_root)

	if cable_data == null:
		return

	var coil_radius := clampf(0.045 + cable_data.length_m * 0.022, 0.050, 0.115)
	var tube_thick := clampf(cable_data.radius_m * 2.2, 0.008, 0.022)
	var loops := clampi(int(round(cable_data.length_m * 1.4)), 1, 3)

	var cord_mat := CableMaterialCache.get_mat(cable_data.jacket_color, 0.08, 0.80)
	for loop_i in range(loops):
		var y_off := tube_thick * 0.55 + float(loop_i) * (tube_thick * 0.88)
		var r_cur := coil_radius - float(loop_i) * 0.006
		for seg_i in range(8):
			var ang := float(seg_i) * TAU / 8.0
			var seg := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(tube_thick, tube_thick, r_cur * 0.85)
			seg.mesh = bm
			seg.material_override = cord_mat
			seg.position = Vector3(cos(ang) * r_cur, y_off, sin(ang) * r_cur)
			seg.rotation.y = -ang
			visual_root.add_child(seg)

	# Realistic-sized end plugs resting on the coil
	if cable_data.connector_a != null:
		var pa := build_plug_mesh(cable_data.connector_a)
		pa.position = Vector3(-coil_radius, tube_thick + 0.012, coil_radius * 0.55)
		pa.rotation_degrees = Vector3(0.0, 28.0, 0.0)
		visual_root.add_child(pa)
	if cable_data.connector_b != null:
		var pb := build_plug_mesh(cable_data.connector_b)
		pb.position = Vector3(coil_radius, tube_thick + 0.012, -coil_radius * 0.55)
		pb.rotation_degrees = Vector3(0.0, -152.0, 0.0)
		visual_root.add_child(pb)


static func build_plug_mesh(conn: ConnectorData) -> Node3D:
	var root := Node3D.new()
	if conn == null:
		return root
	var sz := conn.plug_size_m
	var body_mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	body_mi.mesh = bm
	body_mi.material_override = CableMaterialCache.get_mat(conn.plug_color, 0.20, 0.50)
	root.add_child(body_mi)

	var stripe := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(sz.x * 1.03, sz.y * 0.35, sz.z * 0.25)
	stripe.mesh = sm
	stripe.material_override = CableMaterialCache.get_mat(conn.accent_color, 0.15, 0.35, true, 0.55)
	stripe.position = Vector3(0.0, sz.y * 0.25, -sz.z * 0.15)
	root.add_child(stripe)

	if conn.has_latch_clip:
		var clip := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(sz.x * 0.42, 0.003, sz.z * 0.45)
		clip.mesh = cm
		clip.material_override = CableMaterialCache.get_mat(Color(0.75, 0.78, 0.84), 0.1, 0.4)
		clip.position = Vector3(0.0, sz.y * 0.5 + 0.0015, 0.0)
		root.add_child(clip)
	return root


func _build_collider() -> void:
	body = StaticBody3D.new()
	body.name = "BodyCollider"
	body.collision_layer = 2
	body.collision_mask = 0
	body.set_meta("cl_cable_actor", self)
	add_child(body)

	_body_col = CollisionShape3D.new()
	var box := BoxShape3D.new()
	var span := clampf(0.14 + (cable_data.length_m * 0.04 if cable_data != null else 0.04), 0.16, 0.28)
	box.size = Vector3(span, 0.075, span)
	_body_col.shape = box
	_body_col.position = Vector3(0.0, 0.036, 0.0)
	body.add_child(_body_col)


func set_collider_enabled(enabled: bool) -> void:
	if _body_col != null:
		_body_col.disabled = not enabled


func set_hovered(hovered: bool) -> void:
	if visual_root == null:
		return
	var mat: StandardMaterial3D = null
	if hovered:
		mat = CableMaterialCache.get_mat(Color(0.28, 0.92, 1.0, 0.25), 0.0, 0.4, true, 1.1)
	_apply_overlay(visual_root, mat)


func _apply_overlay(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_overlay = mat
	for child in node.get_children():
		_apply_overlay(child, mat)


func play_settle_bounce() -> void:
	if visual_root == null or not is_inside_tree():
		return
	visual_root.position = Vector3(0.0, 0.035, 0.0)
	var tw := create_tween()
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(visual_root, "position", Vector3(0.0, -0.003, 0.0), 0.08)
	tw.tween_property(visual_root, "position", Vector3.ZERO, 0.05)
