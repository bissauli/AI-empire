class_name Rack
extends RefCounted
## The server racks: each frame has one switch, four server bays, and accelerator cards inside the 4U chassis.
## Bays are numbered through all the frames: frame * BAYS + bay. Slot names: "rack/0".."rack/3" for the servers of the
## first frame and "rack/4".. for the next, "rack/0/2" for card 2 of server 0, "rack/switch" and then "rack/switch<frame>".
## Methods that can fail return "" on success or a plain-language reason.

const BAYS := 4
const CARDS := 4
const FEED_WATTS := 6000.0 ## Each rack comes with its own power line.
const MOST := 16

var frames := 0: ## Bought.
	set(value):
		frames = clampi(value, 0, MOST)
		_grow()
var room := 1 ## How many fit where one lives.
var live: int: ## How many stand here. The rest stayed behind: off, without watts or rent.
	get:
		return mini(frames, room)
var owned: bool:
	get:
		return frames > 0
	set(value):
		frames = maxi(frames, 1) if value else 0
var switches: Array[String] = []
var switch_id: String: ## The first frame's.
	get:
		return switches[0]
	set(value):
		switches[0] = value
var nodes: Array[Dictionary] = []


func _init() -> void:
	_grow()


## There is always room for the first frame's parts, bought or not.
func _grow() -> void:
	while switches.size() < maxi(frames, 1):
		switches.append("")
		for i in BAYS:
			nodes.append(_empty())
	switches.resize(maxi(frames, 1))
	nodes.resize(switches.size() * BAYS)


static func _empty() -> Dictionary:
	return {"id": "", "cards": ["", "", "", ""], "cabled": false, "on": false, "open": false}


static func is_slot(slot: String) -> bool:
	return slot.begins_with("rack/")


static func switch_slot(frame: int) -> String:
	return "rack/switch" if frame == 0 else "rack/switch%d" % frame


static func frame_of(slot: String) -> int:
	var place := slot.get_slice("/", 1)
	return int(place.trim_prefix("switch")) if place.begins_with("switch") else int(place) / BAYS


## Every slot of the racks that stand here, with parents before the cards they hold.
func all_slots() -> Array[String]:
	return _slots(maxi(live, 1))


static func _slots(count: int) -> Array[String]:
	var result: Array[String] = []
	for frame in count:
		result.append(switch_slot(frame))
		for i in range(frame * BAYS, (frame + 1) * BAYS):
			result.append("rack/%d" % i)
			for card in CARDS:
				result.append("rack/%d/%d" % [i, card])
	return result


static func slot_category(slot: String) -> String:
	return "switch" if slot.begins_with("rack/switch") else "accel" if slot.count("/") == 2 else "node"


## Racks after the first say their number too.
static func slot_name(slot: String) -> String:
	var frame := frame_of(slot)
	var bits := slot.split("/")
	match slot_category(slot):
		"switch": return Lang.t("switch bay") if frame == 0 else Lang.t("rack %d, switch bay", [frame + 1])
		"accel": return Lang.t("card slot %d", [int(bits[2]) + 1]) if frame == 0 else Lang.t("rack %d, card slot %d", [frame + 1, int(bits[2]) + 1])
	var bay := int(bits[1]) % BAYS + 1
	return Lang.t("server bay %d", [bay]) if frame == 0 else Lang.t("rack %d, server bay %d", [frame + 1, bay])


func node_of(slot: String) -> Dictionary:
	return nodes[int(slot.split("/")[1])]


func part_in(slot: String) -> String:
	if frame_of(slot) >= switches.size():
		return ""
	if slot_category(slot) == "switch":
		return switches[frame_of(slot)]
	var node := node_of(slot)
	return node.cards[int(slot.split("/")[2])] if slot.count("/") == 2 else node.id


func put(slot: String, id: String) -> void:
	if slot_category(slot) == "switch":
		switches[frame_of(slot)] = id
	elif slot.count("/") == 2:
		node_of(slot).cards[int(slot.split("/")[2])] = id
	else:
		var node := _empty()
		node.id = id
		nodes[int(slot.split("/")[1])] = node


func can_install(slot: String, id: String) -> String:
	if not owned:
		return Lang.t("Buy the server rack first.")
	if frame_of(slot) >= live:
		return Lang.t("There is no rack there.")
	if PartDB.category(id) != slot_category(slot):
		return Lang.t("%s does not fit the %s.", [PartDB.display_name(id), slot_name(slot)])
	if part_in(slot) != "":
		return Lang.t("The %s is already occupied.", [slot_name(slot)])
	if slot_category(slot) == "accel":
		var node := node_of(slot)
		if int(slot.split("/")[2]) >= int(PartDB.stat(node.id, "bays") if node.id != "" else 0.0):
			return Lang.t("Only the 4U chassis takes cards.")
		if node.on:
			return Lang.t("Turn this server off first.")
		if not node.open:
			return Lang.t("Slide the server out first.")
	return ""


