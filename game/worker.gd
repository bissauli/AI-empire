class_name Worker
extends Node3D
## One of the crew in the garage: she waits at her place, walks to what needs her and works on it.
## What has to be done comes from GameSim.crew.job(); she only shows it.

const SPEED := 1.25
const HASTE := 1.7 ## Metres per second to catch up with the others on moving day.
const TURN := 6.0 ## Radians per second at most.
const ROOM := 0.95 ## Metres from which she starts going round somebody.
const CHATTY := ["tablet", "write", "measure"] ## Work she can talk over; anywhere else she would block the player's aim.
const GREET := 2.6 ## Metres at which she notices the player.
const SEES := 1.95 ## Radians to each side where she can still look at somebody without turning round.

signal talked(role: String)
signal scolded(role: String)
signal interviewed(role: String)

var role := ""
var home := Vector3.ZERO
var facing := Vector3.ZERO ## What she looks towards at home.
var spot: Hotspot
var speaking := 0.0 ## Seconds left of moving her mouth.
var feeling := "" ## The face she keeps during an interview, or "".
var visiting := false ## She comes or goes, or waits on the stool: she has no place here yet.
var led := false ## Moving day: MovingView says where she is at each moment.
var pushing := false ## She has a trolley in her hands.
var hasty := false
var _garage: Garage
var _figure := Figure.new()
var _goal := Vector3.ZERO
var _aim := Vector3.ZERO ## What she faces once there.
var _via: Array[Vector3] = [] ## Points on the way there, through the doors.
var _led_task := ""
var _busy := false
var _greeted := false
var _wave := 0.0
var _shame := 0.0 ## Seconds left of being sorry.
var _joy := 0.0 ## Seconds left of being really happy.
var _sees := false ## Whether the player is in front of her or beside her.
var _eye := Vector3.INF ## Where the player was, to know how fast they come.
var _task := ""
var _spin := 0.0
var _point := Vector3.INF ## What her hands work on.
var _cargo: Node3D
var _cargo_id := ""
var _open := true ## Whether she can be spoken to right now.


func setup(p_role: String, p_garage: Garage, p_home: Vector3, p_facing: Vector3) -> void:
	role = p_role
	_garage = p_garage
	home = p_home
	facing = p_facing
	add_child(_figure)
	_figure.setup(role)
	spot = Hotspot.make(Vector3(0.42, 1.65, 0.42), _describe, _use)
	spot.position.y = 0.83
	spot.other = _scold
	spot.title = func() -> String: return str(Crew.ROLES.get(role, {}).get("name", "Hiyori")) # The courier is not staff.
	add_child(spot)
	position = home
	_goal = home
	_aim = facing
	_face(facing - home)


func hired() -> bool:
	return role in _garage.sim.crew.hired


## `at`: where to stand. `toward`: what to look at. INF goes back home. `task`: what her hands do there, at `point`.
func send(at: Vector3, toward: Vector3, task: String = "", point: Vector3 = Vector3.INF) -> void:
	_busy = at != Vector3.INF
	led = false
	var goal := at if _busy else home
	if goal != _goal:
		_goal = goal
		_via.clear()
		if not visiting:
			_via = CrewView.way(position, goal, Places.hall(_garage.sim.home))
	_aim = toward if _busy else facing
	_task = task
	_point = point


## Moving day: she is at `at` going towards `way`, as the simulation says, and her feet go as fast as she does.
func follow(at: Vector3, way: Vector3, task: String, delta: float) -> void:
	led = true
	_busy = true
	_led_task = task
	_via.clear()
	_goal = at
	_aim = at + way * 2.0
	var was := position
	position = position.move_toward(at, 2.4 * delta)
	_figure.pace = position.distance_to(was) / delta if delta > 0.0 else 0.0
	_face(way, delta)


## How far she still has to turn to look towards `way`, in radians.
func off_course(way: Vector3) -> float:
	return absf(angle_difference(rotation.y, atan2(-way.x, -way.z)))


func figure() -> Figure:
	return _figure


