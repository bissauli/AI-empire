class_name Garage
extends Node3D
## The room, its stations and the walls of the street. Everything shown here is derived from the GameSim.

signal terminal_requested
signal panel_asked ## To look at the breakers and the cooling.

const BENCH_TOP := 0.8
const SHELF_X := -3.2
const SHELF_Z := -0.9
const SHELF_LENGTH := 2.4
const SHELF_LEVELS: Array[float] = [0.5, 0.84, 1.17, 1.5]
const FILL_ORDER: Array[int] = [2, 1, 3, 0] ## Levels nearest to eye height fill first.
const SHELF_GAP := 0.07
const SHELF_CLEAR := 0.29 ## Room for a part between two levels.
const COOLING_AT := Vector3(3.2, 0.0, 1.9)
## category -> [rotation in degrees, turn before that rotation] that shows each part's best side on the shelf.
const DISPLAY := {
	"mobo": [Vector3(78, 0, 0), 0.0], "cpu": [Vector3(55, 0, 0), 0.0], "cooler": [Vector3.ZERO, 0.0],
	"ram": [Vector3(-8, 0, 0), 0.0], "ssd": [Vector3(65, 0, 0), -90.0], "gpu": [Vector3(0, 90, 0), 0.0],
	"psu": [Vector3(0, 28, 0), 0.0], "fan": [Vector3(-6, 0, 0), 0.0], "accel": [Vector3(0, 90, 0), 0.0],
	"case": [Vector3(0, 90, 0), 0.0], "switch": [Vector3.ZERO, 0.0], "node": [Vector3.ZERO, 0.0],
}
const OUTLET := Vector3(-0.6, 1.05, -3.0)
const TOOLS_AT := Vector3(0.73, BENCH_TOP, -2.08) ## Duster and thermal paste, to the right of the PC.
const ROUTER_AT := Vector3(2.86, BENCH_TOP, 0.13)
const LEVER_AT := Vector3(1.90, 1.32, -2.80) ## The grip of the main switch.
const BLUBI_BED := Vector3(2.81, BENCH_TOP, -1.38) ## At the end of the desk.
const MESS_AT: Array[Vector3] = [Vector3(-1.5, 0, 0.3), Vector3(-0.6, 0, 1.1), Vector3(0.9, 0, 0.7), Vector3(1.4, 0, 1.6), Vector3(-0.7, 0, 2.3), Vector3(0.6, 0, -0.7)]
const MESS := ["sock", "can", "paper", "peel", "cup", "fish"] ## What lies on each spot.
const MODELS := "res://assets/models/garage/"
## Surface of the garage's models -> [texture, roughness, metallic, relief]. Their colours are in the vertices.
const SURFACES := {
	"concrete": ["concrete", 0.72, 0.0, 0.6], "plaster": ["plaster", 0.9, 0.0, 0.5], "wood": ["wood", 0.62, 0.0, 0.6], "metal": ["metal", 0.45, 0.15, 0.3],
	"fabric": ["fabric", 0.95, 0.0, 0.8], "pegs": ["pegs", 0.8, 0.0, 0.7], "plain": ["", 0.6, 0.0, 0.0], "art": ["art", 0.75, 0.0, 0.0], "rug": ["art", 0.98, 0.0, 0.0],
	"town": ["", 1.0, 0.0, 0.0], "sky": ["", 1.0, 0.0, 0.0], "glow": ["", 1.0, 0.0, 0.0], "glow_off": ["", 1.0, 0.0, 0.0],
	"gloss": ["", 0.22, 0.05, 0.0], "glass": ["", 0.08, 0.0, 0.0], "screen": ["", 1.0, 0.0, 0.0],
}
const DOOR_PARTS := 5
const DOOR_PART := 0.48 ## Height of each section of the door.
const DOOR_BEND := 0.30
const DOORWAY := 3.1 ## Z of the front wall. Past it is the street.
const DOOR_CLEAR := 0.75 ## Open this far, one walks under it.
const GATE_REACH := 7.0 ## A boom gate is up while something drives this near, in metres along the street.
const GATE_UP := deg_to_rad(82.0)
## What stands on the floor of the room and has no station of its own: [size, middle].
const FURNITURE := [
	[Vector3(0.52, 0.85, 0.64), Vector3(3.16, 0.42, -2.36)], [Vector3(0.42, 1.8, 0.82), Vector3(3.29, 0.9, 0.99)],
	[Vector3(1.42, 0.92, 0.40), Vector3(2.74, 0.46, 2.79)], [Vector3(0.30, 0.8, 0.30), Vector3(-3.24, 0.4, 0.78)],
]
const HALL_LAMPS: Array[Vector3] = [Vector3(-8.2, 4.2, -0.8), Vector3(-9.0, 4.2, -9.4), Vector3(-0.6, 4.2, -9.4), Vector3(-4.6, 4.2, -15.6)]
const FAN_AT := [[Vector3(1.45, 0.0, -1.75), 145.0], [Vector3(-1.38, 0.0, -2.70), 100.0]]
const DESK_AT := Vector3(3.05, BENCH_TOP, -0.6)
const CHAIR_AT := Vector3(2.52, 0.0, -0.6) ## Tucked under the desk; Sitting moves it.
const CHAIR_TURN := -PI * 0.5
const SCREEN_HIGH := 0.322
const TOWER_AT := Vector3(0.520, 0.0, -0.165) ## The computer's case on the desk, as build_station.py puts it.
const TOWER_TURN := 28.0
const TOWER_FANS := [[Vector3(-0.004, 0.185, 0.168), 0.0], [Vector3(-0.004, 0.310, 0.168), 0.0], [Vector3(-0.012, 0.345, -0.178), 180.0]]
const FLUFF := 260 ## Specks of dust when everything is covered.

