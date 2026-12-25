class_name Player
extends CharacterBody3D
## First-person walking, looking, and aiming at hotspots.

const SPEED := 3.2
const SPRINT := 5.0
const EYE := 1.55
const REACH := 3.2
const EDGE := 0.84 ## In free look, the view turns while the cursor is past this share of the half screen.
const EDGE_TURN := 1.7 ## Radians per second at the very edge.
const FOV := 72.0
const MIN_ASPECT := 1.6 ## In narrower windows the view widens, so the sides of the bench stay visible.
const FOV_CLOSE := 24.0 ## Fully zoomed: a CPU fills the crosshair area.

var sensitivity := 1.0
var haste := 1.0 ## Coffee makes one walk faster.
var zoom_speed := 1.0 ## How far each notch of the wheel zooms.
var enabled := true
var free_look := false ## Mouse capture is unavailable: aim with the cursor, drag to look.
var dragged := 0.0 ## Pixels moved since the button went down in free look.
var camera := Camera3D.new()
var ray := RayCast3D.new()
var hand := Node3D.new()
var _fov := FOV
var _eased_fov := FOV
var _cursor := Vector2.ZERO
var _cursor_inside := true
var _stride := 0.0


func _ready() -> void:
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.28
	capsule.height = 1.7
	shape.shape = capsule
	shape.position.y = 0.85
	add_child(shape)
	camera.position.y = EYE
	camera.fov = FOV
	camera.near = 0.05
	add_child(camera)
	ray.target_position = Vector3(0, 0, -REACH)
	ray.collision_mask = 1 | Hotspot.LAYER
	ray.collide_with_areas = true
	camera.add_child(ray)
	hand.position = Vector3(0.26, -0.2, -0.55)
	camera.add_child(hand)


func aimed() -> Hotspot:
	return ray.get_collider() as Hotspot if ray.is_colliding() else null


## What is under the aim right now, not at the last physics step: a click can arrive with a new cursor position.
func aimed_now() -> Hotspot:
	_point_ray()
	ray.force_raycast_update()
	return aimed()


func _point_ray() -> void:
	ray.target_position = camera.global_basis.inverse() * camera.project_ray_normal(aim_point()) * REACH if free_look else Vector3(0, 0, -REACH)


## Free look also turns when the cursor is held at the left or right edge.
func _turn_at_edge(delta: float) -> void:
	if not free_look or not enabled or not _cursor_inside:
		return
	var off := _cursor.x / get_viewport().get_visible_rect().size.x * 2.0 - 1.0
	rotate_y(-signf(off) * smoothstep(EDGE, 1.0, absf(off)) * EDGE_TURN * delta)


## Where the player is aiming on screen.
func aim_point() -> Vector2:
	return _cursor if free_look else get_viewport().get_visible_rect().size * 0.5


## Turns the body and camera toward a world point.
func look_toward(point: Vector3) -> void:
	var delta := point - (global_position + Vector3(0, EYE, 0))
	rotation.y = atan2(-delta.x, -delta.z)
	camera.rotation.x = atan2(delta.y, Vector2(delta.x, delta.z).length())


## One wheel notch in (-1) or out (+1).
func zoom(direction: float) -> void:
	_fov = clampf(_fov + direction * 12.0 * zoom_speed, FOV_CLOSE, FOV)


func _process(delta: float) -> void:
	_eased_fov = lerpf(_eased_fov, _fov, 1.0 - exp(-14.0 * delta))
	var view := get_viewport().get_visible_rect().size
	var widen := maxf(MIN_ASPECT * view.y / maxf(view.x, 1.0), 1.0)
	camera.fov = clampf(rad_to_deg(2.0 * atan(tan(deg_to_rad(_eased_fov) * 0.5) * widen)), 1.0, 110.0)
	# Keep the held part out of the narrowed view.
	hand.visible = _eased_fov > 50.0


func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		_cursor = event.position
		_cursor_inside = true


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_MOUSE_EXIT:
		_cursor_inside = false


func _unhandled_input(event: InputEvent) -> void:
	if not enabled or (Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not free_look):
		return
	if event.is_action_pressed("zoom_in"):
		zoom(-1.0)
	elif event.is_action_pressed("zoom_out"):
		zoom(1.0)
	if not event is InputEventMouseMotion:
		return
	var motion := event as InputEventMouseMotion
	if free_look:
		if not motion.button_mask & MOUSE_BUTTON_MASK_LEFT:
			return
		dragged += motion.relative.length()
	# Slower while zoomed, so aiming feels the same on screen.
	var turn := (-0.0022 if free_look else 0.0022) * sensitivity * _eased_fov / FOV
	rotate_y(-motion.relative.x * turn)
	camera.rotation.x = clampf(camera.rotation.x - motion.relative.y * turn, -1.43, 1.43)


func _physics_process(delta: float) -> void:
	_point_ray()
	_turn_at_edge(delta)
	var input := Vector2.ZERO
	if enabled:
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := transform.basis * Vector3(input.x, 0, input.y)
	var target := direction * (SPRINT if Input.is_action_pressed("sprint") else SPEED) * haste
	velocity.x = move_toward(velocity.x, target.x, 25.0 * delta)
	velocity.z = move_toward(velocity.z, target.z, 25.0 * delta)
	velocity.y = 0.0 if is_on_floor() else velocity.y - 9.8 * delta
	move_and_slide()
	_stride += Vector2(velocity.x, velocity.z).length() * delta if is_on_floor() else 0.0
	if _stride > 1.5:
		_stride = 0.0
		Sfx.play("step", -20.0)
