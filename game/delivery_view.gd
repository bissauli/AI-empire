class_name DeliveryView
extends Node3D
## The courier's visit: the truck pulls up outside the garage door, she brings the box in, waits for the
## signature, waves and leaves. What is delivered is decided by GameSim.delivery.

enum {AWAY, DRIVING_IN, WALKING_IN, WAITING, THANKING, WALKING_OUT, DRIVING_OFF}

const PARKED := Vector3(0.45, 0.0, 5.5)
const ARCH_IN := 16.0 ## Inside the arch where the street begins and in the tunnel where it ends, in the town's space.
const ARCH_OUT := -41.5
const FAST := 9.0 ## Metres per second along the street.
const BRAKE := 4.0
const PATH: Array[Vector3] = [Vector3(-0.35, 0, 4.35), Vector3(0.0, 0, 3.2), Vector3(0.35, 0, 2.15)]
const SPEED := 1.2
const THANKS := 2.6

var state := AWAY
var spot: Hotspot ## The signature; off unless she is waiting.
var _garage: Garage
var _truck := Node3D.new()
var _body := CollisionShape3D.new() ## The van is solid while it is parked.
var _wheels: Array[Node3D] = []
var _courier: Node3D ## Holds the figure; loaded on the first delivery.
var _figure: Figure
var _box := Node3D.new()
var _ink: Node3D
var _leg := 0
var _time := 0.0


func setup(garage: Garage) -> void:
	_garage = garage
	_garage.traffic.append(_truck)
	_build_truck()
	add_child(_truck)
	_truck.visible = false
	var solid := StaticBody3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.3, 2.0, 1.4)
	_body.shape = box
	_body.position.y = 1.0
	_body.disabled = true
	solid.add_child(_body)
	_truck.add_child(solid)
	spot = Hotspot.make(Vector3(0.6, 0.7, 0.6), _describe, _use)
	spot.title = func() -> String: return "Hiyori"
	spot.position = PATH[-1] + Vector3(0, 1.1, -0.2)
	add_child(spot)
	spot.refresh()


## The door goes up for her, whatever the player's own setting.
func door_needed() -> bool:
	return state in [WALKING_IN, WAITING, THANKING, WALKING_OUT]


func _describe() -> String:
	if state != WAITING:
		return ""
	return Lang.t("Sign for the delivery (%d items)", [_garage.sim.delivery.orders.size()])


func _use() -> String:
	var reason := _garage.sim.delivery.sign_for(_garage.sim)
	if reason != "":
		return reason
	_ink.visible = true
	if _garage.sim.delivery.boxed and not "assembler" in _garage.sim.crew.hired:
		# The boxes are already on the floor: hers leaves her arms once signed.
		var fade := _box.create_tween()
		fade.tween_interval(0.8)
		fade.tween_callback(_box.hide)
	_box.reparent(self)
	_box.position = PATH[-1] + Vector3(-0.55, 0.16, -0.1)
	_figure.task = ""
	_say(Lang.t("Thank you! See you next time."))
	_go(THANKING)
	return ""


func _go(to: int) -> void:
	state = to
	_time = 0.0
	spot.refresh()
	_garage.update_door()


func _process(delta: float) -> void:
	_time += delta
	var sim := _garage.sim
	if sim.moving.stage in ["loading", "ready", "unloading"] and state != AWAY: # She already came back with the big one.
		vanish()
	_body.disabled = not (state in [WALKING_IN, WAITING, THANKING, WALKING_OUT] and (not _body.disabled or _clear_of_player()))
	match state:
		AWAY:
			if sim.delivery.arrived() and not sim.moving.busy() and not (_garage.moving != null and _garage.moving.call("in_street")):
				_truck.visible = true
				_go(DRIVING_IN)
		DRIVING_IN:
			if _drive(_way_in() - _time, 1.0, delta):
				_step_out()
		WALKING_IN:
			if _walk(delta, 1):
				_go(WAITING)
				_say(Lang.t("Delivery! Please sign here."))
		WAITING:
			_figure.talking = _time < 1.6
			_figure.mood = "smile"
			_watch_player(delta)
		THANKING:
			_figure.talking = _time < 1.4
			_figure.wave = 1.0 if _time > 0.3 else 0.0
			_figure.mood = "happy"
			_watch_player(delta)
			if _time > THANKS:
				_figure.wave = 0.0
				_figure.talking = false
				_leg = PATH.size() - 2
				_go(WALKING_OUT)
		WALKING_OUT:
			if _walk(delta, -1):
				_courier.visible = false
				_box.queue_free()
				_go(DRIVING_OFF)
		DRIVING_OFF:
			if _drive(_time, -1.0, delta) or _truck.position.x < ARCH_OUT - Places.x(sim.home):
				_truck.visible = false
				_go(AWAY)


