class_name DeliveryView
extends Node3D
## The courier's visit: the truck pulls up outside the garage door, she brings the box in, waits for the
## signature, waves and leaves. What is delivered is decided by GameSim.delivery.

enum {AWAY, DRIVING_IN, WALKING_IN, WAITING, THANKING, WALKING_OUT, DRIVING_OFF}

const PARKED := Vector3(0.45, 0.0, 5.5)
const OFF := 12.0 ## Metres along the road where the truck is out of sight.
const PATH: Array[Vector3] = [Vector3(-0.35, 0, 4.35), Vector3(0.0, 0, 3.2), Vector3(0.35, 0, 2.15)]
const SPEED := 1.2
const THANKS := 2.6
const CARD := Color("b98d57")

var state := AWAY
var spot: Hotspot ## The signature; off unless she is waiting.
var _garage: Garage
var _truck := Node3D.new()
var _wheels: Array[Node3D] = []
var _courier: Node3D ## Holds the figure; loaded on the first delivery.
var _figure: Figure
var _box := Node3D.new()
var _ink: MeshInstance3D
var _leg := 0
var _time := 0.0


func setup(garage: Garage) -> void:
	_garage = garage
	_build_truck()
	add_child(_truck)
	_truck.visible = false
	spot = Hotspot.make(Vector3(0.6, 0.7, 0.6), _describe, _use)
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
	match state:
		AWAY:
			if sim.delivery.arrived():
				_truck.visible = true
				_go(DRIVING_IN)
		DRIVING_IN:
			if _drive(clampf(_time / 2.5, 0.0, 1.0), OFF, delta):
				_step_out()
		WALKING_IN:
			if _walk(delta, 1):
				_go(WAITING)
				_say(Lang.t("Delivery! Please sign here."))
		WAITING:
			_figure.talking = _time < 1.6
			_figure.mood = "smile"
			_face_player(delta)
		THANKING:
			_figure.talking = _time < 1.4
			_figure.wave = 1.0 if _time > 0.3 else 0.0
			_figure.mood = "smile"
			_face_player(delta)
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
			if _drive(1.0 - clampf(_time / 2.5, 0.0, 1.0), -OFF, delta):
				_truck.visible = false
				_go(AWAY)


## `near`: 0 out of sight, 1 parked. Returns true when the move is over.
func _drive(near: float, side: float, delta: float) -> bool:
	var at := PARKED + Vector3(side * pow(1.0 - near, 2.0), 0, 0)
	for wheel in _wheels:
		wheel.rotate_z((_truck.position.x - at.x) / 0.32 if _time > delta else 0.0)
	_truck.position = at
	return _time >= 2.5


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
	_figure.span = 0.42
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
	_courier.position += way.normalized() * minf(SPEED * delta, way.length())
	_turn(way, delta)
	return false


func _face_player(delta: float) -> void:
	_figure.pace = 0.0
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		_turn(camera.global_position - _courier.global_position, delta)


func _turn(way: Vector3, delta: float) -> void:
	if Vector2(way.x, way.z).length() > 0.05:
		_courier.rotation.y = lerp_angle(_courier.rotation.y, atan2(-way.x, -way.z), 1.0 - exp(-7.0 * delta))


func _say(line: String) -> void:
	_garage.sim.happened.emit("courier", {"line": "%s: %s" % [Delivery.COURIER, line]})
	Sfx.voice(1.15)


## The parcel in her arms, with the delivery slip on top.
func _make_box() -> void:
	_box = Node3D.new()
	_courier.add_child(_box)
	_box.position = Vector3(0, 1.04, -0.34)
	Build3D.box(_box, Vector3(0.42, 0.26, 0.28), Vector3.ZERO, CARD)
	Build3D.box(_box, Vector3(0.08, 0.262, 0.282), Vector3.ZERO, Color("d9c49a"))
	Build3D.box(_box, Vector3(0.17, 0.006, 0.22), Vector3(0.08, 0.134, 0), Color("f7f5ec"))
	for i in 4:
		Build3D.box(_box, Vector3(0.12, 0.002, 0.008), Vector3(0.08, 0.138, -0.075 + i * 0.03), Color("7a7f87"))
	_ink = Build3D.box(_box, Vector3(0.1, 0.002, 0.018), Vector3(0.08, 0.139, 0.07), Color("1f3f9e"))
	_ink.visible = false


func _build_truck() -> void:
	var paint := Color("e8792b")
	var dark := Color("22252a")
	# The cab leads towards -X.
	Build3D.box(_truck, Vector3(2.1, 1.45, 1.35), Vector3(0.55, 1.22, 0), Color("ece8df"))
	Build3D.box(_truck, Vector3(2.12, 0.22, 1.37), Vector3(0.55, 1.0, 0), paint)
	Build3D.box(_truck, Vector3(0.95, 1.05, 1.3), Vector3(-1.05, 1.02, 0), paint)
	Build3D.box(_truck, Vector3(0.62, 0.42, 1.32), Vector3(-1.17, 1.27, 0), Color("8fc3d8"))
	Build3D.box(_truck, Vector3(3.2, 0.14, 1.2), Vector3(0.05, 0.45, 0), dark)
	Build3D.box(_truck, Vector3(0.06, 0.12, 0.2), Vector3(-1.54, 0.72, -0.45), Color("fff3c4"))
	var name := Build3D.label(_truck, "HIYORI EXPRESS", Vector3(0.55, 1.45, -0.69), 0.17)
	name.rotation_degrees.y = 180.0
	name.modulate = Color("8a3b0c")
	name.outline_size = 0
	for x: float in [-1.05, 0.95]:
		for z: float in [-0.66, 0.66]:
			var wheel := Node3D.new()
			wheel.position = Vector3(x, 0.32, z)
			_truck.add_child(wheel)
			_wheels.append(wheel)
			for part: Array in [[0.32, 0.22, dark], [0.14, 0.24, Color("c8ccd2")]]:
				var tyre := MeshInstance3D.new()
				var shape := CylinderMesh.new()
				shape.top_radius = part[0]
				shape.bottom_radius = part[0]
				shape.height = part[1]
				shape.radial_segments = 20
				tyre.mesh = shape
				tyre.material_override = Build3D.material(part[2])
				tyre.rotation.x = PI * 0.5
				wheel.add_child(tyre)
