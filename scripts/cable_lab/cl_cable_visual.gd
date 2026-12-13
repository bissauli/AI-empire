class_name CLCableVisual
extends Node3D

static var _active_sims: Array[CLCableVisual] = []

var cable_data: CableData = null
var feel: FeelConfig = null
var edge: ConnectionGraph.CableEdge = null
var port_a: CLPortNode = null
var port_b: CLPortNode = null
var sim: CablePhysicsSim = CablePhysicsSim.new()
# Intermediate world-space guides. The plugs remain bound to the moving ports.
var route_points: PackedVector3Array = PackedVector3Array()
var _guides: PackedVector3Array = PackedVector3Array()
var _required_length_m: float = 0.0

var _mesh_instance: MeshInstance3D = null
var _plug_a: Node3D = null
var _plug_b: Node3D = null
var _initialized: bool = false
var _last_lod_sides: int = 8
var _is_preview_mode: bool = false
var _is_overstretched: bool = false
var _is_bend_bad: bool = false


func is_bend_violated() -> bool:
	return _is_bend_bad


func _exit_tree() -> void:
	_unregister_active_sim()


func configure(p_cable_data: CableData, p_feel: FeelConfig = null) -> void:
	cable_data = p_cable_data
	feel = p_feel
	if cable_data != null:
		sim.physical_length_m = cable_data.length_m
		sim.cable_radius = maxf(cable_data.radius_m, 0.002)
		sim.stiffness = cable_data.stiffness


func _register_active_sim() -> void:
	if not _active_sims.has(self):
		_active_sims.append(self)


func _unregister_active_sim() -> void:
	_active_sims.erase(self)


func _physics_process(delta: float) -> void:
	if not _initialized:
		return
	if not _guides.is_empty():
		if port_a != null and port_b != null:
			var start := port_a.get_plug_global_position()
			var end := port_b.get_plug_global_position()
			if start != _guides[0] or end != _guides[-1]:
				update_endpoints(start, end)
		return
	if port_a != null and port_b != null:
		sim.set_endpoints(port_a.get_plug_global_position(), port_b.get_plug_global_position())

	if sim.is_sleeping:
		_unregister_active_sim()
		return

	_register_active_sim()
	var max_sims := feel.cable_max_active_sims if feel != null else 6
	var my_idx := _active_sims.find(self)
	if not _is_preview_mode and my_idx >= max_sims:
		return

	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state if is_inside_tree() else null
	if sim.step(delta, space_state):
		_check_bend_warning()
		_rebuild_mesh()


func update_endpoints(
	start_global: Vector3,
	end_global: Vector3,
	is_preview: bool = false,
	is_overstretched: bool = false
) -> void:
	_is_preview_mode = is_preview
	_is_overstretched = is_overstretched
	_ensure_nodes()

	var first_init := not _initialized
	var len_m := cable_data.length_m if cable_data != null else 1.0
	var stiff := cable_data.stiffness if cable_data != null else 0.35
	sim.is_preview = is_preview
	sim.cable_radius = maxf(cable_data.radius_m if cable_data != null else 0.005, 0.002)

	if not route_points.is_empty():
		_unregister_active_sim()
		sim.physical_length_m = len_m
		_update_guides(start_global, end_global)
		_initialized = true
		return
	if not _guides.is_empty():
		_guides.clear()
		_is_bend_bad = false
		first_init = true
	if first_init:
		sim.initialize(start_global, end_global, len_m, stiff)
		_initialized = true
	else:
		sim.physical_length_m = len_m
		sim.set_endpoints(start_global, end_global)

	_apply_jacket_material()
	if is_preview or first_init:
		_rebuild_mesh()


# Guides constrain the jacket to a channel. Round corners within the available
# space and measure the resulting curvature with the same test as free cables.
func _update_guides(start: Vector3, end: Vector3) -> void:
	var path := PackedVector3Array([start])
	path.append_array(route_points)
	path.append(end)
	if _guides == path:
		_is_overstretched = _is_overstretched or _required_length_m > sim.physical_length_m
		_check_bend_warning()
		return
	_guides = path
	_required_length_m = 0.0
	var radius := maxf(sim.cable_radius, cable_data.min_bend_radius_m if cable_data != null else 0.0)
	var samples := PackedVector3Array([start])
	for i in range(1, path.size()):
		var corner := path[i]
		var incoming := corner - path[i - 1]
		_required_length_m += incoming.length()
		if i == path.size() - 1 or incoming.is_zero_approx():
			continue
		var outgoing := path[i + 1] - corner
		var trim := minf(radius * 2.0, minf(incoming.length(), outgoing.length()) * 0.45)
		if trim <= 0.0:
			continue
		var a := corner - incoming.normalized() * trim
		var b := corner + outgoing.normalized() * trim
		for step in range(7):
			var t := float(step) / 6.0
			samples.append(a.lerp(corner, t).lerp(corner.lerp(b, t), t))
	samples.append(end)
	sim.positions = samples
	_is_overstretched = _is_overstretched or _required_length_m > sim.physical_length_m
	_check_bend_warning()
	_rebuild_mesh()


