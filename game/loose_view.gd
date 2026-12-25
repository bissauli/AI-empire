class_name LooseView
extends Node3D
## Shows what was left around the garage (parts, their boxes, moved things), the bin, and where
## what is in the hands would land.

const BIN_AT := Vector3(1.35, 0.0, 2.72)
const SOLID := 4 ## Layer of the bodies that things can be stacked on. The player walks through them.
const CARD := Color("c79a63")
const FLAP := Color("d3a870")
const DARK := Color("8d653a")
const TAPE := Color("eadcb6")
const OPEN_ANGLE := 2.3
const FLAT_HIGH := 0.016

const MOVES := {"duster": "tools", "paste": "tools", "fan0": "fan:0", "fan1": "fan:1"} ## prop -> what the movers call it.

var sim: GameSim
var turn := 0.0 ## Extra turn of what is about to be put down, set with R.
var bin_spot: Hotspot
var spots := {} ## uid -> Hotspot
var _garage: Garage
var _shown := {} ## uid -> {node, state}
var _props := {} ## name -> {node, spot}
var _lid: Node3D
var _ghost := MeshInstance3D.new()
var _sizes := {} ## part id -> size lying down


func setup(garage: Garage) -> void:
	_garage = garage
	sim = garage.sim
	_build_bin()
	_ghost.mesh = BoxMesh.new()
	_ghost.material_override = Build3D.material(BenchView.GHOST)
	_ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ghost.visible = false
	add_child(_ghost)


## Where a thing thrown from the player's eyes comes to rest.
func landing(player: Player) -> Vector3:
	var at := player.camera.global_position
	var speed := player.camera.project_ray_normal(player.aim_point()) * 3.0 + Vector3(0, 1.0, 0)
	var space := get_world_3d().direct_space_state
	for i in 40:
		var next := at + speed * 0.05
		speed.y -= 9.8 * 0.05
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at, next, 1 | SOLID, [player.get_rid()]))
		if hit.is_empty():
			at = next
			continue
		if (hit.normal as Vector3).y >= 0.7:
			at = hit.position
			break
		# Off a wall: it falls from there.
		at = (hit.position as Vector3) + (hit.normal as Vector3) * 0.08
		speed = Vector3(0, minf(speed.y, 0.0), 0)
	var room := Loose.ROOM
	return at.clamp(room.position, room.end)


## The thrown thing flies from `from` to where the sim already has it.
func toss(name: String, from: Vector3) -> void:
	var node: Node3D = _props[name].node
	var to: Vector3 = sim.loose.moved[name].pos
	node.position = from
	var tween := node.create_tween()
	tween.tween_method(func(t: float) -> void:
		node.position = from.lerp(to, t) + Vector3(0, sin(t * PI) * 0.35, 0)
		node.rotation.x = t * TAU, 0.0, 1.0, 0.45)
	tween.tween_callback(func() -> void:
		node.rotation.x = 0.0
		Sfx.play("shelve", -6.0))


## Something from the floor flies from the hand: into the bin if it lands there.
func toss_mess(spot: int, node: Node3D, from: Vector3, to: Vector3) -> void:
	var binned := Vector2(to.x - BIN_AT.x, to.z - BIN_AT.z).length() < 0.34
	if binned:
		to = BIN_AT + Vector3(0, 0.5, 0)
		swallow()
	node.set_meta("tossed", true)
	node.visible = true
	var tween := node.create_tween()
	tween.tween_method(func(t: float) -> void:
		node.position = from.lerp(to, t) + Vector3(0, sin(t * PI) * 0.45, 0)
		node.rotation.x = t * TAU, 0.0, 1.0, 0.45)
	tween.tween_callback(func() -> void:
		node.rotation.x = 0.0
		node.remove_meta("tossed")
		Sfx.play("shelve", -6.0)
		if binned:
			sim.pick_up(spot)
		else:
			sim.miss_mess(spot, Vector2(to.x, to.z))
		_garage.refresh())