## On the stool behind her, or up again. She does not walk until she is up.
func sit(down: bool) -> void:
	_figure.sitting = down


func seated() -> bool:
	return _figure.sitting and _figure.sat >= 1.0


## The part in her hands, or "" for none.
func carry(id: String) -> void:
	if id == _cargo_id:
		return
	_cargo_id = id
	if _cargo != null:
		_cargo.queue_free()
		_cargo = null
	if id == "":
		return
	_cargo = Node3D.new()
	add_child(_cargo)
	var node := Build3D.sharpen(Build3D.part(_cargo, id))
	var box := Build3D.bounds(_cargo)
	node.scale = Vector3.ONE * Build3D.grown(id, box.get_longest_axis_size(), 0.55)
	box = Build3D.bounds(_cargo)
	if box.size.z > box.size.x:
		node.rotation.y = PI * 0.5
		box = Build3D.bounds(_cargo)
	node.position -= box.get_center()
	_figure.cargo = box.size


## Metres between her hands and the tool, while she works.
func grip_error() -> float:
	return _figure.held_error


## Whether she can be spoken to: at home, or at work that leaves her free to talk.
func spare() -> bool:
	if visiting:
		return seated()
	return not _busy or (_task in CHATTY and at_work())


func at_work() -> bool:
	return _busy and _via.is_empty() and _flat(_goal - position).length() < 0.12


## Good news: she wags. With `hello` she also waves.
func cheer(seconds: float = 2.0, hello: bool = false) -> void:
	_joy = maxf(_joy, seconds)
	if hello:
		_wave = seconds


func startle(seconds: float = 1.3) -> void:
	_figure.startle(seconds)


func _process(delta: float) -> void:
	speaking -= delta
	if _open != spare():
		_open = not _open
		spot.refresh()
	_shame -= delta
	_wave -= delta
	_joy -= delta
	while not _via.is_empty() and _flat(_via[0] - position).length() < 0.25:
		_via.pop_front()
	var way := _flat((_goal if _via.is_empty() else _via[0]) - position)
	var camera := get_viewport().get_camera_3d()
	var eye := camera.global_position if camera != null else position + Vector3.FORWARD
	var near := _flat(eye - position)
	_figure.visible = near.length() > 0.34 # Never the inside of her head.
	if led:
		pass
	elif _figure.sat > 0.0:
		_figure.pace = move_toward(_figure.pace, 0.0, delta * 5.0)
	elif way.length() > 0.08:
		var step := way.normalized()
		# Walks around the player instead of through them.
		if near.length() < 0.75 and near.dot(step) > 0.0:
			step = (step - near.normalized() * 0.9 + near.normalized().cross(Vector3.UP) * 0.8).normalized()
		elif way.length() > 0.45:
			step = _around_others(step)
		# Turns first and walks after, so that she never goes sideways.
		var ahead := maxf(0.0, (-global_basis.z).dot(step))
		_figure.pace = move_toward(_figure.pace, (HASTE if hasty else SPEED) * smoothstep(0.3, 0.9, ahead), delta * 4.0)
		position += step * minf(_figure.pace * delta, way.length())
		_face(step, delta)
	else:
		_figure.pace = move_toward(_figure.pace, 0.0, delta * 5.0)
		_face(_flat(_aim - position), delta) # Only head and eyes follow the player, who may walk round her.
	_figure.task = _led_task if led else "push" if pushing else _task if at_work() else "carry" if _cargo != null else ""
	_figure.focus = _point if at_work() and not led else Vector3.INF
	_figure.talking = speaking > 0.0
	var aside := absf(to_local(Vector3(eye.x, position.y, eye.z)).signed_angle_to(Vector3.FORWARD, Vector3.UP))
	_sees = near.length() < 3.5 and aside < SEES + (0.15 if _sees else 0.0)
	# Somebody running up from behind gives her a fright.
	var rush := (near.length() - _flat(_eye - position).length()) / delta if _eye != Vector3.INF and delta > 0.0 else 0.0
	_eye = eye
	if near.length() > GREET + 1.0:
		_greeted = false
	elif near.length() < 1.1 and not _greeted and not _sees and rush < -2.6 and rush > -9.0:
		_greeted = true
		startle()
	elif near.length() < GREET and not _greeted and not _busy and _sees:
		_greeted = true
		_wave = 1.6
	_figure.wave = 1.0 if _wave > 0.0 and not _busy else 0.0
	_figure.mood = "scolded" if _shame > 0.0 else "sad" if _garage.sim.broke and hired() else "happy" if _wave > 0.0 or _joy > 0.0 else "smile" if speaking > 0.0 else ""
	if feeling != "":
		_figure.mood = feeling
	var target := to_local(eye if _sees and not at_work() and (not led or _led_task == "") else _aim + Vector3(0, 0.9, 0)) - _figure.eyes()
	if _cargo != null:
		_cargo.position = _figure.cargo_at
	_figure.look = Vector2(atan2(-target.x, -target.z), atan2(target.y, Vector2(target.x, target.z).length())) if _flat(target).length() > 0.05 else Vector2.ZERO


