class_name PowerCable3D
extends Node3D

var cable_kind: String = "power"
var part_id: String = "cable_power_std"
var max_length: float = 2.6
var port_a: CablePort = null
var port_b: CablePort = null
var verlet_sim: VerletCableSim = VerletCableSim.new()

var _mesh_instance: MeshInstance3D
var _material: StandardMaterial3D
var _plug_a: MeshInstance3D
var _plug_b: MeshInstance3D
var _plug_mat: StandardMaterial3D
var _initialized: bool = false


func configure(p_part_id: String, p_cable_kind: String, p_max_length: float) -> void:
	part_id = p_part_id
	cable_kind = p_cable_kind
	max_length = p_max_length
	if verlet_sim != null:
		verlet_sim.max_length = max_length
		verlet_sim.cable_radius = _get_cable_radius()


func setup(start_global: Vector3, end_global: Vector3) -> void:
	update_endpoints(start_global, end_global, false, false)


func is_settled() -> bool:
	return verlet_sim.is_sleeping


func _physics_process(delta: float) -> void:
	if not _initialized or verlet_sim == null:
		return
	if port_a != null and port_b != null:
		verlet_sim.set_endpoints(port_a.get_plug_global_position(), port_b.get_plug_global_position())
	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state if is_inside_tree() else null
	if verlet_sim.step(delta, space_state):
		_rebuild_mesh()


func update_endpoints(
	start_global: Vector3,
	end_global: Vector3,
	is_preview: bool = false,
	is_overstretched: bool = false
) -> void:
	_ensure_nodes()

	var first_init: bool = not _initialized
	verlet_sim.cable_radius = _get_cable_radius()
	verlet_sim.is_preview = is_preview

	if first_init:
		verlet_sim.initialize(start_global, end_global, max_length)
		_initialized = true
	else:
		verlet_sim.max_length = max_length
		verlet_sim.set_endpoints(start_global, end_global)

	_apply_colors(is_preview, is_overstretched)

	if is_preview or first_init:
		_rebuild_mesh()


func _get_cable_radius() -> float:
	return 0.011 if cable_kind == "power" else 0.0085