func _clear_of_player() -> bool:
	return clear_of(get_viewport().get_camera_3d(), PARKED, Vector2(2.0, 1.05))


## So that nothing turns solid around someone standing where it parked. `half`: its size and some room, to each side.
static func clear_of(camera: Camera3D, at: Vector3, half: Vector2) -> bool:
	if camera == null:
		return true
	var gap := camera.global_position - at
	return absf(gap.x) > half.x or absf(gap.z) > half.y


## Metres from its place of something that stops in `seconds`, or started that long ago.
static func road(seconds: float) -> float:
	var soft := FAST / BRAKE
	var left := maxf(seconds, 0.0)
	return BRAKE * 0.5 * left * left if left < soft else FAST * (left - soft * 0.5)


## Seconds from the arch to its place.
static func road_time(metres: float) -> float:
	return metres / FAST + FAST / BRAKE * 0.5


func _way_in() -> float:
	return road_time(ARCH_IN - Places.x(_garage.sim.home) - PARKED.x)


## `seconds` to its place, or since it left it. Returns true when it is there.
func _drive(seconds: float, side: float, delta: float) -> bool:
	var at := PARKED + Vector3(side * road(seconds), 0, 0)
	for wheel in _wheels:
		wheel.rotate_z((_truck.position.x - at.x) / 0.32 if _time > delta else 0.0)
	_truck.position = at
	return seconds <= 0.0


## Gone at once, with the van.
func vanish() -> void:
	if _courier != null:
		_courier.visible = false
	if is_instance_valid(_box):
		_box.queue_free()
	_truck.visible = false
	_go(AWAY)


func _step_out() -> void:
	if _courier == null:
		_courier = Node3D.new()
		add_child(_courier)
		_figure = Figure.new()
		_courier.add_child(_figure)
		_figure.setup("courier")
	_courier.visible = true
	_courier.position = PATH[0]
	_courier.rotation.y = 0.0
	_figure.task = "carry"
	_figure.cargo = Vector3(0.42, 0.26, 0.28)
	_figure.mood = "smile"
	_make_box()
	_leg = 1
	Sfx.play("door", -8.0)
	_go(WALKING_IN)


## Walks the path one point at a time, `by` +1 inwards or -1 back to the truck.
func _walk(delta: float, by: int) -> bool:
	var way := PATH[_leg] - _courier.position
	if way.length() < 0.03:
		_leg += by
		if _leg < 0 or _leg >= PATH.size():
			_figure.pace = 0.0
			return true
		return false
	_figure.pace = SPEED
	_figure.look = Vector2.ZERO
	_courier.position += way.normalized() * minf(SPEED * delta, way.length())
	_turn(way, delta)
	return false


## She stands facing the garage; her head and eyes follow the player.
func _watch_player(delta: float) -> void:
	_figure.pace = 0.0
	_turn(Vector3.FORWARD, delta)
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var way := _courier.to_local(camera.global_position) - _figure.eyes()
	var aside := atan2(-way.x, -way.z)
	_figure.look = Vector2(aside, atan2(way.y, Vector2(way.x, way.z).length())) if absf(aside) < Worker.SEES else Vector2.ZERO


func _turn(way: Vector3, delta: float) -> void:
	if Vector2(way.x, way.z).length() > 0.05:
		_courier.rotation.y = lerp_angle(_courier.rotation.y, atan2(-way.x, -way.z), 1.0 - exp(-7.0 * delta))


func _say(line: String) -> void:
	_garage.sim.happened.emit("courier", {"line": line})
	Sfx.voice(1.15)


## The parcel in her arms, with the delivery slip on top.
func _make_box() -> void:
	_box = Node3D.new()
	_courier.add_child(_box)
	_box.position = Vector3(0, 1.04, -0.34)
	Garage.dressed(_box, "parcel")
	_ink = Garage.dressed(_box, "parcel_ink")
	_ink.visible = false


## The cab leads towards -X.
func _build_truck() -> void:
	Garage.dressed(_truck, "van")
	var name := Build3D.label(_truck, "HIYORI EXPRESS", Vector3(0.66, 1.44, -0.674), 0.135)
	name.rotation_degrees = Vector3(-4.0, 180.0, 0.0)
	name.modulate = Color("8a3b0c")
	for x: float in [-1.05, 0.98]:
		for z: float in [-0.60, 0.60]:
			_wheels.append(Garage.dressed(_truck, "van_wheel", Vector3(x, 0.32, z)))
