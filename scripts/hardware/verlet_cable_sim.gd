class_name VerletCableSim
extends RefCounted

var node_count: int = 18
var gravity: float = -12.0
var damping: float = 0.93
var constraint_iterations: int = 8
var cable_radius: float = 0.012
var max_length: float = 2.6
var is_preview: bool = false

var positions: PackedVector3Array = PackedVector3Array()
var prev_positions: PackedVector3Array = PackedVector3Array()
var is_sleeping: bool = false

var _sleep_timer: float = 0.0
var _initialized: bool = false
var _ray_params: PhysicsRayQueryParameters3D = null


func initialize(start_pos: Vector3, end_pos: Vector3, p_max_length: float) -> void:
	max_length = maxf(p_max_length, 0.1)
	node_count = maxi(node_count, 2)

	positions.resize(node_count)
	prev_positions.resize(node_count)

	var dist: float = start_pos.distance_to(end_pos)
	var slack_ratio: float = clampf(1.0 - (dist / maxf(max_length, 0.5)), 0.12, 1.0)
	var sag: float = clampf(dist * 0.20 * slack_ratio, 0.03, 0.42)
	var floor_y: float = cable_radius + 0.004

	for i in range(node_count):
		var t: float = float(i) / float(node_count - 1)
		var pt: Vector3 = start_pos.lerp(end_pos, t)
		pt.y -= sin(t * PI) * sag
		if i > 0 and i < node_count - 1:
			pt.y = maxf(pt.y, floor_y)
		positions[i] = pt
		prev_positions[i] = pt

	_initialized = true
	wake()


func set_endpoints(start_pos: Vector3, end_pos: Vector3) -> void:
	if not _initialized or positions.size() != node_count:
		initialize(start_pos, end_pos, max_length)
		return

	var d0: float = positions[0].distance_to(start_pos)
	var d1: float = positions[node_count - 1].distance_to(end_pos)

	positions[0] = start_pos
	prev_positions[0] = start_pos
	positions[node_count - 1] = end_pos
	prev_positions[node_count - 1] = end_pos

	if d0 > 0.002 or d1 > 0.002:
		wake()


func wake() -> void:
	is_sleeping = false
	_sleep_timer = 0.0


func step(delta: float, space_state: PhysicsDirectSpaceState3D = null) -> bool:
	if is_sleeping or not _initialized or positions.size() < 2 or delta <= 0.0:
		return false

	var dt: float = minf(delta, 0.033)
	var start_pinned: Vector3 = positions[0]
	var end_pinned: Vector3 = positions[node_count - 1]

	var dist: float = start_pinned.distance_to(end_pinned)
	var rest_len: float = clampf(dist * 1.12, dist, max_length) / float(node_count - 1)

	var max_vel: float = 8.0
	var max_disp: float = max_vel * dt
	var grav_step: Vector3 = Vector3(0.0, gravity * dt * dt, 0.0)

	# Verlet integration with velocity clamping
	for i in range(1, node_count - 1):
		var cur: Vector3 = positions[i]
		var prev: Vector3 = prev_positions[i]
		var vel: Vector3 = (cur - prev) * damping
		var vel_len: float = vel.length()
		if vel_len > max_disp and vel_len > 0.00001:
			vel *= (max_disp / vel_len)
		prev_positions[i] = cur
		positions[i] = cur + vel + grav_step

	# Distance constraint relaxation
	for _iter in range(constraint_iterations):
		positions[0] = start_pinned
		positions[node_count - 1] = end_pinned
		for i in range(node_count - 1):
			var p0: Vector3 = positions[i]
			var p1: Vector3 = positions[i + 1]
			var diff: Vector3 = p1 - p0
			var seg_len: float = diff.length()
			if seg_len < 0.00001:
				continue
			var error: float = (seg_len - rest_len) / seg_len
			if i == 0:
				positions[i + 1] = p1 - diff * error
			elif i + 1 == node_count - 1:
				positions[i] = p0 + diff * error
			else:
				var half: Vector3 = diff * (error * 0.5)
				positions[i] = p0 + half
				positions[i + 1] = p1 - half

	# World surface collision & draping
	var floor_y: float = cable_radius + 0.004
	if space_state != null and _ray_params == null:
		_ray_params = PhysicsRayQueryParameters3D.new()
		_ray_params.collision_mask = 1
		_ray_params.collide_with_areas = false
		_ray_params.collide_with_bodies = true

	for i in range(1, node_count - 1):
		var pos: Vector3 = positions[i]
		if space_state != null:
			_ray_params.from = pos + Vector3(0.0, 0.06, 0.0)
			_ray_params.to = pos + Vector3(0.0, -0.04, 0.0)
			var hit: Dictionary = space_state.intersect_ray(_ray_params)
			if not hit.is_empty():
				var surface_y: float = (hit["position"] as Vector3).y + cable_radius + 0.002
				if pos.y < surface_y:
					pos.y = surface_y
		if pos.y < floor_y:
			pos.y = floor_y
		positions[i] = pos

	# Sleep optimization
	var total_disp: float = 0.0
	for i in range(1, node_count - 1):
		total_disp += positions[i].distance_to(prev_positions[i])

	if not is_preview and total_disp < 0.004:
		_sleep_timer += dt
		if _sleep_timer >= 0.5:
			is_sleeping = true
	else:
		_sleep_timer = 0.0

	return true