## Passes the others on one side instead of walking through them.
func _around_others(step: Vector3) -> Vector3:
	var turned := step
	for other: Node in get_parent().get_children():
		if other == self or not other is Worker:
			continue
		var gap := _flat((other as Worker).position - position)
		if gap.length() > 0.01 and gap.length() < ROOM and gap.dot(step) > 0.0:
			var push := smoothstep(ROOM, ROOM * 0.55, gap.length())
			var aside := gap.normalized().cross(Vector3.UP)
			if aside.dot(-position) < 0.0: # The furniture is along the walls: the free side is the middle of the room.
				aside = -aside
			turned += (aside * 1.3 - gap.normalized() * 0.9) * push
	var crew := get_parent() as CrewView
	if crew != null and crew.table_out() and not visiting:
		var gap := _flat(CrewView.TABLE_AT - position)
		if gap.length() < CrewView.TABLE_ROOM and gap.dot(step) > 0.0 and _flat(_goal - CrewView.TABLE_AT).length() > CrewView.TABLE_ROOM * 0.8:
			var aside := gap.normalized().cross(Vector3.UP)
			if aside.dot(step) < 0.0:
				aside = -aside
			turned += (aside * 1.4 - gap.normalized() * 1.1) * smoothstep(CrewView.TABLE_ROOM, CrewView.TABLE_ROOM * 0.75, gap.length())
	return turned.normalized() if turned.length() > 0.05 else step


## Turns towards `way`, gathering speed and slowing down as a body does. Without `delta`, at once.
func _face(way: Vector3, delta: float = 0.0) -> void:
	if way.length() <= 0.02:
		_spin = 0.0
		return
	var goal := atan2(-way.x, -way.z)
	if delta <= 0.0:
		rotation.y = goal
		return
	var left := angle_difference(rotation.y, goal)
	_spin = move_toward(_spin, clampf(left * 7.0, -TURN, TURN), TURN * 8.0 * delta)
	rotation.y += clampf(_spin * delta, -absf(left), absf(left))


static func _flat(way: Vector3) -> Vector3:
	return Vector3(way.x, 0, way.z)


func _describe() -> String:
	var sim := _garage.sim
	if sim.held != "" or not visible or not spare():
		return ""
	var who: Dictionary = Crew.ROLES[role]
	if hired():
		return Lang.t("Talk to %s  ·  right click or R: scold her", [who.name])
	return Lang.t("Sit down with %s for the interview", [who.name]) if visiting and sim.hiring.visitor == role else ""


func _use() -> String:
	if hired():
		cheer(2.5)
		talked.emit(role)
		return ""
	interviewed.emit(role)
	return ""


## Nothing changes in the game: it startles her, then her ears go down, she hides her tail and says she is sorry.
func _scold() -> String:
	if hired():
		_shame = 4.5
		_wave = 0.0
		_joy = 0.0
		scolded.emit(role)
	return ""
