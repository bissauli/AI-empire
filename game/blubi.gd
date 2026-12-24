class_name Blubi
extends Node3D
## The tiny whale girl who follows the player. What she does and says comes from GameSim.mascot;
## this only makes her fly, look and pull faces.

const MODEL := "res://assets/characters/blubi/blubi.glb"
const FACE := "res://assets/characters/blubi/blubi_face.webp"
## Cells of the face picture.
const FACES := {"idle": 0, "shut": 1, "talk": 2, "dizzy": 3, "smug": 4, "wow": 5, "sad": 6, "star": 7}
const SIZE := 1.15
const BED := Vector3(2.72, Garage.BENCH_TOP + 0.02, -1.35) ## Where she naps when silenced: the end of the desk.
const ERRAND := 3.2 ## Seconds she stays where she has something to do.

signal asked

var garage: Garage
var player: Player
var mood := "idle"
var talking := false
var spot: Hotspot
var _model: Node3D
var _parts := {}
var _face: ShaderMaterial
var _time := 0.0
var _mood_left := 0.0
var _errand := Vector3.INF
var _errand_left := 0.0
var _peek := 0.0 ## Seconds left of getting in the way.
var _next_peek := 25.0
var _velocity := Vector3.ZERO


func setup(p_garage: Garage, p_player: Player) -> void:
	garage = p_garage
	player = p_player
	_model = (load(MODEL) as PackedScene).instantiate()
	_model.scale = Vector3.ONE * SIZE
	add_child(_model)
	_face = Toon.make(load(FACE), Color.WHITE, true, 0.0)
	for mesh: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		_parts[String(mesh.name)] = mesh
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in mesh.mesh.get_surface_count():
			var source := mesh.mesh.surface_get_material(i) as BaseMaterial3D
			mesh.set_surface_override_material(i, _face if source.resource_name.ends_with("face") else Toon.make(null, source.albedo_color, mesh.name == "Head", 0.0007))
	spot = Hotspot.make(Vector3(0.24, 0.3, 0.26),
		func() -> String:
			if garage.sim.held != "" or _errand_left > 0.0:
				return ""
			return Lang.t("Wake Blubi up") if garage.sim.mascot.quiet else Lang.t("Ask Blubi what to do"),
		func() -> String:
			asked.emit()
			return "")
	spot.position.y = 0.19 * SIZE
	add_child(spot)
	position = Vector3(0.7, 1.2, -1.2)
	refresh()


func refresh() -> void:
	for i in 4:
		(_parts["Stage%d" % i] as Node3D).visible = garage.sim.mascot.stage == i
	spot.refresh()


## Pulls a face for a while.
func feel(p_mood: String, seconds: float = 3.0) -> void:
	mood = p_mood
	_mood_left = seconds


## Flies somewhere, stays a moment and comes back.
func go(to: Vector3) -> void:
	_errand = to
	_errand_left = ERRAND


func _physics_process(delta: float) -> void:
	_time += delta
	_mood_left -= delta
	if _mood_left <= 0.0:
		mood = "idle"
	var asleep := garage.sim.mascot.quiet
	_fly(delta, asleep)
	_look(asleep)


func _fly(delta: float, asleep: bool) -> void:
	var stage := garage.sim.mascot.stage
	var head := player.camera.global_position
	var ahead := -player.camera.global_basis.z
	ahead.y = 0.0
	ahead = ahead.normalized()
	var right := player.camera.global_basis.x
	var want := head + ahead * 1.15 + right * 0.78 + Vector3(0, -0.42, 0)
	_errand_left -= delta
	_peek -= delta
	_next_peek -= delta
	if stage == 0 and _next_peek <= 0.0 and not asleep and player.enabled:
		# A pest cannot stay out of the way for long.
		_next_peek = randf_range(28.0, 50.0)
		_peek = 1.8
		feel(["smug", "dizzy", "wow"].pick_random(), 2.2)
	if asleep:
		want = BED
	elif _errand_left > 0.0:
		want = _errand
	elif _peek > 0.0:
		want = head + ahead * 0.85 + right * 0.16 + Vector3(0, -0.24, 0)
	want.x = clampf(want.x, -3.2, 3.2)
	want.z = clampf(want.z, -2.65, 2.7)
	want.y = clampf(want.y, 0.05 if _errand_left > 0.0 else 0.75, 2.2)
	if not asleep:
		want.y += sin(_time * 2.1) * 0.03
	_velocity = _velocity.lerp((want - global_position) * (3.4 if _errand_left > 0.0 else 2.6), 1.0 - exp(-5.0 * delta))
	global_position += _velocity.limit_length(5.0) * delta
	spot.collision_layer = Hotspot.LAYER if _errand_left <= 0.0 and garage.sim.held == "" and not _covers_something() else 0

	var gaze := (global_position + _velocity if _errand_left > 0.0 and _velocity.length() > 0.4 else head) - global_position
	if asleep:
		gaze = Vector3(-1, 0, 0.3)
	var yaw := atan2(-gaze.x, -gaze.z)
	rotation.y = lerp_angle(rotation.y, yaw, 1.0 - exp(-6.0 * delta))
	var level := Vector2(gaze.x, gaze.z).length()
	var tilt := clampf(atan2(gaze.y, maxf(level, 0.1)), -0.4, 0.5) if not asleep else -0.25
	_model.rotation.x = lerpf(_model.rotation.x, tilt * 0.7, 1.0 - exp(-6.0 * delta))
	_model.rotation.z = -_velocity.dot(global_basis.x) * 0.12 + (0.09 * sin(_time * 1.3) if not asleep else 0.0) + (sin(_time * 14.0) * 0.12 if mood == "dizzy" else 0.0)


## She never blocks the player's hand: with something to use behind her, the aim goes through her.
func _covers_something() -> bool:
	var ray := player.ray
	var query := PhysicsRayQueryParameters3D.create(ray.global_position, ray.to_global(ray.target_position), ray.collision_mask, [spot.get_rid()])
	query.collide_with_areas = true
	return get_world_3d().direct_space_state.intersect_ray(query).get("collider") is Hotspot


func _look(asleep: bool) -> void:
	var speed := 2.0 if asleep else 7.0 + _velocity.length() * 5.0
	var flap := sin(_time * speed) * (0.1 if asleep else 0.42)
	(_parts["Fin_L"] as Node3D).rotation.z = -flap
	(_parts["Fin_R"] as Node3D).rotation.z = flap
	(_parts["Tail"] as Node3D).rotation.x = sin(_time * speed * 0.6) * (0.05 if asleep else 0.3)
	var hands := -1.2 + sin(_time * 10.0) * 0.4 if talking or mood in ["star", "wow"] else sin(_time * 2.4) * 0.12
	(_parts["Hand_L"] as Node3D).rotation.z = -hands
	(_parts["Hand_R"] as Node3D).rotation.z = hands
	(_parts["Foot_L"] as Node3D).rotation.x = sin(_time * 3.1) * 0.3
	(_parts["Foot_R"] as Node3D).rotation.x = -sin(_time * 3.1) * 0.3
	var cell: int = FACES[mood]
	if asleep or (mood == "idle" and fmod(_time, 3.7) < 0.13):
		cell = FACES.shut
	elif talking and fmod(_time, 0.24) < 0.12:
		cell = FACES.talk
	_face.set_shader_parameter("cell", Vector2(cell % 4 * 0.25, cell / 4 * 0.5))
