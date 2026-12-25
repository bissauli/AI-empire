class_name MovingView
extends Node3D
## Moving day as it is seen: the truck, who carries what and the pile that grows in it. Sim.moving decides everything;
## here the paths get round, those who come and go keep to their right, and nothing appears out of nowhere.

signal boarding ## The player gets in. Main takes it from there.

enum {AWAY, COMING, HERE, LEAVING}

const BOX := Vector3(0.46, 0.32, 0.36)
const PARKED := Vector3(0.45, 0.0, 6.1)
const AXLES: Array[float] = [-1.86, 1.76]
const RADIUS := 0.38
const TRACK := 0.90
const CAB_DOOR := Vector3(-1.45, 0.0, 4.75)
const CART_AT := Vector3(1.75, 0.0, 4.62) ## Where the trolley waits, along the truck.
const DECK := 0.221
const DECK_Z := -0.72
const HINGE := Vector3(0.0, 0.554, -1.055) ## Of the ramp, in the truck.
const RAMP_UP := 2.10 ## Radians it turns to close.
const RACK_SLOTS := 2
const LANE := 0.32 ## Metres that each one keeps to her right.
const REST_LANE := 0.55 ## Whoever goes to her waiting place walks this far from those who already wait, on the road.
const ROUND := 0.4 ## Metres before and after a corner where the turn is shared out.
const GRAIN := 0.12 ## Metres between the points of a path.
const BODY := 0.20
const FLIGHT := 0.45 ## Seconds from one pair of hands to the next place.
const PATIENCE := 4.0 ## Seconds that somebody waits for whoever is in her way.
const NEAR := 0.72
## Where each box is packed and unpacked, beside its thing and the feet of who takes it: [middle of its base, yaw in degrees].
const BOX_AT := {
	"pc": [Vector3(-0.20, 0.0, -1.70), 0.0], "tools": [Vector3(1.22, 0.0, -1.70), 0.0], "router": [Vector3(2.28, 0.0, 0.56), -90.0],
	"bed": [Vector3(2.30, 0.0, -1.84), -90.0], "fan:0": [Vector3(1.62, 0.0, -1.18), 0.0], "fan:1": [Vector3(-1.90, 0.0, -2.15), 0.0],
}

static var _truck_meshes: Array[ArrayMesh] = [] ## The truck without its ramp, and the ramp.

var hiyori: Courier
var spots: Array[Hotspot] = [] ## One for each load, where it is packed.
var truck_spot: Hotspot
var _garage: Garage
var _sim: GameSim
var _state := AWAY
var _time := 0.0
var _truck := Node3D.new()
var _wheels: Array[Node3D] = []
var _ramp: Node3D
var _ramp_down := 0.0
var _solids: Array[CollisionShape3D] = []
var _solid := false
var _things: Array[Dictionary] = [] ## {load, node, where, from, t, hand}
var _boxes: Array[int] = [] ## What is in the truck, in the order of its slots.
var _racks: Array[int] = []
var _box_slots: Array[Transform3D] = []
var _pallet: Node3D
var _carts: Array[Dictionary] = [] ## {node, who, from, t}
var _ghost := MeshInstance3D.new()
var _paths := {} ## who -> {path, points, long}
var _waited := {} ## who -> seconds with somebody in her way
var _going := {} ## who -> seconds left of not minding
var _frames := 0
var _early := false ## The move was already on when this view was made.
var _stage := ""
var _dirty := true
var _query := PhysicsShapeQueryParameters3D.new()


func setup(garage: Garage) -> void:
	_garage = garage
	_sim = garage.sim
	_build_truck()
	_garage.traffic.append(_truck)
	_ghost.mesh = BoxMesh.new()
	(_ghost.mesh as BoxMesh).size = BOX * 1.04
	_ghost.material_override = Build3D.material(BenchView.GHOST)
	_ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ghost.visible = false
	add_child(_ghost)
	var body := CylinderShape3D.new()
	body.radius = BODY
	body.height = 1.0
	_query.shape = body
	_query.collision_mask = 1
	_sim.changed.connect(func() -> void: _dirty = true)
	if _sim.moving.busy():
		if _sim.moving.stage == "coming":
			_state = COMING
		else:
			_park()
			_early = true
			_ramp_down = 1.0
			_load_up()
			for i in _things.size():
				_put(i, _where(i), true)
			_meet_hiyori(_sim.moving.helpers[Moving.COURIER].at)
	_stage = _sim.moving.stage


## The truck, or Hiyori, is still here.
func in_street() -> bool:
	return _state != AWAY


func guide_spot(target: String) -> Hotspot:
	var stage := _sim.moving.stage
	if not stage in ["loading", "ready", "unloading"]:
		return null
	var held := _held()
	if target == "truck" or stage == "ready" or (stage == "loading") == (held >= 0):
		return truck_spot if truck_spot.describe.call() != "" else null
	var index := held if held >= 0 else _next_box()
	return spots[index] if index >= 0 and index < spots.size() else null


