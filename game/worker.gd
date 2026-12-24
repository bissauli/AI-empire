class_name Worker
extends Node3D
## One of the crew in the garage: she waits at her place, walks to what needs her and works on it.
## What has to be done comes from GameSim.crew.job(); she only shows it.

const SPEED := 1.25
const GREET := 2.6 ## Metres at which she notices the player.

signal talked(role: String)

var role := ""
var home := Vector3.ZERO
var facing := Vector3.ZERO ## What she looks towards at home.
var spot: Hotspot
var speaking := 0.0 ## Seconds left of moving her mouth.
var _garage: Garage
var _figure := Figure.new()
var _goal := Vector3.ZERO
var _aim := Vector3.ZERO ## What she faces once there.
var _busy := false
var _greeted := false
var _wave := 0.0


func setup(p_role: String, p_garage: Garage, p_home: Vector3, p_facing: Vector3) -> void:
	role = p_role
	_garage = p_garage
	home = p_home
	facing = p_facing
	add_child(_figure)
	_figure.setup(role)
	spot = Hotspot.make(Vector3(0.42, 1.65, 0.42), _describe, _use)
	spot.position.y = 0.83
	add_child(spot)
	position = home
	_goal = home
	_aim = facing
	_face(facing - home)


func hired() -> bool:
	return role in _garage.sim.crew.hired


## `at`: where to stand. `toward`: what to work on. INF goes back home.
func send(at: Vector3, toward: Vector3) -> void:
	_busy = at != Vector3.INF
	_goal = at if _busy else home
	_aim = toward if _busy else facing


func at_work() -> bool:
	return _busy and _flat(_goal - position).length() < 0.12


func cheer(seconds: float = 2.0) -> void:
	_wave = seconds


func _process(delta: float) -> void:
	speaking -= delta
	_wave -= delta
	var way := _flat(_goal - position)
	var camera := get_viewport().get_camera_3d()
	var eye := camera.global_position if camera != null else position + Vector3.FORWARD
	var near := _flat(eye - position)
	_figure.visible = near.length() > 0.34 # Never the inside of her head.
	if way.length() > 0.08:
		var step := way.normalized()
		# Walks around the player instead of through them.
		if near.length() < 0.75 and near.dot(step) > 0.0:
			step = (step - near.normalized() * 0.9 + near.normalized().cross(Vector3.UP) * 0.8).normalized()
		_figure.pace = move_toward(_figure.pace, SPEED, delta * 4.0)
		position += step * minf(_figure.pace * delta, way.length())
		_face(step, delta)
	else:
		_figure.pace = move_toward(_figure.pace, 0.0, delta * 5.0)
		var look_at_player := not _busy and near.length() < GREET
		_face(near if look_at_player else _flat(_aim - position), delta)
	_figure.work = 1.0 if at_work() else 0.0
	_figure.talking = speaking > 0.0
	if near.length() > GREET + 1.0:
		_greeted = false
	elif near.length() < GREET and not _greeted and not _busy:
		_greeted = true
		_wave = 1.6
	_figure.wave = 1.0 if _wave > 0.0 and not _busy else 0.0
	_figure.mood = "sad" if _garage.sim.broke and hired() else "smile" if _wave > 0.0 or speaking > 0.0 else ""
	var target := to_local(eye if near.length() < 3.5 and not at_work() else _aim + Vector3(0, 0.9, 0)) - Vector3(0, 1.47, 0)
	_figure.look = Vector2(atan2(-target.x, -target.z), atan2(target.y, Vector2(target.x, target.z).length())) if _flat(target).length() > 0.05 else Vector2.ZERO


func _face(way: Vector3, delta: float = 10.0) -> void:
	if way.length() > 0.02:
		rotation.y = lerp_angle(rotation.y, atan2(-way.x, -way.z), 1.0 - exp(-7.0 * delta))


static func _flat(way: Vector3) -> Vector3:
	return Vector3(way.x, 0, way.z)


func _describe() -> String:
	var sim := _garage.sim
	if sim.held != "" or not visible or _busy:
		return ""
	var who: Dictionary = Crew.ROLES[role]
	if hired():
		return Lang.t("Talk to %s", [who.name])
	return Lang.t("Hire %s, %s: $%d now, $%d/min", [who.name, Lang.t(who.title).to_lower(), int(who.fee), int(who.wage)])


func _use() -> String:
	if hired():
		talked.emit(role)
		return ""
	return _garage.sim.hire(role)
