class_name InspectModeController
extends RefCounted

signal cancel_requested()
signal primary_requested()
signal remove_requested()
signal rotate_requested()
signal focus_or_exit_requested()
signal preset_requested(preset_name: String)

var orbit_yaw: float = 0.0
var orbit_pitch: float = 0.25
var orbit_distance: float = 1.2
var orbit_pivot_y: float = 0.8
var orbit_pivot_world: Vector3 = Vector3.ZERO
var is_dragging: bool = false

var _rmb_press_pos: Vector2 = Vector2.ZERO
var _rmb_press_ms: int = 0
var _cam_blend_tween: Tween = null


func enter_actor(
	actor: VSPartActor,
	inspect_cam: Camera3D,
	feel: FeelConfig,
	host: Node
) -> void:
	if actor == null or actor.part_data == null:
		return
	is_dragging = false
	if actor.part_data.is_rack():
		orbit_yaw = actor.global_rotation.y + 0.15
		orbit_pitch = 0.18
		orbit_distance = 1.65
		orbit_pivot_y = 0.85
	else:
		orbit_yaw = actor.global_rotation.y + 0.35
		orbit_pitch = 0.45
		orbit_distance = 0.85
		orbit_pivot_y = actor.part_data.bounds_size.y * 0.5
	blend_to_actor(actor, inspect_cam, feel, host)


func enter_pivot(pivot_world: Vector3, yaw: float) -> void:
	is_dragging = false
	orbit_pivot_world = pivot_world
	orbit_yaw = yaw
	orbit_pitch = 0.22
	orbit_distance = 0.95


func handle_input(event: InputEvent, feel: FeelConfig, allow_presets: bool = true, allow_rotate: bool = true) -> bool:
	if allow_presets:
		if event.is_action_pressed(&"view_preset_1"):
			preset_requested.emit("front")
			return true
		elif event.is_action_pressed(&"view_preset_2"):
			preset_requested.emit("interior")
			return true
		elif event.is_action_pressed(&"view_preset_3"):
			preset_requested.emit("rear")
			return true
		elif event.is_action_pressed(&"view_preset_4"):
			preset_requested.emit("top")
			return true

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE:
			if mb.pressed:
				is_dragging = true
				_rmb_press_pos = mb.position
				_rmb_press_ms = Time.get_ticks_msec()
			else:
				var was_drag := _rmb_press_pos.distance_to(mb.position) > 5.0 or (Time.get_ticks_msec() - _rmb_press_ms) > 200
				is_dragging = false
				if mb.button_index == MOUSE_BUTTON_RIGHT and not was_drag:
					cancel_requested.emit()
			return true
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			orbit_distance = clampf(orbit_distance - 0.10, 0.35, 2.60)
			return true
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			orbit_distance = clampf(orbit_distance + 0.10, 0.35, 2.60)
			return true

	if event is InputEventMouseMotion and is_dragging:
		var mm := event as InputEventMouseMotion
		var sens := feel.inspect_orbit_sensitivity if feel != null else 0.0065
		orbit_yaw -= mm.relative.x * sens
		orbit_pitch = clampf(orbit_pitch + mm.relative.y * sens, deg_to_rad(-25.0), deg_to_rad(75.0))
		return true

	if event.is_action_pressed(&"build_primary"):
		primary_requested.emit()
		return true
	elif event.is_action_pressed(&"build_remove"):
		remove_requested.emit()
		return true
	elif allow_rotate and event.is_action_pressed(&"build_rotate"):
		rotate_requested.emit()
		return true
	elif event.is_action_pressed(&"build_inspect"):
		focus_or_exit_requested.emit()
		return true
	elif event is InputEventKey and (event as InputEventKey).pressed and (event as InputEventKey).keycode == KEY_ESCAPE:
		cancel_requested.emit()
		return true
	return false


func set_view_preset(preset_name: String, actor: VSPartActor, inspect_cam: Camera3D, feel: FeelConfig, host: Node) -> void:
	if actor == null:
		return
	var yaw_base := actor.global_rotation.y
	match preset_name:
		"front":
			orbit_yaw = yaw_base
			orbit_pitch = 0.16
		"interior":
			orbit_yaw = yaw_base + 0.35
			orbit_pitch = 0.48
		"rear":
			orbit_yaw = yaw_base + PI
			orbit_pitch = 0.16
		"top":
			orbit_yaw = yaw_base
			orbit_pitch = 1.15
	blend_to_actor(actor, inspect_cam, feel, host)


func blend_to_actor(actor: VSPartActor, inspect_cam: Camera3D, feel: FeelConfig, host: Node) -> void:
	if actor == null or inspect_cam == null or host == null or not host.is_inside_tree():
		return
	if _cam_blend_tween != null and _cam_blend_tween.is_valid():
		_cam_blend_tween.kill()
	var target_tf := compute_actor_camera_transform(actor)
	var dur := feel.camera_blend_duration_s if feel != null else 0.22
	_cam_blend_tween = host.create_tween()
	_cam_blend_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_cam_blend_tween.tween_property(inspect_cam, "global_transform", target_tf, dur)


func compute_actor_camera_transform(actor: VSPartActor) -> Transform3D:
	var pivot := actor.global_position + Vector3(0.0, orbit_pivot_y, 0.0)
	return _compute_orbit_transform(pivot)


func update_actor_camera(delta: float, actor: VSPartActor, inspect_cam: Camera3D) -> void:
	if actor == null or inspect_cam == null:
		return
	var pan_y := Input.get_axis(&"move_back", &"move_forward")
	if absf(pan_y) > 0.01:
		var max_h := actor.part_data.bounds_size.y if actor.part_data != null else 1.8
		orbit_pivot_y = clampf(orbit_pivot_y + pan_y * delta * 1.1, 0.12, maxf(0.25, max_h - 0.12))
	if _cam_blend_tween == null or not _cam_blend_tween.is_valid():
		var target_tf := compute_actor_camera_transform(actor)
		inspect_cam.global_transform = inspect_cam.global_transform.interpolate_with(target_tf, clampf(delta * 14.0, 0.0, 1.0))


func update_pivot_camera(delta: float, inspect_cam: Camera3D) -> void:
	if inspect_cam == null:
		return
	var pan_y := Input.get_axis(&"move_back", &"move_forward")
	if absf(pan_y) > 0.01:
		orbit_pivot_world.y = clampf(orbit_pivot_world.y + pan_y * delta * 0.9, 0.15, 2.1)
	var target_tf := _compute_orbit_transform(orbit_pivot_world)
	inspect_cam.global_transform = inspect_cam.global_transform.interpolate_with(target_tf, clampf(delta * 14.0, 0.0, 1.0))


func _compute_orbit_transform(pivot: Vector3) -> Transform3D:
	var horiz := cos(orbit_pitch) * orbit_distance
	var offset := Vector3(sin(orbit_yaw) * horiz, sin(orbit_pitch) * orbit_distance, cos(orbit_yaw) * horiz)
	var pos := pivot + offset
	var basis := Transform3D(Basis.IDENTITY, pos).looking_at(pivot, Vector3.UP).basis
	return Transform3D(basis, pos)


func reset() -> void:
	is_dragging = false
	if _cam_blend_tween != null and _cam_blend_tween.is_valid():
		_cam_blend_tween.kill()
	_cam_blend_tween = null