# --- Models ---

static func make_box(parent: Node, title: String) -> Node3D:
	var box := Garage.dressed(parent, "moving_box")
	var tall := minf(0.056, 0.40 / maxf(title.length(), 1.0))
	Build3D.label(box, title, Vector3(0.0, -0.010, 0.1812), tall)
	return box


## Only what is seen of something, without what makes it work: a rack with its servers, or the cooling unit.
static func picture(parent: Node, of: Node3D) -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	for mesh: MeshInstance3D in of.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null:
			continue
		var copy := MeshInstance3D.new()
		copy.mesh = mesh.mesh
		copy.transform = Build3D.relative(of, mesh)
		copy.material_override = mesh.material_override
		copy.visibility_range_begin = mesh.visibility_range_begin
		copy.visibility_range_end = mesh.visibility_range_end
		for i in mesh.mesh.get_surface_count():
			copy.set_surface_override_material(i, mesh.get_surface_override_material(i))
		root.add_child(copy)
	return root


## Two belts round something heavy.
static func _strap(root: Node3D, box: AABB) -> void:
	for y: float in [0.30, 0.72]:
		for side: float in [-1.0, 1.0]:
			var middle := box.get_center()
			var at := Vector3(middle.x, box.position.y + box.size.y * y, middle.z)
			Build3D.box(root, Vector3(box.size.x + 0.016, 0.05, 0.006), at + Vector3(0, 0, side * (box.size.z * 0.5 + 0.005)), Color("f0a24a"))
			Build3D.box(root, Vector3(0.006, 0.05, box.size.z + 0.016), at + Vector3(side * (box.size.x * 0.5 + 0.005), 0, 0), Color("f0a24a"))


## The ramp is part of the truck's mesh: it is taken out once, so that it can close.
static func _split(mesh: ArrayMesh) -> void:
	if not _truck_meshes.is_empty():
		return
	_truck_meshes = [ArrayMesh.new(), ArrayMesh.new()]
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var is_ramp := PackedByteArray()
		is_ramp.resize(points.size())
		for v in points.size():
			var p := points[v]
			is_ramp[v] = 1 if p.z < -0.99 and p.y < 0.62 and absf(p.x) < 0.81 else 0
		var parts: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array()]
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for t in range(0, index.size(), 3):
			var a := index[t]
			var b := index[t + 1]
			var c := index[t + 2]
			var part := 0
			if is_ramp[a] and is_ramp[b] and is_ramp[c]:
				var stripe := maxf(points[a].z, maxf(points[b].z, points[c].z)) < -1.070 and minf(points[a].z, minf(points[b].z, points[c].z)) > -1.080 # On the sill.
				part = 0 if stripe else 1
			parts[part].append_array([a, b, c])
		for part in 2:
			if parts[part].is_empty():
				continue
			arrays[Mesh.ARRAY_INDEX] = parts[part]
			_truck_meshes[part].add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			_truck_meshes[part].surface_set_material(_truck_meshes[part].get_surface_count() - 1, mesh.surface_get_material(s))


static func _dress(node: MeshInstance3D, mesh: ArrayMesh) -> void:
	node.mesh = mesh
	for i in mesh.get_surface_count():
		node.set_surface_override_material(i, Garage._surface(mesh.surface_get_material(i).resource_name))


func _build_truck() -> void:
	add_child(_truck)
	var body := Garage.dressed(_truck, "truck").find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	_split(body.mesh as ArrayMesh)
	_dress(body, _truck_meshes[0])
	_ramp = Node3D.new()
	_ramp.position = HINGE
	_truck.add_child(_ramp)
	var plate := MeshInstance3D.new()
	plate.position = -HINGE
	_dress(plate, _truck_meshes[1])
	_ramp.add_child(plate)
	for x in AXLES:
		for z: float in [-TRACK, TRACK]:
			_wheels.append(Garage.dressed(_truck, "truck_wheel", Vector3(x, RADIUS, z)))
	for side: float in [-1.0, 1.0]:
		var sign := Build3D.label(_truck, "HIYORI EXPRESS", Vector3(0.0, 2.65, side * 1.062), 0.27)
		sign.modulate = Color("8a3b0c")
		if side < 0.0:
			sign.rotation.y = PI
	var solid := StaticBody3D.new()
	_truck.add_child(solid)
	for piece: Array in [[Vector3(1.7, 2.9, 2.1), Vector3(-1.85, 1.45, 0.0)], [Vector3(1.7, 2.9, 2.1), Vector3(1.85, 1.45, 0.0)], [Vector3(2.0, 2.9, 1.85), Vector3(0.0, 1.45, 0.125)]]:
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		(shape.shape as BoxShape3D).size = piece[0]
		shape.position = piece[1]
		shape.disabled = true
		solid.add_child(shape)
		_solids.append(shape)
	truck_spot = Hotspot.make(Vector3(1.96, 1.75, 0.10), _describe_truck, _use_truck)
	truck_spot.position = Vector3(0.0, 1.45, -0.90)
	_truck.add_child(truck_spot)
	_truck.visible = false
	_truck.position = PARKED
	truck_spot.collision_layer = 0