const HALL_LAYER := 1 << 11 ## Of visuals: the walls and roof of a hall, which the lamps of the work zone leave out.
const WORK_LAYER := 1 << 12 ## The walls of its work zone, which already take as many lights as a mesh can.
const SWITCHBOARD := Vector3(0.54, 1.28, -3.70) ## The face of the grey one, on the hall's side of the partition.
const LAMP_COLORS := {"ok": "0f9d4a", "strained": "e07800", "out": "d01508", "none": "8b9094"} ## Of a circuit, by its state.

static var _surfaces := {} ## name -> StandardMaterial3D
static var _layouts := {} ## Name of a file of data/ -> what it says.
var sim: GameSim
var bench: BenchView
var racks: Array[RackView] = [] ## One for each frame bought, and always the first.
var rack: RackView
var halls: Array[HallView] = [] ## What is bolted to the halls one owns.
var moving: Node3D ## The MovingView; main sets it.
var traffic: Array[Node3D] = [] ## What drives in the street. The gates lift for it.
var marker := GuideMarker.new()
var outlet_spot: Hotspot
var breaker_spot: Hotspot
var switchboard_spot: Hotspot ## In a hall.
var lamps: Lamps
var _circuit_wait := 0.0
var _circuit_lamps := {} ## circuit -> its lamp on the switchboard.
var terminal_spot: Hotspot
var chair: Node3D
var door_spot: Hotspot
var outside_door_spot: Hotspot
var place_spots: Dictionary = {} ## place id -> the sign by the door of each place one does not live in.
var _door_block: CollisionShape3D
var return_spot: Hotspot
var shelf_spots: Dictionary = {} ## part id -> Hotspot
var dust_spot: Hotspot
var service_spot: Hotspot
var router_spot: Hotspot
var mess_spots: Array[Hotspot] = []
var crew := CrewView.new()
var delivery := DeliveryView.new()
var loose := LooseView.new()
var _props := {} ## name -> [node, spot] of what can be carried.
var _hint := ""
var _hint_left := 0.0
var _fluff: MultiMeshInstance3D
var _router_light: MeshInstance3D
var _screen: StationScreen
var _tower_rotors: Array[Node3D] = []
var _shelf := Node3D.new()
var _roomy := true ## The shelf shows its parts at full size, so their names can be bigger.
var _shelf_key := ""
var _outlet: Node3D
var _fans := Node3D.new()
var _fan_rotors: Array[Node3D] = []
var _door: Array[Node3D] = [] ## Its sections, from the floor up.
var _door_open := 0.0
var _lever: Node3D
var _lever_turn := 0.0
var _breaker_light: MeshInstance3D
var _cooling: Node3D
var _bed: Node3D
var _gates: Array[Node3D] = []
var _gates_open: Array[float] = []


func setup(p_sim: GameSim) -> void:
	sim = p_sim
	_build_room()
	_build_bench()
	_build_return_spot()
	_build_shelf()
	_build_desk()
	add_child(_fans)
	add_child(_shelf)
	add_child(marker)
	_build_extras()
	_add_racks()
	rack = racks[0]
	for id in sim.owned_places:
		if Places.hall(id):
			var hall := HallView.new()
			hall.position.x = _offset(id)
			add_child(hall)
			hall.setup(sim, id)
			halls.append(hall)
	_build_upkeep()
	_build_street()
	add_child(crew)
	crew.setup(self)
	add_child(delivery)
	delivery.setup(self)
	add_child(loose)
	loose.setup(self)
	for name: String in _props:
		loose.add_prop(name, _props[name][0], _props[name][1])
	if Places.hall(sim.home):
		_warm_hall.call_deferred()


## The game warms up where it starts. Who moves into a hall later gets it on arriving, not when the lamps first go out.
func _warm_hall() -> void:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if not Build3D.hall_warm and camera != null and not is_queued_for_deletion():
		Build3D.warm_up(self, camera, [])


func _process(delta: float) -> void:
	if not sim.tripped:
		Build3D.spin(_fan_rotors, delta)
		Build3D.spin(_tower_rotors, delta * 0.7)
	if _hint_left > 0.0:
		_hint_left -= delta
		if _hint_left <= 0.0:
			_aim_marker()
	# These change by themselves, without a player's action to refresh them.
	_fluff.multimesh.visible_instance_count = int(sim.upkeep.dust * FLUFF)
	_move_door(move_toward(_door_open, _door_goal(), delta * 0.9))
	_door_block.disabled = doorway_open() or _in_doorway() # It never closes on the player.
	_lever_turn = move_toward(_lever_turn, 1.0 if sim.tripped else 0.0, delta * 5.0)
	_lever.rotation.x = _lever_turn * 1.75
	_circuit_wait -= delta
	if _circuit_wait <= 0.0:
		_circuit_wait = 0.25
		_show_circuits()
	_router_light.visible = sim.upkeep.online or Time.get_ticks_msec() % 600 < 300
	_move_gates(delta)


func refresh() -> void:
	var socket := _outlet.transform * Build3D.relative(_outlet, _outlet.find_child("PORT_ac1", true, false) as Node3D)
	bench.refresh(bench.transform.affine_inverse() * socket)
	_refresh_shelf()
	while _fans.get_child_count() < sim.box_fans:
		var place: Array = FAN_AT[_fans.get_child_count()]
		Build3D.model(_fans, "res://assets/models/prop_box_fan.glb", place[0], place[1])
		_fan_rotors = Build3D.rotors(_fans)
		loose.add_prop("fan%d" % (_fans.get_child_count() - 1), _fans.get_child(-1) as Node3D, null, "box fan")
	_add_racks()
	for view in racks:
		view.refresh()
	for hall in halls:
		hall.refresh()
	if _breaker_light != null:
		_show_circuits()
		if sim.cooling_unit and _cooling == null:
			_cooling = Build3D.part(self, "ac_gale_glacier_30")
			_cooling.position = COOLING_AT
			_cooling.rotation_degrees.y = -90.0
			_solid(Vector3(0.47, 1.65, 0.86), COOLING_AT + Vector3(0, 0.82, 0))
			get_child(-1).reparent(_cooling) # Its collision goes wherever it is put.
			loose.add_prop("cooling", _cooling, null, "cooling unit")
	loose.refresh()
	update_door()
	for spot: Hotspot in [outlet_spot, breaker_spot, switchboard_spot, terminal_spot, door_spot, outside_door_spot, return_spot, dust_spot, service_spot, router_spot] + mess_spots + place_spots.values():
		if spot != null:
			spot.refresh()
	for i in mess_spots.size():
		(mess_spots[i].get_parent() as Node3D).visible = i in sim.upkeep.mess
	if _router_light != null:
		_router_light.material_override = Build3D.material(Color("2ecc71") if sim.upkeep.online else Color("ff3b24"), true)
	_hide_away()
	crew.refresh()
	_aim_marker()


