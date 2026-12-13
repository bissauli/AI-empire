extends RefCounted


static func recommend(a: CLPortNode, b: CLPortNode, distance: float) -> CableData:
	if a == null or b == null or a == b or a.graph == null or a.graph != b.graph:
		return null
	var best: CableData = null
	for cable in PartRegistry.get_all_cables():
		if cable.length_m < distance or (best != null and cable.length_m >= best.length_m):
			continue
		# Graph validation checks occupancy, device roles and both plug orientations.
		var check := a.graph.validate_connection(
			cable, a.container_id, a.port_id, b.container_id, b.port_id, distance
		)
		var result := check.result as CompatibilityResult
		if result.ok:
			best = cable
	return best


static func length_m(a: Vector3, b: Vector3, points: PackedVector3Array) -> float:
	var previous := a
	var total := 0.0
	for point in points:
		total += previous.distance_to(point)
		previous = point
	return total + previous.distance_to(b)


static func rack_points(rack: VSPartActor, a: Vector3, b: Vector3, clearance: float) -> PackedVector3Array:
	var points := PackedVector3Array()
	if rack == null or rack.part_data == null or not rack.part_data.is_rack():
		return points
	var center := rack.part_data.bounds_offset
	var half_size := rack.part_data.bounds_size * 0.5
	var start := rack.to_local(a) - center
	var end := rack.to_local(b) - center
	var gap := maxf(clearance, 0.0)
	# The rear face is local -Z. Keep horizontal runs behind the rack and
	# send height changes through the nearer of the two upright channels.
	var rear := -half_size.z - gap
	var side := (half_size.x + gap) * (-1.0 if start.x + end.x < 0.0 else 1.0)
	var entry_y := clampf(start.y, -half_size.y, half_size.y)
	var exit_y := clampf(end.y, -half_size.y, half_size.y)
	var guides := PackedVector3Array()
	var project_start := start.z > rear and absf(start.x) <= half_size.x
	var project_end := end.z > rear and absf(end.x) <= half_size.x
	if project_start:
		guides.append(Vector3(start.x, entry_y, rear))
	if not is_equal_approx(entry_y, exit_y) or not (project_start or project_end):
		guides.append(Vector3(side, entry_y, rear))
		guides.append(Vector3(side, exit_y, rear))
	if project_end:
		guides.append(Vector3(end.x, exit_y, rear))
	var previous := a
	for guide in guides:
		var point := rack.to_global(center + guide)
		if not point.is_equal_approx(previous) and not point.is_equal_approx(b):
			points.append(point)
			previous = point
	return points
