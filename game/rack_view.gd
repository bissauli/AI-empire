class_name RackView
extends Node3D
## One server rack: seats servers, slides the 4U chassis out on its rails and draws the patch cables.
## Everything is derived from sim.rack. The front faces +Z. Its own arrays go from bay 0 to 3; `first` is the number of
## its first bay among all the racks.

const FRONT := 0.3915 ## Plane the server fronts are bolted to.
const BASE := 0.09
const UNIT := 0.04445
const BAY_UNITS: Array[int] = [5, 10, 15, 20] ## Lowest rack unit of each server bay.
const SWITCH_UNIT := 25
const SLIDE := 0.62
const CARD_SEATS: Array[Vector3] = [Vector3(-0.170, 0.016, -0.667), Vector3(-0.108, 0.016, -0.667), Vector3(-0.046, 0.016, -0.667), Vector3(0.016, 0.016, -0.667)]
const PATCH_COLORS: Array[Color] = [Color("1f6fd0"), Color("e0a800"), Color("d8d8d8"), Color("c23a2a")]
const CARDS_NEAR := 6.0 ## Nor the cards and leads inside a chassis.
const SPIN_NEAR := 7.0 ## Farther than this nobody sees the fans turn.

var sim: GameSim
var frame := 0
var first := 0
var bay_spots: Array[Hotspot] = []
var panel_spots: Array[Hotspot] = []
var card_spots: Dictionary = {} ## slot -> Hotspot
var switch_spot: Hotspot
var whole_spot: Hotspot ## On its number: the whole rack on or off.
var _body: Node3D
var _numbered := false
var _shown := "?" ## What it showed at the last refresh: with many racks, only the one that changed is done again.
var _switch: Node3D
var _bays: Array[Dictionary] = [] ## {key, holder, open}
var _patches: Dictionary = {} ## bay -> Cable
var _ghosts: Array[Node3D] = []
var _ghost_key := ""


## `numbered`: with a sign on top, where there are many.
func setup(p_sim: GameSim, p_frame: int = 0, numbered: bool = false) -> void:
	sim = p_sim
	frame = p_frame
	first = frame * Rack.BAYS
	_numbered = numbered
	var socket := Rack.switch_slot(frame)
	switch_spot = _spot(Vector3(0.46, UNIT, 0.05), _describe_slot.bind(socket), _use_slot.bind(socket), _unit_at(SWITCH_UNIT) + Vector3(0, UNIT * 0.5, 0))
	switch_spot.visual = func() -> Node3D: return _switch
	if numbered:
		whole_spot = _spot(Vector3(0.24, 0.15, 0.05), _describe_whole, func() -> String: return sim.toggle_rack(frame), Vector3(0, 1.86, 0.43))
	for i in Rack.BAYS:
		_bays.append({"key": "", "holder": null, "open": false, "rotors": [] as Array[Node3D]})
		var body := _spot(Vector3.ONE * 0.1, _describe_bay.bind(i), _use_bay.bind(i), Vector3.ZERO)
		body.visual = holder.bind(i)
		bay_spots.append(body)
		panel_spots.append(_spot(Vector3.ONE * 0.05, _describe_panel.bind(i), _use_panel.bind(i), Vector3.ZERO))
		for card in Rack.CARDS:
			var slot := "rack/%d/%d" % [first + i, card]
			card_spots[slot] = _spot(Vector3(0.045, 0.12, 0.27), _describe_slot.bind(slot), _use_slot.bind(slot), Vector3.ZERO)


func holder(index: int) -> Node3D:
	return _bays[index].holder


## The hotspot of one of its slots, or null.
func spot_of(slot: String) -> Hotspot:
	if slot.begins_with("rack/switch"):
		return switch_spot
	return card_spots.get(slot) if slot.count("/") == 2 else bay_spots[int(slot.get_slice("/", 1)) - first]


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if not visible or camera == null or camera.global_position.distance_to(global_position) > SPIN_NEAR:
		return
	for i in Rack.BAYS:
		if sim.rack.nodes[first + i].on:
			Build3D.spin(_bays[i].rotors, delta)