## Where another place stands, seen from the one where one lives.
func _offset(id: String) -> float:
	return Places.x(id) - Places.x(sim.home)


## The frames that stand here, and those that stayed behind in the hall one owns.
func _add_racks() -> void:
	while racks.size() < maxi(sim.rack.frames, 1):
		var frame := racks.size()
		var place := sim.home
		if frame >= maxi(sim.rack.live, 1):
			for id in sim.owned_places:
				if id != sim.home and Places.racks(id) > frame:
					place = id
		var view := RackView.new()
		view.transform = Places.rack_at(place, frame).translated(Vector3(_offset(place), 0.0, 0.0))
		add_child(view)
		view.setup(sim, frame, Places.hall(place))
		racks.append(view)


func rack_node(frame: int) -> RackView:
	return racks[frame] if frame >= 0 and frame < racks.size() else null


## On moving day, what is in somebody's arms or in the truck is not in its place.
func _hide_away() -> void:
	bench.visible = not sim.moving.away("pc")
	_bed.visible = not sim.moving.away("bed")
	if not bench.visible:
		_untouchable(bench)
	for name: String in loose._props:
		var load_id := "tools" if name in ["duster", "paste"] else "fan:" + name.trim_prefix("fan") if name.begins_with("fan") else name
		if sim.moving.away(load_id):
			var node: Node3D = loose._props[name].node
			node.visible = false
			_untouchable(node)


static func _untouchable(root: Node) -> void:
	for body: CollisionObject3D in root.find_children("*", "CollisionObject3D", true, false):
		body.collision_layer = 0


## Each boom goes up while something that drives is near it, in either direction.
func _move_gates(delta: float) -> void:
	traffic = traffic.filter(func(node: Variant) -> bool: return is_instance_valid(node))
	for i in _gates.size():
		var gate := _gates[i]
		var near := traffic.any(func(node: Node3D) -> bool:
			return node.is_visible_in_tree() and absf(node.global_position.x - gate.global_position.x) < GATE_REACH)
		var goal := 1.0 if near else 0.0
		if goal != _gates_open[i] and _gates_open[i] in [0.0, 1.0]:
			Sfx.play("door", -26.0)
		_gates_open[i] = move_toward(_gates_open[i], goal, delta * 1.6)
		gate.rotation.x = -GATE_UP * smoothstep(0.0, 1.0, _gates_open[i])


func _door_goal() -> float:
	return 1.0 if sim.door_open or sim.moving.stage in ["loading", "ready", "unloading"] or delivery.door_needed() or crew.door_needed() else 0.0


## The door runs by itself; the first time it is simply where it belongs.
func update_door() -> void:
	if not is_inside_tree() or Engine.get_process_frames() < 5:
		_move_door(_door_goal())


func doorway_open() -> bool:
	return _door_open >= DOOR_CLEAR


func _in_doorway() -> bool:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return false
	var at := camera.global_position
	return absf(at.x) < 1.7 and absf(at.z - DOORWAY) < 0.45


## Each section follows the rails: up the wall, round the bend and back under the ceiling. `open`: 0 to 1.
func _move_door(open: float) -> void:
	if open == _door_open and _door[0].position != Vector3.ZERO:
		return
	_door_open = open
	for i in DOOR_PARTS:
		var along := (i + 0.5) * DOOR_PART + smoothstep(0.0, 1.0, open) * (DOOR_PARTS * DOOR_PART + 0.12)
		var bend := DOOR_BEND * PI * 0.5
		var turn := clampf((along - 2.42) / bend, 0.0, 1.0) * PI * 0.5
		var past := maxf(0.0, along - 2.42 - bend)
		_door[i].position = Vector3(0, minf(along, 2.42) + DOOR_BEND * sin(turn), 2.97 - DOOR_BEND * (1.0 - cos(turn)) - past)
		_door[i].rotation.x = -turn


## The marker shows what Blubi pointed at for a while, and otherwise the next step.
func _aim_marker() -> void:
	var hinted := guide_spot(_hint) if _hint_left > 0.0 else null
	marker.target = hinted if hinted != null else guide_spot(sim.guide().target)


func hint(target: String, seconds: float) -> void:
	_hint = target
	_hint_left = seconds
	_aim_marker()


## The hotspot a guide target stands for, or null.
func guide_spot(target: String) -> Hotspot:
	var id := target.get_slice(":", 1)
	match target.get_slice(":", 0):
		"part": return shelf_spots.get(id)
		"shelf": return return_spot
		"outlet": return outlet_spot
		"power": return bench.power_spot
		"computer": return terminal_spot
		"breaker": return breaker_spot
		"fitting":
			for hall in halls:
				if hall.place == sim.home:
					return hall.box_spot(id, int(target.get_slice(":", 2)))
		"loose": return loose.spots.get(int(id))
		"bin": return loose.bin_spot
		"door": return door_spot
		"delivery": return delivery.spot if delivery.state == DeliveryView.WAITING else null
		"dust": return dust_spot
		"service": return service_spot
		"router": return router_spot
		"mess": return mess_spots[int(id)]
		"crew": return crew.spot(id)
		"visitor": return crew.spot(sim.hiring.visitor) if crew.workers.has(sim.hiring.visitor) and crew.workers[sim.hiring.visitor].seated() else null
		"move", "truck": return moving.call("guide_spot", target) as Hotspot if moving != null else null
		"bay", "panel":
			var view := rack_node(int(id) / Rack.BAYS)
			return null if view == null else (view.bay_spots if target.begins_with("bay") else view.panel_spots)[int(id) % Rack.BAYS]
		"slot":
			if not Rack.is_slot(id):
				return bench.spots[id]
			var frame := rack_node(Rack.frame_of(id))
			return null if frame == null else frame.spot_of(id)
	return null


