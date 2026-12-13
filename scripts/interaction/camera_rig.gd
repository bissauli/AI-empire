class_name CameraRig
extends RefCounted

var head: Node3D = null
var room_camera: Camera3D = null
var inspect_camera: Camera3D = null
var raycast: RayCast3D = null
var hold_point: Marker3D = null
var cam_kick_offset: Vector3 = Vector3.ZERO

var _pitch: float = 0.0
var _sway_time: float = 0.0
var _hold_base_pos: Vector3 = Vector3(0.32, -0.24, -0.82)


func build(body: CharacterBody3D, feel: FeelConfig, ray_length: float = 4.0, hold_pos: Vector3 = Vector3(0.32, -0.24, -0.82)) -> void:
	_hold_base_pos = hold_pos
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.72
	col.shape = cap
	col.position = Vector3(0.0, 0.86, 0.0)
	body.add_child(col)

	head = Node3D.new()
	head.position = Vector3(0.0, 1.56, 0.0)
	body.add_child(head)

	room_camera = Camera3D.new()
	room_camera.fov = feel.room_fov_deg if feel != null else 72.0
	room_camera.near = 0.05
	room_camera.current = true
	head.add_child(room_camera)

	raycast = RayCast3D.new()
	raycast.target_position = Vector3(0.0, 0.0, -ray_length)
	raycast.enabled = true
	raycast.collision_mask = 4 | 2 | 1
	raycast.collide_with_areas = false
	raycast.collide_with_bodies = true
	raycast.add_exception(body)
	room_camera.add_child(raycast)

	hold_point = Marker3D.new()
	hold_point.position = _hold_base_pos
	room_camera.add_child(hold_point)

	inspect_camera = Camera3D.new()
	inspect_camera.fov = feel.inspect_fov_deg if feel != null else 52.0
	inspect_camera.near = 0.03
	inspect_camera.current = false
	body.add_child(inspect_camera)


func handle_room_mouse_look(event: InputEvent, body: CharacterBody3D, feel: FeelConfig) -> bool:
	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		var mm := event as InputEventMouseMotion
		var sens := feel.room_mouse_sensitivity if feel != null else 0.0022
		body.rotate_y(-mm.relative.x * sens)
		_pitch = clampf(_pitch - mm.relative.y * sens, deg_to_rad(-82.0), deg_to_rad(82.0))
		if head != null:
			head.rotation.x = _pitch
		return true

	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		if (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT and Input.get_mouse_mode() != Input.MOUSE_MODE_CAPTURED:
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
			return true
	return false


func trigger_kick(feel: FeelConfig, strength_scale: float = 1.0, vertical_dir: float = -1.0) -> void:
	if feel == null or not feel.camera_feedback_enabled:
		return
	var k := feel.camera_kick_strength * strength_scale
	cam_kick_offset = Vector3(0.0, vertical_dir * k, k * 0.4)


func update_feedback(delta: float, is_holding_visible: bool, is_inspecting: bool, body_speed: float) -> void:
	cam_kick_offset = cam_kick_offset.lerp(Vector3.ZERO, clampf(delta * 18.0, 0.0, 1.0))
	if room_camera != null:
		room_camera.position = cam_kick_offset
	if hold_point != null:
		if is_holding_visible and not is_inspecting:
			_sway_time += delta * (6.0 if body_speed > 0.3 else 1.8)
			var amp := 0.008 if body_speed > 0.3 else 0.0025
			hold_point.position = Vector3(
				_hold_base_pos.x + cos(_sway_time * 0.5) * amp * 0.5,
				_hold_base_pos.y + sin(_sway_time) * amp,
				_hold_base_pos.z
			)
		else:
			hold_point.position = _hold_base_pos


func set_inspect_active(active: bool, copy_room_tf: bool = false) -> void:
	if active:
		if copy_room_tf and inspect_camera != null and room_camera != null:
			inspect_camera.global_transform = room_camera.global_transform
		if room_camera != null:
			room_camera.current = false
		if inspect_camera != null:
			inspect_camera.current = true
	else:
		if inspect_camera != null:
			inspect_camera.current = false
		if room_camera != null:
			room_camera.current = true


func sync_mouse_mode(is_inspecting: bool, overlay_open: bool) -> void:
	if overlay_open or is_inspecting:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	elif not OS.has_feature("web"):
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