## Boxes: along both shelves, and then in stacks on the floor from the back to the opening.
func _make_slots() -> void:
	_box_slots.clear()
	var racks := mini(_count("rack"), RACK_SLOTS)
	var cooling := _count("cooling") > 0
	for shelf: Array in [[1.274, 7], [1.934, 4]]:
		for i: int in shelf[1]:
			_box_slots.append(Transform3D(Basis(Vector3.UP, PI), Vector3(-0.72 + 0.48 * i, float(shelf[0]) + BOX.y * 0.5, 0.775)))
	for row in 3:
		var z := 0.34 - 0.38 * row
		for column in 7:
			var x := -0.75 + 0.48 * column
			if x + 0.23 > (0.50 if racks > 0 else 2.55) or cooling and x < -0.25:
				continue
			if row == 2 and x + 0.23 > 1.27: # The box over the wheel.
				continue
			for level in 5:
				_box_slots.append(Transform3D(Basis(Vector3.UP, PI), Vector3(x, 0.555 + BOX.y * (level + 0.5), z)))


func _count(kind: String) -> int:
	return _things.filter(func(thing: Dictionary) -> bool: return thing.load.kind == kind).size()


# --- The loads ---

func _load_up() -> void:
	for thing in _things:
		(thing.node as Node3D).queue_free()
	for spot in spots:
		spot.queue_free()
	_things.clear()
	spots.clear()
	_boxes.clear()
	_racks.clear()
	for i in _sim.moving.loads.size():
		var load: Dictionary = _sim.moving.loads[i]
		var node := Node3D.new()
		add_child(node)
		var thing := {"load": load, "node": node, "where": "", "from": Transform3D.IDENTITY, "t": 1.0, "half": BOX.y * 0.5}
		if load.cart:
			var of := _real(load)
			if not of.is_empty():
				var copy := picture(node, of[0])
				var box := Build3D.bounds(copy)
				_strap(copy, box)
				if load.kind == "cooling": # It stands on the middle of its base.
					copy.position = -Vector3(box.get_center().x, box.position.y, box.get_center().z)
				thing.half = 0.0
		else:
			make_box(node, load.title)
		_things.append(thing)
		var spot := Hotspot.make(BOX * 1.1, _describe.bind(i), _use.bind(i))
		if load.kind == "rack":
			spot.fit(Vector3(0.72, 2.0, 0.12), Vector3(0.0, 1.0, 0.62))
		elif load.kind == "cooling":
			spot.fit(Vector3(0.95, 1.7, 0.56), Vector3(0.0, 0.85, 0.0))
		spot.visual = func() -> Node3D: return node if is_instance_valid(node) else null
		add_child(spot)
		spot.global_transform = _place(i)
		spots.append(spot)
	_make_slots()
	if _pallet != null:
		_pallet.queue_free()
		_pallet = null
	if _count("rack") > 1: # What the second one lies on, as high as the box over the wheel.
		_pallet = Node3D.new()
		_truck.add_child(_pallet)
		for x: float in [0.70, 1.08, 2.40]:
			Build3D.box(_pallet, Vector3(0.12, 0.30, 0.50), Vector3(x, 0.705, -0.33), Color("b98a55"))
		Build3D.box(_pallet, Vector3(2.0, 0.035, 0.52), Vector3(1.55, 0.872, -0.33), Color("cfa06a"))
	_dirty = true


## What is really in the garage for a load, to copy it and to show it once it is in its place.
func _real(load: Dictionary) -> Array[Node3D]:
	var found: Array[Node3D] = []
	var id: String = load.id
	match str(load.kind):
		"rack": found.append(_garage.rack_node(int(id.get_slice(":", 1))))
		"pc": found.append(_garage.bench)
		"bed": found.append(_garage._bed)
		"shelf":
			for part: String in load.parts:
				var spot: Hotspot = _garage.shelf_spots.get(part)
				if spot != null and not spot.get_parent() in found:
					found.append(spot.get_parent() as Node3D)
		"loose":
			for uid: int in load.uids:
				if _garage.loose._shown.has(uid):
					found.append(_garage.loose._shown[uid].node)
		_:
			for name: String in _garage.loose._props:
				if str(LooseView.MOVES.get(name, name)) == id and (not _sim.loose.moved.has(name) or _sim.loose.at_home(_sim.loose.moved[name].pos)):
					found.append(_garage.loose._props[name].node)
	return found.filter(func(node: Node3D) -> bool: return node != null)