## One of the garage's own models, dressed with its painted surfaces.
func _garage_model(name: String, at: Vector3 = Vector3.ZERO) -> Node3D:
	return dressed(self, name, at)


static func dressed(parent: Node, name: String, at: Vector3 = Vector3.ZERO, yaw_deg: float = 0.0) -> Node3D:
	var node := Build3D.model(parent, MODELS + name + ".glb", at, yaw_deg)
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		for i in mesh.mesh.get_surface_count():
			mesh.set_surface_override_material(i, _surface(mesh.mesh.surface_get_material(i).resource_name))
	return node


static func _surface(name: String) -> StandardMaterial3D:
	if _surfaces.has(name):
		return _surfaces[name]
	var spec: Array = SURFACES[name]
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = spec[1]
	mat.metallic = spec[2]
	if spec[0] != "":
		mat.albedo_texture = load(MODELS + spec[0] + ".webp")
	if spec[3] > 0.0:
		mat.normal_enabled = true
		mat.normal_scale = spec[3]
		mat.normal_texture = load(MODELS + spec[0] + "_n.webp")
	if name == "glass":
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(1, 1, 1, 0.13)
	if name in ["town", "sky", "glow", "glow_off", "screen"]:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if name == "glow_off":
		mat.albedo_color = Color.WHITE * Lamps.UNLIT
	if name in ["town", "sky"]:
		mat.albedo_color = Color(1.3, 1.3, 1.3) # Brighter than the room, as a day is.
	if name == "sky":
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_surfaces[name] = mat
	return mat


func _build_room() -> void:
	lamps = Lamps.new(sim)
	add_child(lamps)
	for id in sim.owned_places:
		_build_place(id)
	# The town is measured from the garage, and the world from where one lives.
	for mesh: MeshInstance3D in _garage_model("town", Vector3(-Places.x(sim.home), 0.0, 0.0)).find_children("*", "MeshInstance3D", true, false):
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in DOOR_PARTS:
		_door.append(_garage_model("door"))
	_lever = _garage_model("lever", LEVER_AT - Vector3(0, 0.10, 0.07))
	var daylight := OmniLight3D.new()
	daylight.position = Vector3(0.0, 2.8, 4.3)
	daylight.omni_range = 5.0
	daylight.light_energy = 1.1
	daylight.light_color = Color("fff6e8")
	daylight.light_cull_mask &= ~HALL_LAYER
	add_child(daylight)
	var plan := Build3D.label(self, "1  Build the computer\n2  Plug it in and turn it on\n3  Teach it at the desk", Vector3(-2.46, 1.52, -2.965), 0.075)
	plan.modulate = Color("23415e")
	plan.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT

	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0, 2.6, -1.4)
	lamp.omni_range = 5.0
	lamp.light_energy = 0.55
	lamp.light_color = Color("fff1da")
	lamp.light_cull_mask &= ~HALL_LAYER
	add_child(lamp)
	lamps.add("zone", lamp)
	var back_lamp := OmniLight3D.new()
	back_lamp.position = Vector3(-0.4, 2.5, 0.6)
	back_lamp.omni_range = 5.0
	back_lamp.light_energy = 1.0
	back_lamp.light_color = Color("e8f0ff")
	back_lamp.light_cull_mask &= ~HALL_LAYER
	add_child(back_lamp)
	lamps.add("zone", back_lamp)
	for id in sim.owned_places:
		if not Places.hall(id):
			continue
		for at in HALL_LAMPS: # As few as light it all: a mesh takes eight at most, and the room has its own.
			var high := OmniLight3D.new()
			high.position = at + Vector3(_offset(id), 0.0, 0.0)
			high.omni_range = 10.0
			high.omni_attenuation = 0.8
			high.light_energy = 0.9
			high.light_color = Color("fffaf0")
			high.light_cull_mask &= ~Blubi.LAYER
			add_child(high)
			if id == sim.home:
				lamps.add("hall", high)

	# The one shadow-casting light: it grounds the parts on the bench.
	var spot := SpotLight3D.new()
	spot.position = Vector3(-0.5, 2.75, -1.55)
	spot.spot_range = 4.0
	spot.spot_angle = 62.0
	spot.spot_angle_attenuation = 1.6
	spot.light_energy = 1.5
	spot.light_color = Color("fff4e2")
	spot.shadow_enabled = true
	spot.light_cull_mask &= ~(Blubi.LAYER | HALL_LAYER) # A lamp with shadows is added on top of the rest and burns her colours.
	spot.shadow_bias = 0.04
	spot.shadow_normal_bias = 2.0
	spot.shadow_blur = 1.5
	add_child(spot)
	lamps.add("zone", spot)
	spot.look_at_from_position(spot.position, Vector3(0.05, BENCH_TOP, -2.4), Vector3.UP)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-60, 25, 0)
	sun.light_energy = 0.6
	add_child(sun)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("101214")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("bfc0c4")
	environment.ambient_light_energy = 0.9
	environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	# Metallic props are black without something to reflect; the sky is never visible.
	var sky_material := PanoramaSkyMaterial.new()
	sky_material.panorama = load("res://assets/models/textures/workshop.hdr")
	sky_material.energy_multiplier = 2.2
	var sky := Sky.new()
	sky.sky_material = sky_material
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	environment.sky = sky
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	lamps.environment = environment
	lamps.add_beacon(Vector3(1.75, 2.18, -2.99), 0.0, Blubi.LAYER | HALL_LAYER)
	if Places.hall(sim.home):
		lamps.add_beacon(Vector3(-3.72, 2.30, -2.2), -90.0, Blubi.LAYER | WORK_LAYER)
	lamps.settle()