func attach_ports(a: CLPortNode, b: CLPortNode, p_edge: ConnectionGraph.CableEdge) -> void:
	edge = p_edge
	port_a = a
	port_b = b
	a.connected_visual = self
	b.connected_visual = self
	_rebuild_plug_meshes()
	update_endpoints(a.get_plug_global_position(), b.get_plug_global_position(), false, false)
	if route_points.is_empty():
		for i in range(1, sim.positions.size() - 1):
			sim.positions[i] += Vector3(0.0, -0.012, 0.0)
		_check_bend_warning()
		_rebuild_mesh()
	a.sync_from_graph()
	b.sync_from_graph()
	GameEvents.vfx_requested.emit(&"cable_spark", b.get_plug_global_position(), Vector3.UP)


func detach_and_free() -> void:
	if port_a != null and is_instance_valid(port_a):
		if port_a.connected_visual == self:
			port_a.connected_visual = null
		port_a.sync_from_graph()
	if port_b != null and is_instance_valid(port_b):
		if port_b.connected_visual == self:
			port_b.connected_visual = null
		port_b.sync_from_graph()
	port_a = null
	port_b = null
	_unregister_active_sim()
	queue_free()


func _check_bend_warning() -> void:
	if cable_data == null or (_is_preview_mode and _guides.is_empty()):
		_is_bend_bad = false
		return
	var check_on := feel == null or feel.cable_bend_warning_enabled
	_is_bend_bad = check_on and sim.is_bend_violated(cable_data.min_bend_radius_m)
	if edge != null:
		edge.min_bend_violated = _is_bend_bad
	_apply_jacket_material()


func _ensure_nodes() -> void:
	if _mesh_instance == null:
		_mesh_instance = MeshInstance3D.new()
		add_child(_mesh_instance)
	if _plug_a == null:
		_rebuild_plug_meshes()


func _rebuild_plug_meshes() -> void:
	if _plug_a != null:
		_plug_a.queue_free()
	if _plug_b != null:
		_plug_b.queue_free()
	var ca := cable_data.connector_a if cable_data != null else null
	var cb := cable_data.connector_b if cable_data != null else null
	if edge != null and edge.flipped:
		var tmp := ca
		ca = cb
		cb = tmp
	_plug_a = CLCableActor.build_plug_mesh(ca)
	_plug_b = CLCableActor.build_plug_mesh(cb)
	add_child(_plug_a)
	add_child(_plug_b)


func _apply_jacket_material() -> void:
	if _mesh_instance == null:
		return
	var base_col := cable_data.jacket_color if cable_data != null else Color(0.10, 0.10, 0.13)
	if _is_overstretched:
		_mesh_instance.material_override = CableMaterialCache.get_mat(Color(1.0, 0.22, 0.22, 0.85), 0.05, 0.5, true, 1.35)
	elif _is_bend_bad:
		_mesh_instance.material_override = CableMaterialCache.get_mat(Color(1.0, 0.42, 0.14), 0.1, 0.55, true, 0.85)
	elif _is_preview_mode:
		var ratio := sim.get_tension_ratio()
		if not _guides.is_empty():
			ratio = _required_length_m / maxf(sim.physical_length_m, 0.05)
		var pcol := Color(0.22, 0.95, 0.55, 0.78) if ratio < 0.85 else Color(1.0, 0.78, 0.18, 0.82)
		_mesh_instance.material_override = CableMaterialCache.get_mat(pcol, 0.05, 0.5, true, 0.95)
	else:
		_mesh_instance.material_override = CableMaterialCache.get_mat(base_col, 0.10, 0.72)


func _compute_lod_sides() -> int:
	var sides := 8
	var cam := get_viewport().get_camera_3d() if is_inside_tree() and get_viewport() != null else null
	if cam != null and sim.positions.size() > 0:
		var mid := sim.positions[sim.positions.size() / 2]
		var dist := cam.global_position.distance_to(mid)
		if dist >= 8.0:
			sides = 4
		elif dist >= 3.5:
			sides = 6
	if feel != null and feel.cable_web_quality_mode:
		sides = maxi(4, sides - 2)
	return sides


func _rebuild_mesh() -> void:
	if _mesh_instance == null or sim.positions.size() < 2:
		return
	var count := sim.positions.size()
	var in_tree := is_inside_tree()
	var points := PackedVector3Array()
	points.resize(count)
	for i in range(count):
		var gp: Vector3 = sim.positions[i]
		points[i] = to_local(gp) if in_tree else gp

	var sides := _compute_lod_sides()
	_last_lod_sides = sides
	var radius := sim.cable_radius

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
	if _plug_a != null:
		_plug_a.position = p0
		if in_tree and p0.distance_to(p1) > 0.02 and (points[1] - p0).length_squared() > 0.00001:
			var up_a := Vector3.UP if absf((points[1] - p0).normalized().dot(Vector3.UP)) < 0.98 else Vector3.FORWARD
			_plug_a.look_at(to_global(points[1]), up_a)
	if _plug_b != null:
		_plug_b.position = p1
		if in_tree and p0.distance_to(p1) > 0.02 and (points[count - 2] - p1).length_squared() > 0.00001:
			var up_b := Vector3.UP if absf((points[count - 2] - p1).normalized().dot(Vector3.UP)) < 0.98 else Vector3.FORWARD
			_plug_b.look_at(to_global(points[count - 2]), up_b)
