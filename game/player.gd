class_name Player
extends CharacterBody3D
## First-person walking, looking, and aiming at hotspots.

const SPEED := 3.2
const SPRINT := 5.0
const EYE := 1.55
const REACH := 2.6

var sensitivity := 1.0
var enabled := true
var camera := Camera3D.new()
var ray := RayCast3D.new()
var hand := Node3D.new()


func _ready() -> void:
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.28
	capsule.height = 1.7
	shape.shape = capsule
	shape.position.y = 0.85
	add_child(shape)
	camera.position.y = EYE
	camera.fov = 72.0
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


## Turns the body and camera toward a world point.
func look_toward(point: Vector3) -> void:
	var delta := point - (global_position + Vector3(0, EYE, 0))
	rotation.y = atan2(-delta.x, -delta.z)
	camera.rotation.x = atan2(delta.y, Vector2(delta.x, delta.z).length())


func _unhandled_input(event: InputEvent) -> void:
	if not enabled or not event is InputEventMouseMotion or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	var motion := event as InputEventMouseMotion
	rotate_y(-motion.relative.x * 0.0022 * sensitivity)
	camera.rotation.x = clampf(camera.rotation.x - motion.relative.y * 0.0022 * sensitivity, -1.43, 1.43)


func _physics_process(delta: float) -> void:
	var input := Vector2.ZERO
	if enabled:
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := transform.basis * Vector3(input.x, 0, input.y)
	var target := direction * (SPRINT if Input.is_action_pressed("sprint") else SPEED)
	velocity.x = move_toward(velocity.x, target.x, 25.0 * delta)
	velocity.z = move_toward(velocity.z, target.z, 25.0 * delta)
	velocity.y = 0.0 if is_on_floor() else velocity.y - 9.8 * delta
	move_and_slide()