## The inside of a place one owns, with its walls and what stands on its floor. Where one does not live, nobody uses it.
func _build_place(id: String) -> void:
	var x := _offset(id)
	var root := _garage_model("warehouse" if Places.hall(id) else "room", Vector3(x, 0.0, 0.0))
	for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		if mesh.name in ["Hall", "Roof"]:
			mesh.layers = HALL_LAYER
		elif mesh.name == "Work":
			mesh.layers = WORK_LAYER
		for i in mesh.mesh.get_surface_count():
			if id == sim.home and mesh.mesh.surface_get_material(i).resource_name == "glow":
				mesh.set_surface_override_material(i, lamps.groups["hall" if mesh.name in ["Hall", "Roof"] else "zone"].glass)
			if id == "workshop" and mesh.mesh.surface_get_material(i).resource_name == "plaster": # The same room, with brick-coloured walls.
				var brick := _surface("plaster").duplicate() as StandardMaterial3D
				brick.albedo_color = Color(1.0, 0.70, 0.56)
				mesh.set_surface_override_material(i, brick)
	if Places.hall(id):
		for box: Dictionary in layout("warehouse").solids:
			_solid(Vector3(box.w, box.h, box.d), Vector3(box.x + x, box.y, box.z))
	else:
		_solid(Vector3(7.2, 3.0, 0.2), Vector3(x, 1.5, -3.1))
		for side: float in [-1.0, 1.0]:
			_solid(Vector3(2.3, 3.0, 0.2), Vector3(x + side * 2.55, 1.5, DOORWAY))
			_solid(Vector3(0.2, 3.0, 6.2), Vector3(x + side * 3.6, 1.5, 0))
	for piece: Array in FURNITURE:
		_solid(piece[0], piece[1] + Vector3(x, 0.0, 0.0))
	if id != sim.home: # At home each station has its own.
		_solid(Vector3(2.0, BENCH_TOP, 0.9), Vector3(x, BENCH_TOP * 0.5, -2.4))
		_solid(Vector3(0.9, BENCH_TOP, 2.0), Vector3(x + 3.0, BENCH_TOP * 0.5, -0.6))
		_solid(Vector3(0.45, 1.95, SHELF_LENGTH), Vector3(x + SHELF_X, 0.975, SHELF_Z))


## The boxes that data/<name>.json lists, read once.
static func layout(name: String) -> Dictionary:
	if not _layouts.has(name):
		_layouts[name] = JSON.parse_string(FileAccess.get_file_as_string("res://data/%s.json" % name))
	return _layouts[name]


func _build_bench() -> void:
	_solid(Vector3(2.0, BENCH_TOP, 0.9), Vector3(0, BENCH_TOP * 0.5, -2.4))
	bench = BenchView.new()
	bench.position = Vector3(0.05, BENCH_TOP, -2.26)
	bench.scale = Vector3.ONE * Build3D.GROWN
	add_child(bench)
	bench.setup(sim)

	_outlet = Build3D.model(self, "res://assets/models/prop_wall_outlet.glb", OUTLET)
	_outlet.scale = Vector3.ONE * Build3D.GROWN # Its plug comes from the bench.
	Build3D.label(self, "WALL OUTLET", OUTLET + Vector3(0, 0.14, 0.02), 0.03)
	outlet_spot = Hotspot.make(Vector3(0.16, 0.22, 0.12),
		func() -> String: return Lang.t("Unplug the rig") if sim.plugged else Lang.t("Plug the rig into the wall"),
		func() -> String: return sim.toggle_cable())
	outlet_spot.position = OUTLET + Vector3(0, 0, 0.04)
	add_child(outlet_spot)


## The floor outside, what keeps the player on it, and the door from the street side.
func _build_street() -> void:
	_solid(Vector3(80.0, 0.2, 90.0), Vector3(0, -0.1, 0))
	var front := sim.loose.areas()[0]
	var home_x := Places.x(sim.home)
	# The line of the house fronts, open where there is a door to walk through. The home's front wall is already there.
	var gaps: Array[Vector2] = [Vector2(-12.6, 3.7) if Places.hall(sim.home) else Vector2(-3.6, 3.6)]
	for id: String in Places.LIST:
		var x := _offset(id)
		if id in sim.owned_places:
			if id != sim.home:
				gaps.append(Vector2(x - 1.4, x + 1.4))
			continue
		Build3D.box(self, Vector3(2.9, 2.6, 0.02), Vector3(x, 1.3, 2.90), Color("a89d88")) # Nothing shows through the joints.
		for i in DOOR_PARTS:
			_garage_model("door", Vector3(x, (i + 0.5) * DOOR_PART, 2.97))
	gaps.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var from_x := front.position.x
	for gap in gaps + [Vector2(front.end.x, front.end.x)]:
		if gap.x > from_x:
			_solid(Vector3(gap.x - from_x, 3.0, 0.1), Vector3((from_x + gap.x) * 0.5, 1.5, DOORWAY))
		from_x = maxf(from_x, gap.y)
	var deep := front.end.z - DOORWAY
	for x in [front.position.x, front.end.x]:
		_solid(Vector3(0.1, 3.0, deep), Vector3(x, 1.5, DOORWAY + deep * 0.5))
	_solid(Vector3(front.size.x, 3.0, 0.1), Vector3(front.get_center().x, 1.5, front.end.z))
	var street := layout("street")
	for box: Dictionary in street.solids:
		_solid(Vector3(box.w, box.h, box.d), Vector3(box.x - home_x, box.y, box.z))
	for place: Dictionary in street.gates:
		var gate := _garage_model("gate_arm", Vector3(place.x - home_x, place.y, place.z))
		gate.rotation_degrees.y = place.yaw
		_gates.append(gate)
		_gates_open.append(0.0)
	_build_signs()
	_solid(Vector3(2.8, 2.4, 0.08), Vector3(0, 1.2, 2.97))
	_door_block = get_child(-1).get_child(0) as CollisionShape3D
	# Its button by the door, so that nobody is left out.
	var at := Vector3(1.75, 1.3, 3.27)
	Build3D.box(self, Vector3(0.17, 0.27, 0.05), at - Vector3(0, 0, 0.02), Color("f0a24a"))
	Build3D.box(self, Vector3(0.05, 0.05, 0.02), at + Vector3(0, 0, 0.01), Color("2ecc71"))
	Build3D.box(self, Vector3(0.34, 0.11, 0.03), at + Vector3(0, 0.25, -0.02), Color("f4f1ea"))
	Build3D.label(self, "DOOR", at + Vector3(0, 0.25, 0.01), 0.07)
	outside_door_spot = Hotspot.make(Vector3(0.3, 0.35, 0.12),
		func() -> String: return Lang.t("Close the door") if sim.door_open else Lang.t("Open the door (cools the room, lets dust in)"),
		func() -> String: return sim.toggle_door())
	outside_door_spot.position = at
	add_child(outside_door_spot)


