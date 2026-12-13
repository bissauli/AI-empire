class_name PlacementGhostController
extends RefCounted

var yaw_deg: float = 0.0
var is_valid: bool = false
var invalid_reason: String = ""

var _ghost: Node3D = null
var _ghost_id: String = ""
var _has_material := false


func has_ghost() -> bool:
	return _ghost != null and is_instance_valid(_ghost)


static func surface_position(part: PartData, point: Vector3) -> Vector3:
	# Translate the authored lower bound onto the hit plane, regardless of category.
	return point + Vector3.UP * (part.bounds_size.y * 0.5 - part.bounds_offset.y)


func update_part_surface_ghost(world: Node3D, space: PhysicsDirectSpaceState3D, actor: VSPartActor, hit_pos: Vector3) -> void:
	if actor == null or actor.part_data == null:
		return
	var pid := actor.part_data.id
	if _ghost == null or _ghost_id != pid:
		clear()
		_ghost_id = pid
		_ghost = VSGreyboxMesh.build_part_visual(actor.part_data)
		if world != null:
			world.add_child(_ghost)

	var placed_pos := surface_position(actor.part_data, hit_pos)
	_ghost.global_position = placed_pos
	_ghost.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	_ghost.visible = true

	var check := _check_surface_clearance(space, actor, placed_pos)
	invalid_reason = check.reason
	_set_validity(check.ok, 0.45)


func update_cable_surface_ghost(world: Node3D, cable_actor: CLCableActor, hit_pos: Vector3) -> void:
	if cable_actor == null or cable_actor.cable_data == null:
		return
	var gid := "cable_" + cable_actor.cable_data.id
	if _ghost == null or _ghost_id != gid:
		clear()
		_ghost_id = gid
		var g_pd := PartData.new()
		g_pd.id = gid
		g_pd.category = PartData.Category.CABLE
		g_pd.base_color = cable_actor.cable_data.jacket_color
		g_pd.accent_color = cable_actor.cable_data.connector_a.accent_color if cable_actor.cable_data.connector_a != null else Color(0.95, 0.62, 0.12)
		_ghost = VSGreyboxMesh.build_part_visual(g_pd)
		if world != null:
			world.add_child(_ghost)

	_ghost.global_position = hit_pos
	_ghost.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	_ghost.visible = true
	invalid_reason = ""
	_set_validity(true, 0.45)


func update_slot_ghost(world: Node3D, slot: BuildSlot, pd: PartData, valid: bool, feel: FeelConfig, delta: float = 0.016) -> void:
	if slot == null or pd == null:
		return
	var target_tf := slot.get_snap_global_transform()
	var is_new := _ghost == null or _ghost_id != ("slot_" + pd.id)
	if is_new:
		clear()
		_ghost_id = "slot_" + pd.id
		_ghost = VSGreyboxMesh.build_part_visual(pd)
		if world != null:
			world.add_child(_ghost)
		_ghost.global_transform = Transform3D(target_tf.basis, target_tf.origin + Vector3(0.0, 0.08, 0.14))
	else:
		var assist := feel.rotation_assist_strength if feel != null else 0.7
		var pull_speed := 12.0 + assist * 26.0
		_ghost.global_transform = _ghost.global_transform.interpolate_with(target_tf, clampf(delta * pull_speed, 0.0, 1.0))
	_ghost.visible = true
	_set_validity(valid, 0.48)


func _set_validity(valid: bool, alpha: float) -> void:
	if _has_material and is_valid == valid:
		return
	_has_material = true
	is_valid = valid
	VSGreyboxMesh.apply_ghost_material(
		_ghost,
		Color(0.22, 0.96, 0.52) if valid else Color(0.98, 0.24, 0.24),
		alpha
	)


func rotate_step(feel: FeelConfig) -> float:
	var base_step := feel.rotate_step_deg if feel != null else 45.0
	var fine_step := feel.rotate_fine_step_deg if feel != null else 15.0
	var step := fine_step if Input.is_key_pressed(KEY_ALT) else base_step
	if Input.is_key_pressed(KEY_SHIFT):
		step = -step
	yaw_deg = fmod(yaw_deg + step, 360.0)
	return step


func clear() -> void:
	if _ghost != null and is_instance_valid(_ghost):
		_ghost.queue_free()
	_ghost = null
	_has_material = false
	_ghost_id = ""
	is_valid = false
	invalid_reason = ""


func _check_surface_clearance(space: PhysicsDirectSpaceState3D, actor: VSPartActor, world_pos: Vector3) -> CompatibilityResult:
	if not actor.part_data.placeable_on_surface:
		return CompatibilityResult.fail(Loc.t("PLACE_UNSUPPORTED"))
	if space == null:
		return CompatibilityResult.success()
	var shape := BoxShape3D.new()
	shape.size = actor.part_data.bounds_size * 0.88
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	var basis := Basis(Vector3.UP, deg_to_rad(yaw_deg))
	query.transform = Transform3D(basis, world_pos + basis * actor.part_data.bounds_offset)
	query.collision_mask = 2
	var hits := space.intersect_shape(query, 4)
	for h in hits:
		var collider: Object = h.get("collider")
		if collider == actor.body or collider == actor.panel_picker or collider == actor.power_btn_picker:
			continue
		if collider != null and collider.has_meta("vs_actor"):
			var other := collider.get_meta("vs_actor") as VSPartActor
			if other != null and other != actor and not actor.is_ancestor_of(other):
				return CompatibilityResult.fail(Loc.t("PLACE_BLOCKED", [other.part_data.display_name]))
	return CompatibilityResult.success()