## Where load `index` is packed, or stands, in this home.
func _place(index: int) -> Transform3D:
	var load: Dictionary = _things[index].load
	var id: String = load.id
	var number := int(id.get_slice(":", 1))
	var packing := _sim.moving.stage in ["loading", "ready"]
	var stand := Moving.stand(id, _sim.home, packing)
	var face := Moving.facing(id, _sim.home, packing)
	match str(load.kind):
		"rack": return Places.rack_at(_sim.home, number)
		"cooling":
			var node := _real(load)
			return node[0].global_transform if not node.is_empty() else Transform3D(Basis.IDENTITY, Garage.COOLING_AT)
		"shelf":
			return Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-2.74, BOX.y * (_under(index, Moving.SHELF_STANDS.size()) + 0.5) + 0.002, stand.z))
		"loose":
			var at := stand + face * 0.42
			if packing:
				var piles := 1 if Places.hall(_sim.home) else Moving.PILES.size()
				return Transform3D(Basis(Vector3.UP, atan2(-face.x, -face.z)), at + Vector3(0, BOX.y * ((_under(index, piles) if piles > 1 else 0) + 0.5) + 0.002, 0))
			var high := 0.0
			for item in _sim.loose.items: # On top of what is already there.
				if absf(item.pos.x - at.x) < 0.45 and absf(item.pos.z - at.z) < 0.40:
					high = maxf(high, item.pos.y + _garage.loose.size_of(item).y)
			return Transform3D(Basis(Vector3.UP, Places.arrival_yaw(_sim.home)), Vector3(at.x, high + BOX.y * 0.5 + 0.004, at.z))
	return Transform3D(Basis(Vector3.UP, deg_to_rad(BOX_AT[id][1])), (BOX_AT[id][0] as Vector3) + Vector3(0, BOX.y * 0.5 + 0.002, 0))


## Boxes still under this one in its pile, while packing: the first to go are on top.
func _under(index: int, piles: int) -> int:
	if _sim.moving.stage != "loading":
		return 0
	var mine: Dictionary = _things[index].load
	var number := int(mine.id.get_slice(":", 1))
	var sum := 0
	for i in range(index + 1, _things.size()):
		var load: Dictionary = _things[i].load
		if load.kind == mine.kind and int(load.id.get_slice(":", 1)) % piles == number % piles and _where(i) == "place":
			sum += 1
	return sum


## "place", "player", "truck" or whose hands.
func _where(index: int) -> String:
	if not _sim.moving.busy() or index >= _sim.moving.loads.size():
		return "place"
	var load: Dictionary = _things[index].load
	if load.by == Moving.PLAYER:
		return Moving.PLAYER
	var helper: Dictionary = _sim.moving.helpers.get(load.by, {})
	if not helper.is_empty() and helper.loaded and helper.load == index:
		return load.by
	return "truck" if (_sim.moving.stage == "unloading") != bool(load.done) else "place"


func _host(who: String) -> Worker:
	return hiyori if who == Moving.COURIER else _garage.crew.workers.get(who)


func _goal(index: int) -> Transform3D:
	var thing := _things[index]
	var load: Dictionary = thing.load
	match str(thing.where):
		"place": return _place(index)
		"truck":
			if not load.cart:
				var slot := _boxes.find(index)
				return _truck.global_transform * (_box_slots[slot] if slot >= 0 and slot < _box_slots.size() else Transform3D(Basis.IDENTITY, Vector3(0.0, 1.0, 0.1)))
			if load.kind == "cooling":
				return _truck.global_transform * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-0.70, 0.555, 0.05))
			var second := _racks.find(index) > 0
			var lying := Basis(Vector3.FORWARD, Vector3.LEFT, Vector3.UP) # On its back, with its top towards the cab.
			return _truck.global_transform * Transform3D(lying, Vector3(2.53, 1.40 if second else 1.07, -0.36 if second else 0.23))
		Moving.PLAYER: return (thing.node as Node3D).global_transform
	var host := _host(thing.where)
	if host == null:
		return (thing.node as Node3D).global_transform
	if load.cart:
		for cart in _carts:
			if cart.who == thing.where:
				return (cart.node as Node3D).global_transform * Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, DECK, DECK_Z))
	return host.global_transform * Transform3D(Basis(Vector3.UP, PI), host.figure().cargo_at)