## A sign by the door of every other place: its price, or the way to take one's things there.
func _build_signs() -> void:
	for id: String in Places.LIST:
		if id == sim.home:
			continue
		var at := Vector3(_offset(id) + 1.75, 1.3, 3.27)
		Build3D.box(self, Vector3(0.66, 0.42, 0.05), at - Vector3(0, 0, 0.02), Color("f4f1ea"))
		Build3D.label(self, str(Places.LIST[id].name), at + Vector3(0, 0.12, 0.01), 0.06)
		Build3D.label(self, Lang.t("YOURS") if id in sim.owned_places else "$%d" % int(Places.LIST[id].price), at + Vector3(0, -0.06, 0.01), 0.12)
		var spot := Hotspot.make(Vector3(0.66, 0.42, 0.12),
			func() -> String: return Lang.t("Move your machines here") if id in sim.owned_places else "!" + Lang.t("For sale: $%d at the computer.", [int(Places.LIST[id].price)]),
			func() -> String: return sim.move_to(id))
		spot.position = at
		add_child(spot)
		place_spots[id] = spot


## Heat and power management.
func _build_extras() -> void:
	Build3D.label(self, "DOOR", Vector3(1.75, 1.55, 2.98), 0.07).rotation_degrees.y = 180.0
	door_spot = Hotspot.make(Vector3(0.3, 0.35, 0.15),
		func() -> String: return Lang.t("Close the door") if sim.door_open else Lang.t("Open the door (cools the room, lets dust in)"),
		func() -> String: return sim.toggle_door())
	door_spot.position = Vector3(1.75, 1.3, 2.92)
	add_child(door_spot)
	Build3D.label(self, "BREAKER", Vector3(1.75, 1.70, -2.9), 0.06)
	_breaker_light = Build3D.box(self, Vector3(0.04, 0.04, 0.02), Vector3(1.90, 1.50, -2.87), Color("2ecc71"))
	breaker_spot = Hotspot.make(Vector3(0.45, 0.7, 0.2), _describe_breaker, _use_breaker)
	breaker_spot.position = Vector3(1.75, 1.3, -2.85)
	add_child(breaker_spot)
	if Places.hall(sim.home):
		_build_switchboard()


## The grey one on the back of the partition: the same as the breaker, with a lamp for each circuit.
func _build_switchboard() -> void:
	Build3D.box(self, Vector3(0.64, 0.60, 0.012), SWITCHBOARD, Color("f4f1ea"))
	var at := SWITCHBOARD + Vector3(0.25, 0.215, -0.012)
	for id in sim.power.circuits(sim):
		_circuit_lamps[id] = Build3D.box(self, Vector3(0.075, 0.075, 0.02), at, Color.WHITE)
		var name_plate := Build3D.label(self, Lang.t(Power.NAMES[id]), at + Vector3(-0.07, 0.0, 0.004), 0.068)
		name_plate.rotation_degrees.y = 180.0
		name_plate.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		at.y -= 0.143
	switchboard_spot = Hotspot.make(Vector3(2.36, 1.95, 0.12), _describe_breaker, _use_breaker)
	switchboard_spot.position = Vector3(1.30, 1.15, -3.76)
	add_child(switchboard_spot)


func _describe_breaker() -> String:
	return Lang.t("Reset the breaker") if sim.tripped else Lang.t("Look at the panel")


func _use_breaker() -> String:
	if sim.tripped:
		return sim.reset_breaker()
	panel_asked.emit()
	return ""


func _show_circuits() -> void:
	var worst := "ok"
	for id in sim.power.circuits(sim):
		var state := sim.power.state(id, sim)
		if _circuit_lamps.has(id):
			(_circuit_lamps[id] as MeshInstance3D).material_override = Build3D.material(Color(LAMP_COLORS[state]), state != "none")
		if state == "out" or (state == "strained" and worst == "ok"):
			worst = state
	if _breaker_light != null:
		_breaker_light.material_override = Build3D.material(Color(LAMP_COLORS[worst]), true)