func _rebuild_mesh() -> void:
	if _mesh_instance == null or verlet_sim == null or verlet_sim.positions.size() < 2:
		return

	var count: int = verlet_sim.positions.size()
	var in_tree: bool = is_inside_tree()
	var points: PackedVector3Array = PackedVector3Array()
	points.resize(count)
	for i in range(count):
		var gp: Vector3 = verlet_sim.positions[i]
		points[i] = to_local(gp) if in_tree else gp

	var sides: int = 8
	var radius: float = _get_cable_radius()

	# Compute tangents per node
	var tangents: Array[Vector3] = []
	tangents.resize(count)
	for i in range(count):
		var t: Vector3
		if i == 0:
			t = points[1] - points[0]
		elif i == count - 1:
			t = points[i] - points[i - 1]
		else:
			t = points[i + 1] - points[i - 1]
		if t.length_squared() < 0.000001:
			t = tangents[i - 1] if i > 0 else Vector3.FORWARD
		else:
			t = t.normalized()
		tangents[i] = t

	# Parallel transport frame along the curve
	var t0: Vector3 = tangents[0]
	var up_ref: Vector3 = Vector3.UP if absf(t0.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var right: Vector3 = t0.cross(up_ref).normalized()
	var up: Vector3 = right.cross(t0).normalized()

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var rings: Array = []
	rings.resize(count)

	for i in range(count):
		var cur_t: Vector3 = tangents[i]
		if i > 0:
			var proj_right: Vector3 = right - cur_t * right.dot(cur_t)
			if proj_right.length_squared() > 0.000001:
				right = proj_right.normalized()
				up = right.cross(cur_t).normalized()
			else:
				var fallback_ref: Vector3 = Vector3.UP if absf(cur_t.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
				right = cur_t.cross(fallback_ref).normalized()
				up = right.cross(cur_t).normalized()

		var ring: PackedVector3Array = PackedVector3Array()
		ring.resize(sides)
		var center: Vector3 = points[i]
		for s in range(sides):
			var angle: float = float(s) * TAU / float(sides)
			var offset: Vector3 = (right * cos(angle) + up * sin(angle)) * radius
			ring[s] = center + offset
		rings[i] = ring

	for i in range(count - 1):
		var r0: PackedVector3Array = rings[i]
		var r1: PackedVector3Array = rings[i + 1]
		for s in range(sides):
			var next_s: int = (s + 1) % sides
			var v00: Vector3 = r0[s]
			var v01: Vector3 = r0[next_s]
			var v10: Vector3 = r1[s]
			var v11: Vector3 = r1[next_s]

			st.add_vertex(v00)
			st.add_vertex(v10)
			st.add_vertex(v01)

			st.add_vertex(v01)
			st.add_vertex(v10)
			st.add_vertex(v11)

	st.generate_normals()
	_mesh_instance.mesh = st.commit()

	var p0: Vector3 = points[0]
	var p1: Vector3 = points[count - 1]
	_plug_a.position = p0
	_plug_b.position = p1

	if in_tree and p0.distance_to(p1) > 0.02:
		var dir_a: Vector3 = points[1] - p0
		if dir_a.length_squared() > 0.00001:
			var up_a: Vector3 = Vector3.UP if absf(dir_a.normalized().dot(Vector3.UP)) < 0.98 else Vector3.FORWARD
			_plug_a.look_at(to_global(points[1]), up_a)
		var dir_b: Vector3 = points[count - 2] - p1
		if dir_b.length_squared() > 0.00001:
			var up_b: Vector3 = Vector3.UP if absf(dir_b.normalized().dot(Vector3.UP)) < 0.98 else Vector3.FORWARD
			_plug_b.look_at(to_global(points[count - 2]), up_b)


func _ensure_nodes() -> void:
	if _mesh_instance != null:
		return
	_material = StandardMaterial3D.new()
	_material.roughness = 0.65
	_material.metallic = 0.12

	_mesh_instance = MeshInstance3D.new()
	_mesh_instance.material_override = _material
	add_child(_mesh_instance)

	_plug_mat = StandardMaterial3D.new()
	_plug_mat.roughness = 0.4
	_plug_mat.emission_enabled = true

	var pm := BoxMesh.new()
	pm.size = Vector3(0.026, 0.026, 0.036)
	_plug_a = MeshInstance3D.new()
	_plug_a.mesh = pm
	_plug_a.material_override = _plug_mat
	add_child(_plug_a)

	_plug_b = MeshInstance3D.new()
	_plug_b.mesh = pm
	_plug_b.material_override = _plug_mat
	add_child(_plug_b)


func _apply_colors(is_preview: bool, is_overstretched: bool) -> void:
	var base_col := Color(0.10, 0.10, 0.13) if cable_kind == "power" else Color(0.12, 0.44, 0.96)
	var accent_col := Color(0.95, 0.62, 0.12) if cable_kind == "power" else Color(0.25, 0.88, 1.0)

	if is_overstretched:
		base_col = Color(0.95, 0.18, 0.18)
		accent_col = Color(1.0, 0.25, 0.25)

	if is_preview:
		_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_material.albedo_color = Color(base_col.r, base_col.g, base_col.b, 0.72)
		_material.emission_enabled = true
		_material.emission = accent_col if is_overstretched else base_col
		_material.emission_energy_multiplier = 1.2 if is_overstretched else 0.75
	else:
		_material.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
		_material.albedo_color = base_col
		_material.emission_enabled = cable_kind == "network"
		_material.emission = base_col
		_material.emission_energy_multiplier = 0.2

	_plug_mat.albedo_color = accent_col
	_plug_mat.emission = accent_col
	_plug_mat.emission_energy_multiplier = 1.1 if is_preview else 0.45


func attach_ports(a: CablePort, b: CablePort) -> void:
	port_a = a
	port_b = b
	a.connected_port = b
	a.connected_cable = self
	b.connected_port = a
	b.connected_cable = self
	update_endpoints(a.get_plug_global_position(), b.get_plug_global_position(), false, false)
	a.refresh_led()
	b.refresh_led()
	_notify_device(a.owner_device)
	_notify_device(b.owner_device)


func detach_and_get_part_id() -> String:
	var dev_a := port_a.owner_device if port_a != null else null
	var dev_b := port_b.owner_device if port_b != null else null
	if port_a != null:
		port_a.connected_port = null
		port_a.connected_cable = null
		port_a.refresh_led()
	if port_b != null:
		port_b.connected_port = null
		port_b.connected_cable = null
		port_b.refresh_led()
	port_a = null
	port_b = null
	_notify_device(dev_a)
	_notify_device(dev_b)
	queue_free()
	return part_id


func _notify_device(dev: Node) -> void:
	if dev != null and dev.has_method("on_cables_changed"):
		dev.on_cables_changed()