func refresh() -> void:
	var here := sim.rack.owned and not sim.moving.away("rack:%d" % frame)
	var state := "%s %s %s %s %s" % [here, sim.rack.frames > frame and frame < sim.rack.live, sim.held, sim.rack.switches[frame], sim.rack.nodes.slice(first, first + Rack.BAYS)]
	if state == _shown:
		return
	_shown = state
	visible = here
	if sim.rack.owned and _body == null:
		_body = Build3D.part(self, "rack_corbel_n4")
		Build3D.set_lit(_body, true)
		Build3D.rotors(_body)
		if _numbered:
			Build3D.box(self, Vector3(0.16, 0.08, 0.006), Vector3(0, 1.86, 0.42), Color("f4f1ea"))
			Build3D.label(self, "%02d" % (frame + 1), Vector3(0, 1.86, 0.4245), 0.075)
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		# Stops short of the front, so it never hides the servers from the player's aim.
		box.size = Vector3(0.6, 2.0, 0.8)
		shape.shape = box
		shape.position = Vector3(0, 1.0, -0.05)
		body.add_child(shape)
		add_child(body)
	if (_switch != null) != (sim.rack.switches[frame] != ""):
		if _switch != null:
			_switch.free()
			_switch = null
		else:
			_switch = Build3D.part(self, sim.rack.switches[frame])
			_switch.position = _unit_at(SWITCH_UNIT)
	if _switch != null:
		Build3D.set_lit(_switch, true)
	for i in Rack.BAYS:
		_refresh_bay(i)
	_refresh_ghosts()
	for spot: Hotspot in bay_spots + panel_spots + card_spots.values() + [switch_spot, whole_spot]:
		if spot != null:
			spot.refresh()
	for body: StaticBody3D in find_children("*", "StaticBody3D", false, false):
		body.collision_layer = 1 if here else 0


