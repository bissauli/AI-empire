class_name VSCableVisual
extends Node3D

var cable_id: String = ""
var part_id: String = "cable_power_std"
var max_length_m: float = 2.6
var port_a: VSCablePort = null
var port_b: VSCablePort = null
var verlet: VerletCableSim = VerletCableSim.new()

var _mesh_instance: MeshInstance3D = null
var _material: StandardMaterial3D = null
var _plug_a: MeshInstance3D = null
var _plug_b: MeshInstance3D = null
var _plug_mat: StandardMaterial3D = null
var _initialized: bool = false


func configure(p_part_id: String, p_max_len: float) -> void:
	part_id = p_part_id
	max_length_m = p_max_len
	verlet.max_length = max_length_m
	verlet.cable_radius = 0.011


func _physics_process(delta: float) -> void:
	if not _initialized:
		return
	if port_a != null and port_b != null:
		verlet.set_endpoints(port_a.get_plug_global_position(), port_b.get_plug_global_position())
	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state if is_inside_tree() else null
	if verlet.step(delta, space_state):
		_rebuild_mesh()


func update_endpoints(
	start_global: Vector3,
	end_global: Vector3,
	is_preview: bool = false,
	is_overstretched: bool = false
) -> void:
	_ensure_nodes()
	var first_init := not _initialized
	verlet.cable_radius = 0.011
	verlet.is_preview = is_preview

	if first_init:
		verlet.initialize(start_global, end_global, max_length_m)
		_initialized = true
	else:
		verlet.max_length = max_length_m
		verlet.set_endpoints(start_global, end_global)

	_apply_colors(is_preview, is_overstretched)
	if is_preview or first_init:
		_rebuild_mesh()


func attach_ports(a: VSCablePort, b: VSCablePort, p_cable_id: String) -> void:
	cable_id = p_cable_id
	port_a = a
	port_b = b
	a.connected_port = b
	a.connected_cable = self
	b.connected_port = a
	b.connected_cable = self
	update_endpoints(a.get_plug_global_position(), b.get_plug_global_position(), false, false)
	for i in range(1, verlet.positions.size() - 1):
		verlet.positions[i] += Vector3(0.0, -0.015, 0.0)
	if _plug_mat != null and is_inside_tree():
		_plug_mat.emission_energy_multiplier = 1.8
		var tw := create_tween()
		tw.tween_property(_plug_mat, "emission_energy_multiplier", 0.45, 0.22)
	GameEvents.vfx_requested.emit(&"cable_spark", b.get_plug_global_position(), Vector3.UP)
	a.refresh_led()
	b.refresh_led()
	_notify_owner(a.owner_actor)
	_notify_owner(b.owner_actor)


func detach_ports() -> void:
	var owner_a := port_a.owner_actor if port_a != null else null
	var owner_b := port_b.owner_actor if port_b != null else null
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
	_notify_owner(owner_a)
	_notify_owner(owner_b)
	queue_free()


func _notify_owner(owner: Node3D) -> void:
	if owner != null and owner.has_method("on_cables_changed"):
		owner.call("on_cables_changed")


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
	var base_col := Color(0.10, 0.10, 0.13)
	var accent_col := Color(0.95, 0.62, 0.12)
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
		_material.emission_enabled = false

	_plug_mat.albedo_color = accent_col
	_plug_mat.emission = accent_col
	_plug_mat.emission_energy_multiplier = 1.1 if is_preview else 0.45


func _rebuild_mesh() -> void:
	if _mesh_instance == null or verlet.positions.size() < 2:
		return
	var count := verlet.positions.size()
	var in_tree := is_inside_tree()
	var points := PackedVector3Array()
	points.resize(count)
	for i in range(count):
		var gp: Vector3 = verlet.positions[i]
		points[i] = to_local(gp) if in_tree else gp

	var sides := 8
	var radius := 0.011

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

	var t0 := tangents[0]
	var up_ref := Vector3.UP if absf(t0.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var right := t0.cross(up_ref).normalized()
	var up := right.cross(t0).normalized()

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var rings: Array = []
	rings.resize(count)
	for i in range(count):
		var cur_t := tangents[i]
		if i > 0:
			var proj_right := right - cur_t * right.dot(cur_t)
			if proj_right.length_squared() > 0.000001:
				right = proj_right.normalized()
				up = right.cross(cur_t).normalized()
			else:
				var fallback_ref := Vector3.UP if absf(cur_t.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
				right = cur_t.cross(fallback_ref).normalized()
				up = right.cross(cur_t).normalized()
		var ring := PackedVector3Array()
		ring.resize(sides)
		var center := points[i]
		for s in range(sides):
			var angle := float(s) * TAU / float(sides)
			ring[s] = center + (right * cos(angle) + up * sin(angle)) * radius
		rings[i] = ring

	for i in range(count - 1):
		var r0: PackedVector3Array = rings[i]
		var r1: PackedVector3Array = rings[i + 1]
		for s in range(sides):
			var next_s := (s + 1) % sides
			st.add_vertex(r0[s])
			st.add_vertex(r1[s])
			st.add_vertex(r0[next_s])
			st.add_vertex(r0[next_s])
			st.add_vertex(r1[s])
			st.add_vertex(r1[next_s])

	st.generate_normals()
	_mesh_instance.mesh = st.commit()

	var p0 := points[0]
	var p1 := points[count - 1]
	_plug_a.position = p0
	_plug_b.position = p1
	if in_tree and p0.distance_to(p1) > 0.02:
		var dir_a := points[1] - p0
		if dir_a.length_squared() > 0.00001:
			var up_a := Vector3.UP if absf(dir_a.normalized().dot(Vector3.UP)) < 0.98 else Vector3.FORWARD
			_plug_a.look_at(to_global(points[1]), up_a)
		var dir_b := points[count - 2] - p1
		if dir_b.length_squared() > 0.00001:
			var up_b := Vector3.UP if absf(dir_b.normalized().dot(Vector3.UP)) < 0.98 else Vector3.FORWARD
			_plug_b.look_at(to_global(points[count - 2]), up_b)