func _put(index: int, where: String, at_once: bool = false) -> void:
	var thing := _things[index]
	var node := thing.node as Node3D
	var pile := _racks if thing.load.kind == "rack" else _boxes
	if thing.where == "truck" and index in pile: # The last one of the pile takes its place.
		var last: int = pile.pop_back()
		if last != index:
			pile[pile.find(index)] = last
	if where == "truck" and thing.load.kind != "cooling":
		if at_once and _sim.moving.stage == "unloading":
			pile.insert(0, index) # What comes out first is on top.
		else:
			pile.append(index)
	if thing.where == Moving.PLAYER and is_inside_tree():
		var camera := get_viewport().get_camera_3d()
		if camera != null:
			node.global_transform = Transform3D(camera.global_basis.orthonormalized(), camera.global_transform * Vector3(0.2, -0.3, -0.6))
	thing.from = node.global_transform
	thing.where = where
	thing.t = 1.0 if at_once else 0.0
	node.scale = Vector3.ONE
	if at_once:
		node.global_transform = _goal(index)
	elif where == "place":
		Sfx.play("shelve", -16.0)
	elif where != Moving.PLAYER:
		Sfx.play("pickup", -18.0)


func _show_things(delta: float) -> void:
	var unloading := _stage != "loading" and _stage != "ready"
	for i in _things.size():
		var thing := _things[i]
		var where := _where(i)
		if thing.where != where:
			_put(i, where)
		var flying: bool = thing.t < 1.0
		thing.t = minf(1.0, float(thing.t) + delta / FLIGHT)
		var node := thing.node as Node3D
		if flying or not where in ["place", "truck"] or _state != HERE:
			var goal := _goal(i)
			var way := smoothstep(0.0, 1.0, float(thing.t))
			node.global_transform = (thing.from as Transform3D).interpolate_with(goal, way) if way < 1.0 else goal
			if not thing.load.cart:
				node.global_position.y += 0.18 * sin(PI * way)
		elif where == "truck": # Another one may have left its slot to it.
			node.global_transform = _goal(i)
		elif not unloading and thing.load.kind in ["shelf", "loose"]: # Or gone from under it.
			node.global_position = node.global_position.move_toward(_goal(i).origin, delta * 1.5)
		match where:
			Moving.PLAYER: node.visible = false
			"truck":
				var drawn := true
				if thing.load.kind == "rack":
					drawn = _racks.find(i) < RACK_SLOTS
				elif not thing.load.cart:
					drawn = _boxes.find(i) < _box_slots.size()
				node.visible = _truck.visible and (drawn or thing.t < 1.0)
			"place":
				node.visible = not thing.load.cart if not unloading else thing.t < 1.0
				if unloading:
					for real in _real(thing.load):
						real.visible = thing.t >= 1.0
					if flying and thing.t >= 1.0:
						_land(thing.load)
			_: node.visible = true
	if _pallet != null:
		_pallet.visible = _racks.size() > 1


## The box opens and what it brought drops into its place.
func _land(load: Dictionary) -> void:
	for real in _real(load):
		var high := real.position.y
		real.position.y = high + 0.09
		real.create_tween().tween_property(real, "position:y", high, 0.38).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)


# --- What the player does ---

func _held() -> int:
	return int(_sim.loose.carried.id) if _sim.loose.carried.get("kind", "") == "moving" else -1


func _next_box() -> int:
	for i in _sim.moving.loads.size():
		var load: Dictionary = _sim.moving.loads[i]
		if not load.cart and not load.done and load.by == "":
			return i
	return -1


func _describe(index: int) -> String:
	if index >= _sim.moving.loads.size():
		return ""
	var load: Dictionary = _sim.moving.loads[index]
	if _sim.moving.stage == "unloading":
		return Lang.t("Leave %s here", [load.title]) if _held() == index else ""
	if _sim.moving.stage != "loading" or load.done or load.gone or _sim.hands_full():
		return ""
	if load.cart:
		return "!" + Lang.t("Too heavy: leave it to Hiyori.")
	return Lang.t("Carry %s to the truck", [load.title]) if load.by == "" else ""


func _use(index: int) -> String:
	return _sim.moving.drop(_sim) if _sim.moving.stage == "unloading" else _sim.moving.take(index, _sim)


func _describe_truck() -> String:
	match _sim.moving.stage:
		"loading": return Lang.t("Put it in the truck") if _held() >= 0 else ""
		"ready": return Lang.t("Get in: %s", [Lang.t(Places.LIST[_sim.moving.to].name)])
		"unloading":
			var next := _next_box()
			return Lang.t("Take %s", [_sim.moving.loads[next].title]) if next >= 0 and not _sim.hands_full() else ""
	return ""


func _use_truck() -> String:
	match _sim.moving.stage:
		"loading": return _sim.moving.drop(_sim)
		"ready":
			boarding.emit()
			return ""
	return _sim.moving.take(_next_box(), _sim)


# --- The truck ---

func _way_in() -> float:
	return DeliveryView.ARCH_IN - Places.x(_sim.home) - PARKED.x


func _park() -> void:
	_state = HERE
	_time = 0.0
	_truck.visible = true
	_truck.position = PARKED


func _roll_to(x: float) -> void:
	for wheel in _wheels:
		wheel.rotate_z((_truck.position.x - x) / RADIUS)
	_truck.position = Vector3(x, 0.0, PARKED.z)