## A thing of the room that can be carried. `spot` may already do something; moving it is then the second action.
func add_prop(name: String, node: Node3D, spot: Hotspot, title: String = "") -> void:
	if spot == null:
		var box := Build3D.bounds(node)
		spot = Hotspot.make(box.size,
			func() -> String: return "" if sim.hands_full() else Lang.t("Move the %s", [Lang.t(title)]),
			func() -> String: return sim.move_prop(name))
		spot.position = box.get_center()
		spot.visual = func() -> Node3D: return node
		spot.title = func() -> String: return Lang.t(title).to_upper()
		node.add_child(spot)
	else:
		var was := spot.describe
		spot.describe = func() -> String:
			var text: String = was.call()
			if sim.hands_full():
				return "" if str(sim.loose.carried.get("id", "")) == name else text
			return Lang.t("%s  ·  R: move", [text.trim_prefix("!")]) if not text.begins_with("!") else "!" + Lang.t("%s  ·  R: move", [text.trim_prefix("!")])
	spot.other = func() -> String: return sim.move_prop(name)
	_props[name] = {"node": node, "spot": spot, "home": node.transform}


func refresh() -> void:
	for name: String in _props:
		var node: Node3D = _props[name].node
		var here: bool = not sim.loose.moved.has(name) or sim.loose.at_home(sim.loose.moved[name].pos)
		var away: bool = str(sim.loose.carried.get("id", "")) == name or sim.tool == name or here and sim.moving.away(MOVES.get(name, name))
		node.visible = not away
		if name in ["duster", "paste"] and not sim.loose.moved.has(name):
			node.transform = _props[name].home
		if sim.loose.moved.has(name):
			node.position = sim.loose.moved[name].pos
			node.rotation.y = sim.loose.moved[name].yaw
		for body: StaticBody3D in node.find_children("*", "StaticBody3D", true, false):
			body.collision_layer = 0 if away else 1
		if away:
			(_props[name].spot as Hotspot).collision_layer = 0
		else:
			(_props[name].spot as Hotspot).refresh()
	var alive := {}
	for item in sim.loose.items:
		alive[item.uid] = true
		_show(item)
	for uid: int in _shown.keys():
		if not alive.has(uid):
			(_shown[uid].node as Node3D).queue_free()
			_shown.erase(uid)
			spots.erase(uid)
	bin_spot.refresh()


