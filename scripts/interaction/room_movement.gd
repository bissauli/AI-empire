class_name RoomMovement
extends RefCounted

const WALK_SPEED := 4.4
const SPRINT_SPEED := 7.0
const GRAVITY := 14.0


func step(body: CharacterBody3D, delta: float, frozen: bool) -> void:
	if body == null:
		return
	if frozen:
		body.velocity = Vector3.ZERO
		body.move_and_slide()
		return
	if not body.is_on_floor():
		body.velocity.y -= GRAVITY * delta
	var input_dir := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	var forward := -body.global_transform.basis.z
	var right := body.global_transform.basis.x
	var move_dir := (right * input_dir.x - forward * input_dir.y).normalized()
	var speed := SPRINT_SPEED if Input.is_action_pressed(&"sprint") else WALK_SPEED
	if move_dir != Vector3.ZERO:
		body.velocity.x = move_dir.x * speed
		body.velocity.z = move_dir.z * speed
	else:
		body.velocity.x = lerpf(body.velocity.x, 0.0, 12.0 * delta)
		body.velocity.z = lerpf(body.velocity.z, 0.0, 12.0 * delta)
	body.move_and_slide()