func _drive(delta: float) -> void:
	_time += delta
	match _state:
		AWAY:
			if _stage == "coming":
				if _garage.delivery.state != DeliveryView.AWAY:
					_sim.moving.delay() # The van has to leave first.
				else:
					_state = COMING
					_truck.position.x = PARKED.x + _way_in()
			elif _sim.moving.busy():
				_park()
		COMING:
			if _stage == "coming":
				var far := DeliveryView.road(_sim.moving._left)
				_truck.visible = far < _way_in()
				_roll_to(PARKED.x + far)
			else:
				_park()
				Sfx.play("door", -8.0)
				if _sim.moving.busy():
					_meet_hiyori(CAB_DOOR)
		HERE:
			_ramp_down = move_toward(_ramp_down, 1.0 if _sim.moving.busy() else 0.0, delta / 0.8)
			if not _sim.moving.busy() and hiyori == null and _ramp_down <= 0.0 and _things.is_empty():
				_state = LEAVING
				_time = 0.0
				Sfx.play("door", -10.0)
			elif _stage == "coming":
				_sim.moving.delay()
		LEAVING:
			if _stage == "coming":
				_sim.moving.delay()
			_roll_to(PARKED.x - DeliveryView.road(_time))
			if _truck.position.x < DeliveryView.ARCH_OUT - Places.x(_sim.home):
				_truck.visible = false
				_state = AWAY
	_ramp.rotation.x = RAMP_UP * (1.0 - smoothstep(0.0, 1.0, _ramp_down))
	_solid = _state == HERE and (_solid or DeliveryView.clear_of(get_viewport().get_camera_3d(), PARKED, Vector2(3.1, 1.45)))
	for shape in _solids:
		shape.disabled = not _solid


func _meet_hiyori(at: Vector3) -> void:
	if hiyori != null:
		return
	hiyori = Courier.new()
	_garage.crew.add_child(hiyori)
	hiyori.setup(Moving.COURIER, _garage, at, at + Vector3.FORWARD)


func _process(delta: float) -> void:
	_frames += 1
	var stage := _sim.moving.stage
	if stage != _stage:
		_stage = stage
		_paths.clear()
		_dirty = true
		if stage == "loading":
			_load_up()
			for i in _things.size():
				_put(i, "place", true)
				var node := _things[i].node as Node3D
				node.create_tween().tween_property(node, "scale", Vector3.ONE, 0.3).from(Vector3.ONE * 0.05).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_drive(delta)
	_move_carts(delta)
	_show_things(delta)
	if stage == "" and not _things.is_empty() and _things.all(func(thing: Dictionary) -> bool: return thing.t >= 1.0 and thing.where == "place"):
		_load_nothing()
	if _dirty:
		_dirty = false
		for i in spots.size():
			if stage == "loading" and _things[i].load.kind in ["shelf", "loose"]: # Their piles go down.
				spots[i].global_transform = _place(i)
			spots[i].refresh()
		truck_spot.refresh()
		if _state != HERE:
			truck_spot.collision_layer = 0
	var held := _held()
	_ghost.visible = held >= 0 and stage == "unloading" and held < _things.size()
	if _ghost.visible:
		_ghost.global_transform = _place(held)
		_ghost.scale = Vector3.ONE * (1.0 + 0.03 * sin(Time.get_ticks_msec() * 0.005))


func _load_nothing() -> void:
	for thing in _things:
		(thing.node as Node3D).queue_free()
	for spot in spots:
		spot.queue_free()
	_things.clear()
	spots.clear()


# --- Those who carry ---

func leads(who: String) -> bool:
	return _sim.moving.helpers.has(who) or _stage == "coming" and _sim.crew.working(who, _sim)


## Says where everybody is, before they move. Called by CrewView each frame.
func lead(delta: float) -> void:
	var moving := _sim.moving
	if moving.stage == "coming":
		var i := 1
		for role: String in _sim.crew.hired:
			if _sim.crew.working(role, _sim) and _garage.crew.workers.has(role):
				var rest := Moving.REST + Moving.REST_STEP * i
				(_garage.crew.workers[role] as Worker).hasty = true
				(_garage.crew.workers[role] as Worker).send(rest, rest + Vector3.BACK)
				i += 1
		return
	if not moving.busy():
		if hiyori != null:
			_see_off()
		for worker: Worker in _garage.crew.workers.values():
			worker.hasty = false
		return
	var poses := {}
	for who: String in moving.helpers:
		if _host(who) != null:
			poses[who] = _pose(who)
	for who: String in poses:
		var worker := _host(who)
		var pose: Dictionary = poses[who]
		var helper: Dictionary = moving.helpers[who]
		worker.hasty = true
		if _early and _frames < 4: # A game loaded, or just out of the truck.
			worker.position = pose.at
			worker.rotation.y = atan2(-(pose.way as Vector3).x, -(pose.way as Vector3).z)
		var gap := Worker._flat((pose.at as Vector3) - worker.position).length()
		if gap > (0.6 if worker.led else 0.12): # She comes from somewhere else: the others go on and she catches up.
			worker.send(pose.at, (pose.at as Vector3) + (pose.way as Vector3))
			moving.hold(who)
			continue
		var task := "carry" if helper.loaded and not worker.pushing else "push" if worker.pushing else ""
		if _frames < 4 or pose.moving and (worker.off_course(pose.way) > 0.8 or _in_the_way(who, pose, poses, delta)):
			moving.hold(who)
		worker.follow(pose.at, pose.way, task, delta)
		if not pose.moving and helper.load >= 0:
			worker._aim = (pose.at as Vector3) + (pose.way as Vector3) * 0.7 - Vector3(0, 0.6, 0) # She looks at what she is picking up.


