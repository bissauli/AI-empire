class_name Lamps
extends Node3D
## The lamps of the place where one lives, by circuit: they go out with a flicker when their current goes and come back
## the same way. The amber beacons turn while any circuit is out.

const FLICKER := {false: [0.15, 0.9, 0.05, 0.6, 0.0, 0.35, 0.0], true: [0.6, 0.1, 0.9, 0.25, 1.0]} ## From one state to the other.
const BLINK := 0.075 ## Seconds of each step.
const UNLIT := 0.13 ## What a lamp's glass keeps when it is off.
const DIM := {"all": 0.34, "zone": 0.80} ## Of the light that comes from everywhere, with those lamps out.
const AMBER := Color("ff9216")

var sim: GameSim
var environment: Environment
var groups := {} ## "zone" and "hall" -> {lights: [[light, energy]], glass, on, clock, level}
var beacons: Array[Node3D] = []
var _beams: Array[SpotLight3D] = []
var alarm := false
var _ambient := 1.0


func _init(p_sim: GameSim = null) -> void:
	sim = p_sim
	for name: String in ["zone", "hall"]:
		var glass := Garage._surface("glow").duplicate() as StandardMaterial3D
		groups[name] = {"lights": [], "glass": glass, "on": true, "clock": INF, "level": 1.0}


func add(group: String, light: Light3D) -> void:
	groups[group].lights.append([light, light.light_energy])


## Whether the lamps of a group have current.
func powered(group: String) -> bool:
	return sim.has_current() and (sim.lights and not sim.power.is_out("room", sim) if group == "zone" else not sim.tripped)


## On the wall it is given. `mask`: what its beam leaves out, so that no mesh gets more lights than it can take.
func add_beacon(at: Vector3, yaw_deg: float, mask: int) -> void:
	var beacon := Garage.dressed(self, "hall_beacon", at, yaw_deg)
	var mirror := beacon.find_child("Reflector", true, false) as Node3D
	var beam := SpotLight3D.new()
	beam.light_color = AMBER
	beam.light_energy = 9.0
	beam.spot_range = 7.0
	beam.spot_angle = 42.0
	beam.spot_attenuation = 0.7
	beam.spot_angle_attenuation = 0.5
	beam.rotation.y = PI # The mirror looks to its +Z.
	beam.light_cull_mask &= ~mask
	mirror.add_child(beam)
	beacons.append(mirror)
	_beams.append(beam)
	_ring(false)


func _ring(on: bool) -> void:
	alarm = on
	for i in beacons.size():
		_beams[i].visible = on
		FittingView._glow(beacons[i], on)


## As it is right now, without a flicker.
func settle() -> void:
	for name: String in groups:
		groups[name].on = powered(name)
		groups[name].clock = INF
		_shine(name, 1.0 if groups[name].on else 0.0)
	_ring(_any_out())
	_dim(1.0)


func _any_out() -> bool:
	return sim.tripped or not sim.power.out.is_empty()


func _shine(name: String, level: float) -> void:
	var group: Dictionary = groups[name]
	group.level = level
	for pair: Array in group.lights:
		(pair[0] as Light3D).light_energy = pair[1] * level # Never hidden: another number of lights is another shader.
	(group.glass as StandardMaterial3D).albedo_color = Color.WHITE * lerpf(UNLIT, 1.0, level)


func _dim(weight: float) -> void:
	if environment == null:
		return
	var goal := 1.0
	if not groups.zone.on:
		goal = DIM.all if groups.hall.lights.is_empty() or not groups.hall.on else DIM.zone
	_ambient = lerpf(_ambient, goal, weight)
	environment.ambient_light_energy = 0.9 * _ambient


func _process(delta: float) -> void:
	for name: String in groups:
		var group: Dictionary = groups[name]
		var on := powered(name)
		if on != group.on:
			group.on = on
			group.clock = 0.0
		if group.clock < INF:
			var steps: Array = FLICKER[group.on]
			var step := int(group.clock / BLINK)
			group.clock += delta
			if step >= steps.size():
				group.clock = INF
			_shine(name, steps[mini(step, steps.size() - 1)])
	_dim(minf(1.0, delta * 9.0))
	if alarm != _any_out():
		_ring(not alarm)
	if alarm:
		for mirror in beacons:
			mirror.rotate_y(delta * 5.0)


## Lights the beacons for the frames that `Build3D.warm_up` draws.
func rehearse(on: bool) -> void:
	set_process(not on)
	_ring(on or _any_out())
