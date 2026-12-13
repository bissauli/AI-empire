class_name CablePhysicsSim
extends RefCounted

var node_count: int = 18
var gravity: float = -11.5
var damping: float = 0.91
var constraint_iterations: int = 10
var cable_radius: float = 0.005
var physical_length_m: float = 1.0
var stiffness: float = 0.35
var is_preview: bool = false

var positions: PackedVector3Array = PackedVector3Array()
var prev_positions: PackedVector3Array = PackedVector3Array()
var is_sleeping: bool = false

var _sleep_timer: float = 0.0
var _initialized: bool = false
var _ray_params: PhysicsRayQueryParameters3D = null


func initialize(
	start_pos: Vector3,
	end_pos: Vector3,
	p_length_m: float,
	p_stiffness: float = 0.35
) -> void:
	physical_length_m = maxf(p_length_m, 0.15)
	stiffness = clampf(p_stiffness, 0.0, 1.0)
	node_count = maxi(node_count, 4)

	positions.resize(node_count)
	prev_positions.resize(node_count)

	var dist: float = start_pos.distance_to(end_pos)
	var excess: float = maxf(0.0, physical_length_m - dist)
	var sag: float = clampf(excess * 0.42, 0.02, 1.25)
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
		initialize(start_pos, end_pos, physical_length_m, stiffness)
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
	if is_sleeping or not _initialized or positions.size() < 4 or delta <= 0.0:
		return false

	var dt: float = minf(delta, 0.033)
	var start_pinned: Vector3 = positions[0]
	var end_pinned: Vector3 = positions[node_count - 1]

	# True physical segment length (1 Godot unit = 1 meter)
	var rest_len: float = physical_length_m / float(node_count - 1)
	var bend_target_len: float = rest_len * 2.0 * (1.0 - stiffness * 0.04)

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

	# Distance & gentle stiffness bending relaxation
	var bend_weight: float = stiffness * 0.16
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

		if bend_weight > 0.01:
			for i in range(1, node_count - 3):
				var b0: Vector3 = positions[i]
				var b2: Vector3 = positions[i + 2]
				var bdiff: Vector3 = b2 - b0
				var blen: float = bdiff.length()
				if blen > 0.0001 and blen < bend_target_len:
					var berr: float = ((blen - bend_target_len) / blen) * bend_weight
					var bhalf: Vector3 = bdiff * (berr * 0.5)
					positions[i] = b0 + bhalf
					positions[i + 2] = b2 - bhalf

	# World surface collision & draping (floor, bench, racks)
	var floor_y: float = cable_radius + 0.004
	if space_state != null and _ray_params == null:
		_ray_params = PhysicsRayQueryParameters3D.new()
		_ray_params.collision_mask = 1 | 2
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
		if _sleep_timer >= 0.45:
			is_sleeping = true
	else:
		_sleep_timer = 0.0

	return true


func get_current_path_length() -> float:
	if positions.size() < 2:
		return 0.0
	var total := 0.0
	for i in range(positions.size() - 1):
		total += positions[i].distance_to(positions[i + 1])
	return total


func get_straight_distance() -> float:
	if positions.size() < 2:
		return 0.0
	return positions[0].distance_to(positions[positions.size() - 1])


func get_tension_ratio() -> float:
	return get_straight_distance() / maxf(physical_length_m, 0.05)


func get_min_bend_radius_m() -> float:
	if positions.size() < 3:
		return 999.0
	var min_r := 999.0
	for i in range(1, positions.size() - 1):
		var a := positions[i - 1]
		var b := positions[i]
		var c := positions[i + 1]
		var ab := b - a
		var bc := c - b
		var ac := c - a
		var len_a := ab.length()
		var len_b := bc.length()
		var len_c := ac.length()
		if len_a < 0.002 or len_b < 0.002 or len_c < 0.002:
			continue
		var area2 := ab.cross(bc).length()
		if area2 < 0.00001:
			continue
		var r := (len_a * len_b * len_c) / (2.0 * area2)
		if r < min_r:
			min_r = r
	return min_r


func is_bend_violated(min_allowed_radius_m: float) -> bool:
	if min_allowed_radius_m <= 0.001:
		return false
	return get_min_bend_radius_m() < min_allowed_radius_m
