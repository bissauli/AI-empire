class_name Sitting
extends CanvasLayer
## Using the computer: the chair rolls out and turns to the player, who sits down, rolls in and goes into the screen.
## Everything is a function of one clock, so getting up is the same film played backwards.

signal arrived ## The screen fills the view.
signal left ## The player is standing again where they were.

const TIME := 2.5
const BACKWARDS := 1.25 ## Getting up is a little quicker.
const OUT := 0.52 ## How far the chair rolls away from the desk, and how far from it one sits.
const SEATED_AT := 0.14
const EYES := 1.20 ## Height of the eyes of someone sitting.
const MOST_TURNED := 1.25 ## Radians the chair turns towards the player.
const FILL := 0.80 ## The screen is a little taller than the view at the end, so that its frame is not seen.

var at := 0.0 ## The clock, from 0 (standing) to TIME (in the screen).
var way := 0.0 ## 1 sitting down, -1 getting up, 0 still.
var _player: Player
var _garage: Garage
var _start: Transform3D ## Where the camera was, in the player and in the world.
var _start_world: Transform3D
var _turned := 0.0
var _shade := ColorRect.new()


func _ready() -> void:
	layer = 4
	_shade.color = Color.BLACK
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shade)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	set_process(false)


## Moving, or in the screen.
func busy() -> bool:
	return at > 0.0 or way != 0.0


func sit(player: Player, garage: Garage) -> void:
	if at <= 0.0:
		_player = player
		_garage = garage
		player.zoom(100.0)
		_start = player.camera.transform
		_start_world = player.camera.global_transform
		var to := _start_world.origin - garage.chair.global_position
		_turned = clampf(wrapf(atan2(-to.x, -to.z) - Garage.CHAIR_TURN, -PI, PI), -MOST_TURNED, MOST_TURNED)
		Sfx.play("slide_out", -14.0)
	_go(1.0)


func stand() -> void:
	if at <= 0.0:
		way = 0.0
		left.emit()
		return
	_go(-1.0)


## Straight to the end of the way it is going.
func skip() -> void:
	at = TIME if way > 0.0 else 0.0
	_step(0.0)


## Forgets everything, as when a new game replaces the garage.
func reset() -> void:
	if busy() and is_instance_valid(_player):
		_player.camera.transform = _start
	at = 0.0
	way = 0.0
	visible = false
	set_process(false)


func _go(p_way: float) -> void:
	way = p_way
	visible = true
	set_process(true)


func _process(delta: float) -> void:
	_step(minf(delta, 0.05)) # A slow frame must not eat the animation.


func _step(delta: float) -> void:
	var before := at
	at = clampf(at + delta * way * (1.0 if way > 0.0 else BACKWARDS), 0.0, TIME)
	for beat: Array in [[0.45, "step", -18.0], [0.85, "step", -18.0], [1.30, "wipe", -20.0], [1.75, "slide_in", -20.0]]:
		if (before < beat[0]) != (at < beat[0]) and delta > 0.0:
			Sfx.play(beat[1], beat[2])
	_pose()
	if way > 0.0 and at >= TIME:
		way = 0.0
		set_process(false)
		arrived.emit()
		visible = false # The computer has its own picture from here on.
	elif way < 0.0 and at <= 0.0:
		way = 0.0
		visible = false
		set_process(false)
		_player.camera.transform = _start
		left.emit()


static func _ease(from: float, to: float, t: float) -> float:
	return smoothstep(from, to, t)


func _pose() -> void:
	var camera := _player.camera
	var chair := _garage.chair
	var rolled := OUT * _ease(0.0, 0.5, at) - (OUT - SEATED_AT) * _ease(1.35, 1.8, at)
	var turned := _turned * _ease(0.0, 0.55, at) * (1.0 - _ease(0.85, 1.45, at))
	chair.position = Garage.CHAIR_AT - Vector3(rolled, 0, 0)
	chair.rotation.y = Garage.CHAIR_TURN + turned

	# Walk to the front of the chair, then down on it with a little bounce.
	var walk := _ease(0.12, 0.90, at)
	var down := _ease(0.80, 1.35, at)
	var by := chair.position - chair.basis.z * 0.38 + Vector3(0, Player.EYE - 0.02 * absf(sin(walk * TAU)), 0)
	var bounce := -0.045 * sin(PI * clampf((at - 1.25) / 0.30, 0.0, 1.0))
	var seated := chair.position + Vector3(0, EYES + bounce, 0)
	var screen := _garage.screen_at()
	var tall := Garage.SCREEN_HIGH * 0.5 / tan(deg_to_rad(camera.fov) * 0.5) * FILL
	var inside := screen + Vector3(-tall, 0, 0)
	var zoom := pow(clampf((at - 1.75) / (TIME - 1.75), 0.0, 1.0), 2.2)
	var eye := _start_world.origin.lerp(by, walk).lerp(seated, down).lerp(inside, zoom)

	# The eyes look at the chair first, and at the screen while sitting down.
	# Turned by angles, so that the horizon stays level.
	var forward := -_start_world.basis.z
	var look := _aim(Vector3.ZERO, forward)
	look = _between(look, _aim(_start_world.origin, chair.position + Vector3(0, 0.5, 0)), 0.75 * _ease(0.0, 0.45, at))
	look = _between(look, _aim(seated, screen), _ease(0.55, 1.30, at))
	look = _between(look, _aim(inside, screen), zoom)
	camera.global_transform = Transform3D(Basis.from_euler(Vector3(look.x, look.y, 0)), eye)
	_shade.color.a = _ease(TIME - 0.16, TIME, at)


## Pitch and yaw to look from one point at another.
static func _aim(from: Vector3, to: Vector3) -> Vector2:
	var d := to - from
	return Vector2(atan2(d.y, Vector2(d.x, d.z).length()), atan2(-d.x, -d.z))


static func _between(a: Vector2, b: Vector2, t: float) -> Vector2:
	return Vector2(lerpf(a.x, b.x, t), lerp_angle(a.y, b.y, t))