func can_remove(slot: String) -> String:
	if part_in(slot) == "":
		return Lang.t("Nothing to remove there.")
	if slot_category(slot) == "switch":
		var first := frame_of(slot) * BAYS
		for node in nodes.slice(first, first + BAYS):
			if node.cabled:
				return Lang.t("Servers are still connected to the switch.")
		return ""
	var node := node_of(slot)
	if node.on:
		return Lang.t("Turn this server off first.")
	if slot_category(slot) == "accel":
		return "" if node.open else Lang.t("Slide the server out first.")
	if node.cards != ["", "", "", ""]:
		return Lang.t("Take its cards out first.")
	return ""


## Pulling a server out of the rack disconnects it again.
func connect_node(index: int) -> String:
	if index >= live * BAYS or nodes[index].id == "":
		return Lang.t("There is no server in that bay.")
	if switches[index / BAYS] == "":
		return Lang.t("Install a network switch in the rack first.")
	nodes[index].cabled = true
	return ""


func toggle_open(index: int) -> String:
	var node := nodes[index]
	if PartDB.stat(node.id, "bays") < 1.0:
		return Lang.t("This server is sealed.")
	if node.on:
		return Lang.t("Turn this server off first.")
	node.open = not node.open
	return ""


func toggle_power(index: int) -> String:
	if index >= live * BAYS or nodes[index].id == "":
		return Lang.t("There is no server in that bay.")
	var node := nodes[index]
	if not node.on:
		if node.open:
			return Lang.t("Slide the server back in first.")
		if not node.cabled:
			return Lang.t("Connect its power and network first.")
	node.on = not node.on
	return ""


func all_off() -> void:
	for node in nodes:
		node.on = false


## Everything off and every lead out, as it travels.
func uncable() -> void:
	all_off()
	for node in nodes:
		node.cabled = false


## Connects every server that can be.
func cable_all() -> void:
	for i in live * BAYS:
		nodes[i].cabled = nodes[i].id != "" and switches[i / BAYS] != ""


## Whether it can be on: closed, and connected to its switch.
func ready(index: int) -> bool:
	return index < live * BAYS and nodes[index].id != "" and nodes[index].cabled and not nodes[index].open


func node_total(index: int, key: String) -> float:
	return _sum(index, key) if index < live * BAYS else 0.0


func _sum(index: int, key: String) -> float:
	var node := nodes[index]
	var sum := PartDB.stat(node.id, key) if node.id != "" else 0.0
	for card: String in node.cards:
		if card != "":
			sum += PartDB.stat(card, key)
	return sum


## What racks `first` to `last` - 1 would add up to with every server on, wherever they are.
func rated(key: String, first: int, last: int = MOST) -> float:
	var sum := 0.0
	for frame in range(first, mini(last, frames)):
		sum += PartDB.stat(switches[frame], key) if switches[frame] != "" else 0.0
		for i in range(frame * BAYS, (frame + 1) * BAYS):
			sum += _sum(i, key)
	return sum


## What the running part of the racks here adds up to, or of racks `first` to `last` - 1.
func total(key: String, first: int = 0, last: int = MOST) -> float:
	var sum := 0.0
	for frame in range(first, mini(last, live)):
		var running := 0.0
		for i in range(frame * BAYS, (frame + 1) * BAYS):
			if nodes[i].on:
				running += node_total(i, key)
		if running > 0.0 and switches[frame] != "" and key in ["watts", "heat"]:
			running += PartDB.stat(switches[frame], key)
		sum += running
	return sum


func online() -> int:
	var sum := 0
	for frame in live:
		sum += online_in(frame)
	return sum


func online_in(frame: int) -> int:
	if frame >= live:
		return 0
	return nodes.slice(frame * BAYS, (frame + 1) * BAYS).filter(func(node: Dictionary) -> bool: return node.on).size()


func to_dict() -> Dictionary:
	var parts := {}
	for slot in _slots(switches.size()):
		if part_in(slot) != "":
			parts[slot] = part_in(slot)
	return {"owned": owned, "frames": frames, "parts": parts, "cabled": nodes.map(func(node: Dictionary) -> bool: return node.cabled)}


## Replays the saved parts through the rules. False if they do not add up. `room` is set afterwards, by the place.
func load_dict(data: Dictionary) -> bool:
	# Saves from when there was a single rack say only whether it is owned.
	frames = int(data.get("frames", 1 if bool(data.get("owned", false)) else 0))
	if not (data.get("parts") is Dictionary and data.get("cabled") is Array and data.cabled.size() == nodes.size()):
		return false
	room = MOST
	for slot in _slots(switches.size()):
		var id := str(data.parts.get(slot, ""))
		if id == "":
			continue
		if slot_category(slot) == "accel":
			node_of(slot).open = true
		if not PartDB.has(id) or can_install(slot, id) != "":
			return false
		put(slot, id)
	for i in nodes.size():
		nodes[i].open = false
		nodes[i].cabled = bool(data.cabled[i]) and nodes[i].id != "" and switches[i / BAYS] != ""
	return true