func _show(item: Dictionary) -> void:
	var uid: int = item.uid
	var state := "%s %s %s" % [item.kind, item.id != "", item.open]
	var old: Dictionary = _shown.get(uid, {})
	if old.get("state", "") != state:
		var opening: bool = not old.is_empty() and item.kind == "box" and item.open and str(old.state) == "box true false"
		var flattening: bool = not old.is_empty() and item.kind == "flat"
		var node := Node3D.new()
		add_child(node)
		_shown[uid] = {"node": node, "state": state}
		var size := size_of(item)
		var model := build(node, item, opening)
		_add_touch(node, item, size, model)
		if flattening:
			# The box as it was folds down before the flat sheet takes its place.
			var gone: Node3D = old.node
			model.visible = false
			var fold := gone.create_tween()
			fold.tween_property(gone, "scale:y", 0.08, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			fold.tween_callback(func() -> void:
				model.visible = true
				gone.queue_free())
			for spot: Node in gone.find_children("*", "Area3D", true, false) + gone.find_children("*", "StaticBody3D", true, false):
				spot.queue_free()
		elif not old.is_empty():
			(old.node as Node3D).queue_free()
	var shown: Node3D = _shown[uid].node
	shown.position = item.pos
	shown.rotation.y = item.yaw
	shown.visible = not sim.moving.hides(uid)
	for body: StaticBody3D in shown.find_children("*", "StaticBody3D", true, false):
		body.collision_layer = SOLID if shown.visible else 0
	(spots[uid] as Hotspot).refresh()
	if not shown.visible:
		(spots[uid] as Hotspot).collision_layer = 0


func _add_touch(node: Node3D, item: Dictionary, size: Vector3, model: Node3D) -> void:
	var uid: int = item.uid
	var reach := size.max(Vector3(0.07, 0.07, 0.07))
	var spot := Hotspot.make(reach,
		func() -> String: return _prompt(uid),
		func() -> String: return _act(uid))
	spot.title = func() -> String:
		var index := sim.loose.index_of(uid)
		return "" if index < 0 or sim.loose.items[index].id == "" else Lang.t(PartDB.display_name(sim.loose.items[index].id))
	spot.position.y = reach.y * 0.5
	spot.visual = func() -> Node3D: return model if is_instance_valid(model) else null
	if item.kind == "box":
		spot.other = func() -> String: return sim.pick_loose(uid)
	node.add_child(spot)
	spots[uid] = spot
	var body := StaticBody3D.new()
	body.collision_layer = SOLID
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position.y = size.y * 0.5
	node.add_child(body)


func _prompt(uid: int) -> String:
	var index := sim.loose.index_of(uid)
	if index < 0:
		return ""
	var item := sim.loose.items[index]
	if sim.hands_full() and not (item.kind == "part" and sim.can_take_second(item.id)):
		return ""
	var name := "" if item.id == "" else PartDB.display_name(item.id)
	match item.kind:
		"part": return Lang.t("Pick up %s", [name])
		"flat": return Lang.t("Pick up the flat box")
	if not item.open:
		return Lang.t("Open the box: %s  ·  R: carry", [name])
	if item.id != "":
		return Lang.t("Take out the %s  ·  R: carry", [name])
	return Lang.t("Flatten the box  ·  R: carry")


func _act(uid: int) -> String:
	var index := sim.loose.index_of(uid)
	if index < 0:
		return ""
	var item := sim.loose.items[index]
	if item.kind != "box":
		return sim.pick_loose(uid)
	if not item.open:
		return sim.open_box(uid)
	return sim.unpack(uid) if item.id != "" else sim.flatten_box(uid)


# --- Models ---

## Turns a part onto its flattest side. Cases and servers stay standing.
func _lying(model: Node3D, id: String) -> void:
	if PartDB.category(id) in ["case", "node"]:
		return
	var size := Build3D.bounds(model.get_parent() as Node3D).size
	if size.x < size.y and size.x <= size.z:
		model.rotation.z = PI * 0.5
	elif size.z < size.y:
		model.rotation.x = -PI * 0.5


## A part lying down, centred, resting on y = 0 of a new child of `parent`.
func _part(parent: Node3D, id: String) -> Node3D:
	var holder := Node3D.new()
	parent.add_child(holder)
	var model := Build3D.grown_part(holder, id)
	Build3D.set_lit(model, false)
	_lying(model, id)
	var box := Build3D.bounds(holder)
	model.position -= Vector3(box.get_center().x, box.position.y, box.get_center().z)
	_sizes[id] = box.size
	return holder


func _part_size(id: String) -> Vector3:
	if not _sizes.has(id):
		var holder := _part(self, id)
		remove_child(holder)
		holder.queue_free()
	return _sizes[id]


## The inside of the box a part comes in. An empty box remembers no part, so all of those are one size.
func _box_size(id: String) -> Vector3:
	if id == "":
		return Vector3(0.42, 0.17, 0.31)
	var size := _part_size(id)
	return Vector3(size.x + 0.05, maxf(size.y * 0.75 + 0.02, 0.07), size.z + 0.05)


## What `item` takes up where it lies.
func size_of(item: Dictionary) -> Vector3:
	match item.kind:
		"part": return _part_size(item.id)
		"flat": return Vector3(0.60, FLAT_HIGH, 0.42)
	return _box_size(item.id)


## Builds the look of an item under `parent` and returns it. `animate` swings the flaps open.
func build(parent: Node3D, item: Dictionary, animate: bool = false) -> Node3D:
	if item.kind == "part":
		return _part(parent, item.id)
	var root := Node3D.new()
	parent.add_child(root)
	var size := size_of(item)
	if item.kind == "flat":
		Build3D.box(root, size, Vector3(0, size.y * 0.5, 0), CARD)
		for x: float in [-0.15, 0.0, 0.15]:
			Build3D.box(root, Vector3(0.004, 0.001, size.z), Vector3(x, size.y + 0.001, 0), FLAP)
		Build3D.box(root, Vector3(0.1, 0.001, 0.07), Vector3(0.06, size.y + 0.001, 0.04), TAPE)
		return root
	var w := size.x
	var h := size.y
	var d := size.z
	Build3D.box(root, Vector3(w, 0.008, d), Vector3(0, 0.004, 0), DARK)
	for side: float in [-1.0, 1.0]:
		Build3D.box(root, Vector3(w, h, 0.008), Vector3(0, h * 0.5, side * (d * 0.5 - 0.004)), CARD)
		Build3D.box(root, Vector3(0.008, h, d - 0.016), Vector3(side * (w * 0.5 - 0.004), h * 0.5, 0), CARD)
	if item.id != "":
		var part := _part(root, item.id)
		part.position.y = 0.008
		part.visible = item.open
	# [hinge, size of the flap, where the flap sits from its hinge, axis, open angle, delay]
	var across := minf(w * 0.5, d * 0.5)
	var flaps := [
		[Vector3(0, h + 0.004, d * 0.5), Vector3(w, 0.005, d * 0.5), Vector3(0, 0, -d * 0.25), "rotation:x", OPEN_ANGLE, 0.0],
		[Vector3(0, h + 0.004, -d * 0.5), Vector3(w, 0.005, d * 0.5), Vector3(0, 0, d * 0.25), "rotation:x", -OPEN_ANGLE, 0.08],
		[Vector3(w * 0.5, h - 0.002, 0), Vector3(across, 0.004, d - 0.01), Vector3(-across * 0.5, 0, 0), "rotation:z", -OPEN_ANGLE, 0.2],
		[Vector3(-w * 0.5, h - 0.002, 0), Vector3(across, 0.004, d - 0.01), Vector3(across * 0.5, 0, 0), "rotation:z", OPEN_ANGLE, 0.28],
	]
	for i in flaps.size():
		var flap: Array = flaps[i]
		var hinge := Node3D.new()
		hinge.name = "Flap%d" % i
		hinge.position = flap[0]
		root.add_child(hinge)
		Build3D.box(hinge, flap[1], flap[2], FLAP)
		if i < 2:
			Build3D.box(hinge, Vector3(0.05, 0.001, d * 0.5), (flap[2] as Vector3) + Vector3(0, 0.0032, 0), TAPE)
		if animate:
			hinge.create_tween().tween_property(hinge, flap[3], flap[4], 0.32).set_delay(flap[5]).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		elif item.open:
			hinge.set_indexed(NodePath(flap[3]), flap[4])
	return root


# --- The hands ---

## What is carried, small enough not to block the view.
func show_carried(hand: Node3D) -> void:
	var item := sim.loose.carried
	var holder := Node3D.new()
	hand.add_child(holder)
	var model: Node3D
	if item.kind == "moving":
		model = MovingView.make_box(holder, str(sim.moving.loads[int(item.id)].title))
	elif item.kind == "prop":
		# Node by node: copying it as an instance of its .glb loses track of the boxes added under it.
		model = (_props[item.id].node as Node3D).duplicate(Node.DUPLICATE_SIGNALS | Node.DUPLICATE_GROUPS | Node.DUPLICATE_SCRIPTS) as Node3D
		holder.add_child(model)
		model.position = Vector3.ZERO
		model.visible = true
		for extra: Node in model.find_children("*", "Area3D", true, false) + model.find_children("*", "StaticBody3D", true, false):
			extra.free()
	else:
		model = build(holder, item)
	var box := Build3D.bounds(holder)
	var fit := minf(1.0, 0.30 / maxf(box.size.x, maxf(box.size.y, box.size.z)))
	holder.basis = Basis.from_euler(Vector3(0.35, 0.3, 0.0)).scaled(Vector3.ONE * fit)
	holder.position = -(holder.basis * box.get_center()) + Vector3(0.02, -0.06, 0.0)


func _held_size() -> Vector3:
	if sim.held != "":
		return _part_size(sim.held)
	var item := sim.loose.carried
	if item.is_empty() or item.kind == "moving": # The movers' boxes are only left where they go.
		return Vector3.ZERO
	return Build3D.bounds(_props[item.id].node).size if item.kind == "prop" else size_of(item)


## Where the hands' load would land, seen from `camera` through `screen`, as {pos, yaw, height}; empty when nowhere.
## Shows the ghost there.
func aim(player: Player) -> Dictionary:
	_ghost.visible = false
	var size := _held_size()
	if size == Vector3.ZERO or not player.enabled:
		return {}
	var from := player.camera.global_position
	var way := player.camera.project_ray_normal(player.aim_point())
	var query := PhysicsRayQueryParameters3D.create(from, from + way * Player.REACH, 1 | SOLID, [player.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or (hit.normal as Vector3).y < 0.7:
		return {}
	var yaw := player.rotation.y + turn
	(_ghost.mesh as BoxMesh).size = size
	_ghost.position = hit.position + Vector3(0, size.y * 0.5, 0)
	_ghost.rotation.y = yaw
	_ghost.visible = true
	return {"pos": hit.position, "yaw": yaw, "height": size.y}


func hide_ghost() -> void:
	_ghost.visible = false


# --- The bin ---

func _build_bin() -> void:
	var bin := Node3D.new()
	bin.position = BIN_AT
	add_child(bin)
	var shell := CylinderMesh.new()
	shell.bottom_radius = 0.17
	shell.top_radius = 0.21
	shell.height = 0.55
	shell.cap_top = false
	var body := MeshInstance3D.new()
	body.mesh = shell
	body.position.y = 0.275
	var paint := Build3D.material(Color("4f7d5c")).duplicate() as StandardMaterial3D
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	body.material_override = paint
	bin.add_child(body)
	_lid = Node3D.new()
	_lid.position = Vector3(0, 0.56, 0.22) # Hinged at the back, by the door.
	bin.add_child(_lid)
	var cap := CylinderMesh.new()
	cap.top_radius = 0.22
	cap.bottom_radius = 0.22
	cap.height = 0.03
	var lid := MeshInstance3D.new()
	lid.mesh = cap
	lid.position.z = -0.22
	lid.material_override = Build3D.material(Color("3d6349"))
	_lid.add_child(lid)
	_garage._solid(Vector3(0.36, 0.55, 0.36), BIN_AT + Vector3(0, 0.275, 0))
	bin_spot = Hotspot.make(Vector3(0.46, 0.66, 0.46), _bin_prompt, _throw)
	bin_spot.title = func() -> String: return Lang.t("TRASH")
	bin_spot.position.y = 0.33
	bin_spot.visual = func() -> Node3D: return bin
	bin.add_child(bin_spot)


func _bin_prompt() -> String:
	if sim.tool.begins_with("mess"):
		return Lang.t("Throw it away")
	if sim.held != "" or sim.loose.carried.get("kind", "") in ["prop", "moving"]:
		return ""
	if sim.loose.carried.get("kind", "") == "flat":
		return Lang.t("Throw the box away")
	return "!" + Lang.t("Only flattened boxes go in the bin.")


func _throw() -> String:
	var reason := sim.pick_up(int(sim.tool.trim_prefix("mess"))) if sim.tool.begins_with("mess") else sim.throw_away()
	if reason == "":
		swallow()
	return reason


func swallow() -> void:
	var swing := _lid.create_tween()
	swing.tween_property(_lid, "rotation:x", 1.9, 0.2)
	swing.tween_interval(0.35)
	swing.tween_property(_lid, "rotation:x", 0.0, 0.25).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