## What keeps the PC healthy: the duster, the paste, the router and whatever ends up on the floor.
func _build_upkeep() -> void:
	var duster := _garage_model("air_duster", TOOLS_AT)
	duster.rotation_degrees.y = 20.0
	dust_spot = _tool_spot(duster, Vector3(0.09, 0.24, 0.09),
		func() -> String: return Lang.t("Clean the dust (%d%%)", [ceili(sim.upkeep.dust * 100.0)]) if sim.upkeep.dust >= 0.03 else "!" + Lang.t("No dust to clean."),
		func() -> String: return sim.wipe())
	var paste := _garage_model("thermal_paste", TOOLS_AT + Vector3(0.15, 0.0, 0.02))
	paste.rotation_degrees.y = 35.0
	service_spot = _tool_spot(paste, Vector3(0.14, 0.05, 0.14),
		func() -> String:
			if sim.upkeep.wear < 0.03:
				return "!" + Lang.t("The PC is in perfect shape.")
			return "!" + Lang.t("Turn the rig off to service it (%d%% worn).", [ceili(sim.upkeep.wear * 100.0)]) if sim.powered else Lang.t("Service the PC (%d%% worn)", [ceili(sim.upkeep.wear * 100.0)]),
		func() -> String: return sim.service())
	_props["duster"] = [duster, dust_spot]
	_props["paste"] = [paste, service_spot]
	Build3D.label(self, "CARE", TOOLS_AT + Vector3(0.08, 0.002, 0.1), 0.028).rotation_degrees.x = -90.0

	var router := _garage_model("router", ROUTER_AT)
	router.rotation_degrees.y = -90.0
	_router_light = Build3D.box(self, Vector3(0.002, 0.005, 0.009), ROUTER_AT + Vector3(-0.0692, 0.0235, 0), Color("2ecc71"))
	var tag := Build3D.label(self, "INTERNET", ROUTER_AT + Vector3(-0.12, 0.002, 0), 0.028)
	tag.basis = Basis(Vector3.UP, -PI * 0.5) * Basis(Vector3.RIGHT, -PI * 0.5)
	router_spot = _tool_spot(router, Vector3(0.24, 0.2, 0.2),
		func() -> String: return "!" + Lang.t("The internet works.") if sim.upkeep.online else Lang.t("Restart the router"),
		func() -> String: return sim.restart_router())
	_router_light.reparent(router)
	tag.reparent(router)
	_props["router"] = [router, router_spot]
	for i in MESS_AT.size():
		var item := _garage_model("mess_" + MESS[i], MESS_AT[i])
		item.rotation_degrees.y = i * 77.0
		mess_spots.append(_tool_spot(item, Vector3(0.24, 0.16, 0.24),
			func() -> String: return Lang.t("Pick it up") if i in sim.upkeep.mess else "",
			func() -> String: return sim.pick_up(i)))

	# Dust gathers as specks on the bench and on whatever stands on it.
	var speck := SphereMesh.new()
	speck.radius = 0.0045
	speck.height = 0.004
	speck.radial_segments = 6
	speck.rings = 3
	speck.material = Build3D.material(Color("9b958a"))
	var cloud := MultiMesh.new()
	cloud.transform_format = MultiMesh.TRANSFORM_3D
	cloud.mesh = speck
	cloud.instance_count = FLUFF
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in FLUFF:
		var size := rng.randf_range(0.5, 1.8)
		cloud.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(size, 1.0, size * rng.randf_range(0.5, 1.0))).rotated(Vector3.UP, rng.randf() * TAU), Vector3(rng.randf_range(-0.9, 0.9), 0.0, rng.randf_range(-0.4, 0.38))))
	_fluff = MultiMeshInstance3D.new()
	_fluff.multimesh = cloud
	_fluff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fluff.position = Vector3(0, BENCH_TOP + 0.002, -2.38)
	add_child(_fluff)


func _tool_spot(model: Node3D, size: Vector3, describe: Callable, use: Callable) -> Hotspot:
	var spot := Hotspot.make(size, describe, use)
	spot.position.y = size.y * 0.5
	spot.visual = func() -> Node3D: return model
	model.add_child(spot)
	return spot


func _build_shelf() -> void:
	for level in SHELF_LEVELS:
		_solid(Vector3(0.45, 0.03, SHELF_LENGTH), Vector3(SHELF_X, level - 0.015, SHELF_Z))
	for side: float in [-1.0, 1.0]:
		_solid(Vector3(0.45, 1.95, 0.04), Vector3(SHELF_X, 0.975, SHELF_Z + side * (SHELF_LENGTH * 0.5 + 0.02)))
	Build3D.label(self, "PARTS SHELF", Vector3(-3.47, 2.45, SHELF_Z), 0.1).rotation_degrees.y = 90.0


## With a part in hand the whole shelf front is one big target.
func _build_return_spot() -> void:
	return_spot = Hotspot.make(Vector3(0.08, 1.9, SHELF_LENGTH),
		func() -> String: return "" if sim.held == "" else Lang.t("Put %s back", [PartDB.display_name(sim.held)]),
		func() -> String: return sim.shelve())
	return_spot.position = Vector3(SHELF_X + 0.28, 0.95, SHELF_Z)
	add_child(return_spot)


func _build_desk() -> void:
	_solid(Vector3(0.9, BENCH_TOP, 2.0), Vector3(3.0, BENCH_TOP * 0.5, -0.6))
	var station := _garage_model("workstation", DESK_AT)
	station.rotation_degrees.y = -90.0
	chair = _garage_model("chair", CHAIR_AT)
	chair.rotation.y = CHAIR_TURN
	_screen = StationScreen.new()
	add_child(_screen)
	_screen.setup(sim)
	var picture := StandardMaterial3D.new()
	picture.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	picture.albedo_color = Color(1.35, 1.35, 1.35) # The tone mapping darkens it.
	picture.albedo_texture = _screen.get_texture()
	for mesh: MeshInstance3D in station.find_children("*", "MeshInstance3D", true, false):
		for i in mesh.mesh.get_surface_count():
			if mesh.mesh.surface_get_material(i).resource_name == "screen":
				mesh.set_surface_override_material(i, picture)
	# The fans behind the glass are the same ones the shop sells.
	var tower := Node3D.new()
	tower.position = TOWER_AT
	tower.rotation_degrees.y = TOWER_TURN
	station.add_child(tower)
	for place: Array in TOWER_FANS:
		var fan := Node3D.new()
		tower.add_child(fan)
		var model := Build3D.part(fan, "fan_halo_120")
		model.position = -Build3D.bounds(fan).get_center()
		fan.position = place[0]
		fan.rotation_degrees.y = place[1]
	_tower_rotors = Build3D.rotors(tower)
	_bed = Build3D.model(self, "res://assets/models/blubi_bed.glb", BLUBI_BED, 90.0)
	Build3D.label(self, "COMPUTER", Vector3(3.47, 1.42, -0.6), 0.08).rotation_degrees.y = -90.0
	terminal_spot = Hotspot.make(Vector3(0.6, 0.5, 1.12),
		func() -> String: return "" if sim.held != "" else Lang.t("Use the computer"),
		func() -> String:
			terminal_requested.emit()
			return "")
	terminal_spot.position = Vector3(2.95, BENCH_TOP + 0.25, -0.6)
	add_child(terminal_spot)