func _refresh_bay(i: int) -> void:
	var node := sim.rack.nodes[first + i]
	var bay := _bays[i]
	var key := "%s%s" % [node.id, node.cards]
	var home := _unit_at(BAY_UNITS[i])
	if bay.key != key:
		bay.key = key
		if bay.holder != null:
			(bay.holder as Node).free()
			bay.holder = null
		if node.id != "":
			bay.holder = _build_node(node, i)
	var out := Vector3(0, 0, SLIDE if node.open else 0.0)
	var units := int(PartDB.stat(node.id, "units")) if node.id != "" else 4
	if bay.holder != null:
		var body: Node3D = bay.holder
		if bay.open != node.open and is_inside_tree():
			body.position = home + Vector3(0, 0, SLIDE) - out
			body.create_tween().tween_property(body, "position", home + out, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
			Sfx.play("slide_out" if node.open else "slide_in")
		else:
			body.position = home + out
		# Dark: not connected. Amber: ready. Full colour: running.
		Build3D.set_lit(body, node.on, Color("ff8a1e") if node.cabled else Color.BLACK)
		bay.rotors = Build3D.rotors(body)
	bay.open = node.open
	var height := units * UNIT
	bay_spots[i].position = home + out + Vector3(-0.035, height * 0.5, 0.0)
	bay_spots[i].fit(Vector3(0.40, height, 0.05), Vector3.ZERO)
	panel_spots[i].position = home + out + Vector3(0.19, height * 0.5, 0.005)
	panel_spots[i].fit(Vector3(0.05, height, 0.06), Vector3.ZERO)
	for card in Rack.CARDS:
		(card_spots["rack/%d/%d" % [first + i, card]] as Hotspot).position = home + out + CARD_SEATS[card] + Vector3(-0.02, 0.065, 0.045)
	# Patch lead from the server's front port, up the side combs, to its own switch port.
	if _patches.has(i):
		(_patches[i] as Node).free()
		_patches.erase(i)
	if node.cabled and _switch != null and bay.holder != null:
		var marker := (bay.holder as Node3D).find_child("PORT_net0", true, false) as Node3D
		var from := Transform3D(Basis.IDENTITY, home + out) * Build3D.relative(bay.holder, marker)
		var to := Cables.port(_switch, "PORT_net%02d" % (i * 3))
		var lane := 0.268 + 0.006 * i
		var cable := Cable.make({"from": from, "to": to, "plugs": ["rj45", "rj45"], "style": Cable.Style.ROUND, "cols": 1, "rows": 1, "pitch": 0.0, "radius": 0.0028,
			"colors": [PATCH_COLORS[i]], "neck": 0.02, "via": [Vector3(0.245, from.origin.y + 0.01, from.origin.z + 0.035), Vector3(lane, from.origin.y + 0.05, FRONT + 0.03),
			Vector3(lane, to.origin.y - 0.06, FRONT + 0.03), Vector3(0.235, to.origin.y + 0.002, FRONT + 0.055), Vector3(to.origin.x + 0.05, to.origin.y + 0.004 * i, FRONT + 0.06)] as Array[Vector3]})
		add_child(cable)
		_patches[i] = cable


## A chassis with its cards seated and their power leads connected.
func _build_node(node: Dictionary, index: int) -> Node3D:
	var root := Node3D.new()
	add_child(root)
	var chassis := Build3D.part(root, node.id)
	for card in Rack.CARDS:
		if node.cards[card] == "":
			continue
		var model := Build3D.part(root, node.cards[card])
		model.position = CARD_SEATS[card]
		var from := Cables.port(chassis, "PORT_gpu%d" % card)
		var to := Cables.port(model, "PORT_pwr0")
		root.add_child(Cable.make({"from": from, "to": to, "plugs": ["pcie8", "pcie8"], "style": Cable.Style.RIBBON, "cols": 4, "rows": 2, "pitch": Cables.PITCH, "radius": 0.0015,
			"colors": [Color("18181a"), Color("18181a"), Color("c8a400")], "via": [Vector3(from.origin.x - 0.01, from.origin.y + 0.02, from.origin.z + 0.05),
			from.origin.lerp(to.origin, 0.5) + Vector3(0, 0.035, 0.075), Vector3(to.origin.x + 0.012, to.origin.y + 0.012, to.origin.z + 0.05)] as Array[Vector3]}))
	for inside in root.get_children():
		if inside != chassis:
			for mesh: GeometryInstance3D in inside.find_children("*", "GeometryInstance3D", true, false) + ([inside] if inside is GeometryInstance3D else []):
				if mesh.visibility_range_end == 0.0:
					mesh.visibility_range_end = CARDS_NEAR
	var blank := BAY_UNITS[index] + int(PartDB.stat(node.id, "units"))
	while blank < BAY_UNITS[index] + 4:
		Build3D.part(root, "rack_blank").position.y = (blank - BAY_UNITS[index]) * UNIT
		blank += 1
	return root


## The held server or switch in the next free bay, or the held card in every open slot.
func _refresh_ghosts() -> void:
	var slots: Array[String] = []
	if sim.held != "" and sim.rack.owned:
		for slot in sim.rack.all_slots():
			if Rack.frame_of(slot) == frame and sim.rack.can_install(slot, sim.held) == "":
				slots.append(slot)
				if PartDB.category(sim.held) == "node":
					break
	var key := "%s%s" % [sim.held, slots]
	if key == _ghost_key:
		return
	_ghost_key = key
	for ghost in _ghosts:
		ghost.free()
	_ghosts.clear()
	for slot in slots:
		var ghost := Build3D.part(self, sim.held)
		Build3D.paint(ghost, Build3D.material(BenchView.GHOST))
		if Rack.slot_category(slot) == "switch":
			ghost.position = _unit_at(SWITCH_UNIT)
		elif Rack.slot_category(slot) == "node":
			ghost.position = _unit_at(BAY_UNITS[int(slot.split("/")[1]) - first])
		else:
			ghost.position = _unit_at(BAY_UNITS[int(slot.split("/")[1]) - first]) + Vector3(0, 0, SLIDE) + CARD_SEATS[int(slot.split("/")[2])]
		_ghosts.append(ghost)


func _unit_at(unit: int) -> Vector3:
	return Vector3(0, BASE + (unit - 1) * UNIT, FRONT)


func _spot(size: Vector3, describe: Callable, use: Callable, at: Vector3) -> Hotspot:
	var spot := Hotspot.make(size, describe, use)
	spot.title = func() -> String: return Lang.t("SERVER RACK")
	spot.position = at
	add_child(spot)
	return spot


## It stands where one lives and nobody is carrying it.
func _usable() -> bool:
	return visible and sim.rack.owned and frame < sim.rack.live


func _describe_whole() -> String:
	if not _usable() or sim.held != "":
		return ""
	var ready := range(first, first + Rack.BAYS).filter(sim.rack.ready)
	if ready.is_empty():
		return "!" + Lang.t("No server of this rack is ready: connect them first.") if range(first, first + Rack.BAYS).any(func(i: int) -> bool: return sim.rack.nodes[i].id != "") else ""
	return Lang.t("Switch the whole rack off") if ready.all(func(i: int) -> bool: return sim.rack.nodes[i].on) else Lang.t("Switch the whole rack on")


func _describe_slot(slot: String) -> String:
	if not _usable():
		return ""
	var id := sim.rack.part_in(slot)
	if sim.held == "":
		if id == "":
			return ""
		var stuck := sim.rack.can_remove(slot)
		if stuck != "":
			return "!%s: %s" % [PartDB.display_name(id), stuck] if Rack.slot_category(slot) == "switch" else ""
		return Lang.t("Remove %s", [PartDB.display_name(id)])
	if PartDB.category(sim.held) != Rack.slot_category(slot) or id != "" or sim.rack.can_install(slot, sim.held) != "":
		return ""
	return Lang.t("Install %s in the %s", [PartDB.display_name(sim.held), Rack.slot_name(slot)])


func _use_slot(slot: String) -> String:
	return sim.remove(slot) if sim.held == "" else sim.install(slot)


func _describe_bay(i: int) -> String:
	if not _usable():
		return ""
	var node := sim.rack.nodes[first + i]
	var slot := "rack/%d" % (first + i)
	if node.id == "":
		if sim.held == "" or PartDB.category(sim.held) != "node" or not _ghost_key.contains(slot):
			return ""
		return Lang.t("Mount %s here", [PartDB.display_name(sim.held)])
	var item := PartDB.display_name(node.id)
	if PartDB.stat(node.id, "bays") > 0.0:
		if node.on:
			return "!" + Lang.t("%s: turn it off to slide it out.", [item])
		return Lang.t("Slide %s back in", [item]) if node.open else Lang.t("Slide %s out", [item])
	if sim.held != "":
		return ""
	var stuck := sim.rack.can_remove(slot)
	return Lang.t("Take %s out", [item]) if stuck == "" else "!%s: %s" % [item, stuck]


func _use_bay(i: int) -> String:
	var slot := "rack/%d" % (first + i)
	if sim.rack.nodes[first + i].id != "" and PartDB.stat(sim.rack.nodes[first + i].id, "bays") > 0.0:
		return sim.toggle_node_open(first + i)
	return _use_slot(slot)


func _describe_panel(i: int) -> String:
	var node := sim.rack.nodes[first + i]
	if not _usable() or node.id == "":
		return ""
	if node.open:
		# With the chassis out, the panel is how an empty server leaves the rack.
		if sim.held == "":
			var stuck := sim.rack.can_remove("rack/%d" % (first + i))
			return Lang.t("Take %s out of the rack", [PartDB.display_name(node.id)]) if stuck == "" else "!" + stuck
		return ""
	if node.on:
		return Lang.t("Turn the server off")
	if node.cabled:
		return Lang.t("Turn the server on (%d W)", [int(sim.rack.node_total(first + i, "watts"))])
	return Lang.t("Connect power and network") if sim.rack.switches[frame] != "" else "!" + Lang.t("Install a network switch in the rack first.")


func _use_panel(i: int) -> String:
	var node := sim.rack.nodes[first + i]
	if node.open:
		return sim.remove("rack/%d" % (first + i))
	return sim.toggle_node_power(first + i) if node.on or node.cabled else sim.connect_node(first + i)