## She waves, gets in and the truck leaves.
func _see_off() -> void:
	if not hiyori.has_meta("leaving"):
		hiyori.set_meta("leaving", true)
		hiyori.hasty = false
		hiyori.cheer(3.0, true)
		hiyori.send(CAB_DOOR, CAB_DOOR + Vector3.BACK)
	elif hiyori.at_work() and not hiyori.pushing:
		hiyori.queue_free()
		hiyori = null
		Sfx.play("door", -8.0)


## Where somebody is and where she goes, with the corners round and each one on her side: {at, way, moving}.
func _pose(who: String) -> Dictionary:
	var helper: Dictionary = _sim.moving.helpers[who]
	if helper.steps.is_empty() or not helper.steps[0].has("path"):
		return {"at": helper.at, "way": helper.way, "moving": false}
	var made: Dictionary = _paths.get(who, {})
	var path: PackedVector3Array = helper.steps[0].path
	if made.is_empty() or made.path != path or made.early:
		made = _smooth(path)
		_paths[who] = made
	var s := clampf(helper.clock * Moving.SPEED, 0.0, made.long)
	var at := _along(made.points, s / made.long)
	var ahead := _along(made.points, minf(1.0, s / made.long + 0.002)) - _along(made.points, maxf(0.0, s / made.long - 0.002))
	return {"at": at, "way": ahead.normalized() if ahead.length() > 0.0001 else helper.way, "moving": true}


static func _along(points: PackedVector3Array, share: float) -> Vector3:
	var place := share * (points.size() - 1)
	var i := mini(int(place), points.size() - 2)
	return points[i].lerp(points[i + 1], place - i)


static func _at(path: PackedVector3Array, s: float) -> Vector3:
	for i in range(1, path.size()):
		var long := path[i].distance_to(path[i - 1])
		if s <= long and long > 0.001:
			return path[i - 1].lerp(path[i], s / long)
		s -= long
	return path[-1]


func _smooth(path: PackedVector3Array) -> Dictionary:
	var long := maxf(Moving._length(path), 0.01)
	var count := maxi(2, ceili(long / GRAIN) + 1)
	var middle := PackedVector3Array()
	for i in count:
		var s := long * i / (count - 1)
		var wide := minf(ROUND, minf(s, long - s))
		var sum := Vector3.ZERO
		for k in range(-4, 5):
			sum += _at(path, s + wide * k / 4.0) * (5.0 - absf(k))
		middle.append(sum / 25.0)
	var aside := PackedVector3Array()
	for i in count:
		var s := long * i / (count - 1)
		var way := (middle[mini(i + 1, count - 1)] - middle[maxi(i - 1, 0)]).normalized()
		var fade := smoothstep(0.0, 0.9, s) * smoothstep(0.0, 0.9, long - s)
		var off := way.cross(Vector3.UP) * LANE
		if middle[i].z > 3.95 and middle[i].x < Moving.RAMP.x - 0.1:
			off = Vector3(0, 0, REST_LANE if middle[i].x < -2.45 else 0.0)
		off *= fade
		while off.length() > 0.02 and not _is_free(middle[i] + off):
			off = off * 0.7 if off.length() > 0.08 else Vector3.ZERO
		aside.append(off)
	var points := PackedVector3Array()
	for i in count:
		var least := INF # Not more than what fits a little before and after.
		var sum := Vector3.ZERO
		for k in range(-3, 4):
			var other := aside[clampi(i + k, 0, count - 1)]
			sum += other * (4.0 - absf(k)) / 16.0
			least = minf(least, other.length())
		points.append(middle[i] + sum.limit_length(maxf(least, 0.0) + 0.03))
	points[0] = path[0]
	points[-1] = path[-1]
	return {"path": path, "points": points, "long": long, "early": _frames < 4}


func _is_free(at: Vector3) -> bool:
	_query.transform = Transform3D(Basis.IDENTITY, at + Vector3(0, 0.8, 0))
	return get_world_3d().direct_space_state.intersect_shape(_query, 4).all(func(hit: Dictionary) -> bool:
		return hit.collider is CharacterBody3D or hit.collider == _garage._door_block.get_parent())