## The middle of the computer's screen, which looks towards -X.
func screen_at() -> Vector3:
	return DESK_AT + Vector3(0.20, 0.306, -0.03)


func _solid(size: Vector3, at: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = at
	add_child(body)


## One display model and hotspot per distinct part, with a count.
func _refresh_shelf() -> void:
	var counts := {}
	var here := sim.moving.shelf(sim)
	for id in PartDB.all():
		var amount := here.count(id)
		if amount > 0:
			counts[id] = amount
	var key := str(counts)
	if key == _shelf_key:
		for spot: Hotspot in shelf_spots.values():
			spot.refresh()
		return
	_shelf_key = key
	shelf_spots.clear()
	for child in _shelf.get_children():
		_shelf.remove_child(child)
		child.queue_free()
	# Lay the parts out left to right, starting a new level when one is full. A crowded shelf shows them smaller, never under real size.
	var rows: Array[Array] = []
	var widths: Array[float] = []
	var pallet: Array[Array] = []
	var holders := {}
	for id: String in counts:
		var holder := Node3D.new()
		holder.rotation_degrees.y = 90.0
		_shelf.add_child(holder)
		holders[id] = holder
		var pose: Array = DISPLAY[PartDB.category(id)]
		var node := Build3D.part(holder, id)
		node.basis = Basis.from_euler(pose[0] * PI / 180.0) * Basis(Vector3.UP, deg_to_rad(pose[1]))
		Build3D.set_lit(node, false)
	var share := 1.0
	while share > 0.35:
		rows = [[]]
		widths = [0.0]
		pallet = []
		for id: String in counts:
			# In the holder's space X runs along the shelf and Z points at the player.
			var real := Build3D.bounds(holders[id])
			var standing: bool = PartDB.category(id) in ["node", "case"]
			var by := Build3D.grown(id, real.size.y, SHELF_LEVELS[0] - 0.03 if standing else SHELF_CLEAR)
			by = maxf(1.0, by * share)
			var size := real.size * by
			if standing:
				pallet.append([id, holders[id], size, by])
				continue
			if widths[-1] + size.x + SHELF_GAP > SHELF_LENGTH and rows.size() < SHELF_LEVELS.size():
				rows.append([])
				widths.append(0.0)
			rows[-1].append([id, holders[id], size, by])
			widths[-1] += size.x + SHELF_GAP
		if widths.max() <= SHELF_LENGTH:
			break
		share -= 0.08
	_roomy = share > 0.9
	for entry: Array in pallet + rows.reduce(func(all: Array, row: Array) -> Array: return all + row, []):
		var node := (entry[1] as Node3D).get_child(0) as Node3D
		node.scale = Vector3.ONE * float(entry[3])
		Build3D.stretch_lods(node, entry[3])
		var box := Build3D.bounds(entry[1])
		var center := box.get_center()
		node.position -= Vector3(center.x, box.position.y, center.z)
	for level in rows.size():
		var along := -widths[level] * 0.5
		for entry: Array in rows[level]:
			var size: Vector3 = entry[2]
			along += (size.x + SHELF_GAP) * 0.5
			# Fronts line up near the edge, so tall parts do not hide their neighbours.
			var middle := Vector3(SHELF_X + 0.2 - size.z * 0.5, SHELF_LEVELS[FILL_ORDER[level]], SHELF_Z - along)
			(entry[1] as Node3D).position = middle
			_add_shelf_spot(entry[0], int(counts[entry[0]]), entry[1], size)
			along += (size.x + SHELF_GAP) * 0.5
	# Servers and cases are bigger than the shelf, so they stand on the floor under it.
	for i in pallet.size():
		var size: Vector3 = pallet[i][2]
		var middle := Vector3(maxf(-3.47 + size.z * 0.5, -2.93), 0.01, SHELF_Z + SHELF_LENGTH * 0.5 - 0.35 - i * 0.62)
		(pallet[i][1] as Node3D).position = middle
		_add_shelf_spot(pallet[i][0], int(counts[pallet[i][0]]), pallet[i][1], size)


## Name tag and hotspot of a stored part. `size` is in the holder's space: X along the shelf, Z toward the player.
func _add_shelf_spot(id: String, amount: int, holder: Node3D, size: Vector3) -> void:
	var short := PartDB.display_name(id)
	for suffix: String in [" GPU", " CPU", " RAM", " SSD", " PSU", " Board", " Cooler", " Fan", " Card", " Case"]:
		short = short.trim_suffix(suffix)
	var tag := Build3D.label(holder, short + ("  x%d" % amount if amount > 1 else ""), Vector3.ZERO, 0.027 if _roomy else 0.021)
	if holder.position.y < 0.1:
		tag.position = Vector3(0, size.y + 0.03, size.z * 0.5 + 0.03)
	else:
		tag.position = Vector3(0, -0.015, SHELF_X + 0.228 - holder.position.x)
	var target := size.max(Vector3(0.04, 0.05, 0.05)) + Vector3(0.02, 0, 0)
	var spot := Hotspot.make(target,
		func() -> String: return "" if sim.held != "" else Lang.t("Pick up %s  (%s)", [PartDB.display_name(id), PartDB.specs(id)]).replace("  ()", ""),
		func() -> String: return sim.take(id))
	spot.position.y = target.y * 0.5
	var model := holder.get_child(0) as Node3D
	spot.visual = func() -> Node3D: return model if is_instance_valid(model) else null
	holder.add_child(spot)
	spot.refresh()
	shelf_spots[id] = spot