## The player stands ahead of her, or somebody who goes the same way or has just stopped. She does not wait for ever.
func _in_the_way(who: String, pose: Dictionary, poses: Dictionary, delta: float) -> bool:
	_going[who] = float(_going.get(who, 0.0)) - delta
	var at: Vector3 = pose.at
	var way: Vector3 = pose.way
	var worker := _host(who)
	var reach := 1.75 if worker.pushing else NEAR
	var limit := 0.0
	var camera := get_viewport().get_camera_3d()
	if camera != null and _ahead(at, way, camera.global_position, reach, 0.45):
		limit = PATIENCE
	else:
		var mine := poses.keys().find(who)
		for other: String in poses:
			if other == who or not _ahead(at, way, poses[other].at, reach if poses[other].moving else NEAR, 0.38):
				continue
			var same: float = (poses[other].way as Vector3).dot(way)
			var first := poses.keys().find(other) < mine
			var gap := Worker._flat(at - Moving.RAMP).length() - Worker._flat((poses[other].at as Vector3) - Moving.RAMP).length()
			if at.z > 3.2 and absf(gap) > 0.02: # At the truck, whoever is there goes away before the next one comes.
				first = gap > 0.0
			if not poses[other].moving or same > 0.3 or first:
				limit = PATIENCE
	if limit == 0.0:
		_waited[who] = 0.0
		return false
	if _going[who] > 0.0:
		return false
	_waited[who] = float(_waited.get(who, 0.0)) + delta
	if _waited[who] > limit:
		_waited[who] = 0.0
		_going[who] = 1.0
		return false
	return true


static func _ahead(at: Vector3, way: Vector3, other: Vector3, reach: float, half: float) -> bool:
	var gap := Worker._flat(other - at)
	var along := gap.dot(way)
	return along > 0.05 and along < reach and (gap - way * along).length() < half


# --- The trolleys ---

## Whoever goes for something heavy takes one beside the truck, and leaves it there when she needs it no more.
func _move_carts(delta: float) -> void:
	for who: String in _sim.moving.helpers:
		var worker := _host(who)
		if worker == null:
			continue
		var helper: Dictionary = _sim.moving.helpers[who]
		var heavy: bool = helper.load >= 0 and _sim.moving.loads[helper.load].cart
		var by_truck := Worker._flat(worker.position - Moving.RAMP).length() < 0.6
		if heavy and not worker.pushing and (helper.loaded or by_truck):
			_take_cart(who, worker)
		elif worker.pushing and not heavy and by_truck:
			_leave_cart(who, worker)
	if hiyori != null and hiyori.pushing and not _sim.moving.busy() and hiyori.position.z > 3.3:
		_leave_cart(Moving.COURIER, hiyori)
	if _carts.is_empty() and _state == HERE and _sim.moving.busy():
		_add_cart()
	for cart in _carts:
		var node := cart.node as Node3D
		var worker := _host(cart.who) if cart.who != "" else null
		if cart.who != "" and worker == null: # She does not work here any more.
			cart.who = ""
			cart.from = node.global_transform
			cart.t = 0.0
		cart.t = minf(1.0, float(cart.t) + delta / FLIGHT)
		var goal := _cart_place(_carts.find(cart))
		if worker != null:
			goal = worker.global_transform * Transform3D(Basis.IDENTITY, worker.figure().cart_at - Vector3(0, 1.02, 0))
		node.global_transform = (cart.from as Transform3D).interpolate_with(goal, smoothstep(0.0, 1.0, cart.t)) if cart.t < 1.0 else goal
	if _state == HERE and not _sim.moving.busy() and hiyori == null or _state in [AWAY, LEAVING]:
		for cart in _carts:
			(cart.node as Node3D).queue_free()
		_carts.clear()


func _cart_place(index: int) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, -PI * 0.5), CART_AT + Vector3(0.12 * index, 0.0, -0.02 * index))


func _add_cart() -> Dictionary:
	var node := Garage.dressed(self, "cart")
	var cart := {"node": node, "who": "", "from": _cart_place(_carts.size()), "t": 1.0}
	node.global_transform = cart.from
	_carts.append(cart)
	return cart


func _take_cart(who: String, worker: Worker) -> void:
	var free: Array = _carts.filter(func(cart: Dictionary) -> bool: return cart.who == "")
	var cart: Dictionary = free[0] if not free.is_empty() else _add_cart()
	cart.who = who
	cart.from = (cart.node as Node3D).global_transform
	cart.t = 0.0
	worker.pushing = true


func _leave_cart(who: String, worker: Worker) -> void:
	worker.pushing = false
	for cart in _carts:
		if cart.who == who:
			cart.who = ""
			cart.from = (cart.node as Node3D).global_transform
			cart.t = 0.0
