class_name Rack
extends RefCounted
## The server rack: one switch, four server bays, and accelerator cards inside the 4U chassis.
## Slot names: "rack/switch", "rack/0".."rack/3", and "rack/0/2" for card 2 of server 0.
## Methods that can fail return "" on success or a plain-language reason.

const BAYS := 4
const CARDS := 4
const FEED_WATTS := 6000.0 ## The rack comes with its own power line.

var owned := false
var switch_id := ""
var nodes: Array[Dictionary] = []


func _init() -> void:
	for i in BAYS:
		nodes.append(_empty())


static func _empty() -> Dictionary:
	return {"id": "", "cards": ["", "", "", ""], "cabled": false, "on": false, "open": false}


static func is_slot(slot: String) -> bool:
	return slot.begins_with("rack/")


## Every slot of the rack, with parents before the cards they hold.
static func all_slots() -> Array[String]:
	var result: Array[String] = ["rack/switch"]
	for i in BAYS:
		result.append("rack/%d" % i)
		for card in CARDS:
			result.append("rack/%d/%d" % [i, card])
	return result


static func slot_category(slot: String) -> String:
	return "switch" if slot == "rack/switch" else "accel" if slot.count("/") == 2 else "node"


static func slot_name(slot: String) -> String:
	if slot == "rack/switch":
		return Lang.t("switch bay")
	var bits := slot.split("/")
	return Lang.t("server bay %d", [int(bits[1]) + 1]) if bits.size() == 2 else Lang.t("card slot %d", [int(bits[2]) + 1])


func node_of(slot: String) -> Dictionary:
	return nodes[int(slot.split("/")[1])]


func part_in(slot: String) -> String:
	if slot == "rack/switch":
		return switch_id
	var node := node_of(slot)
	return node.cards[int(slot.split("/")[2])] if slot.count("/") == 2 else node.id


func put(slot: String, id: String) -> void:
	if slot == "rack/switch":
		switch_id = id
	elif slot.count("/") == 2:
		node_of(slot).cards[int(slot.split("/")[2])] = id
	else:
		var node := _empty()
		node.id = id
		nodes[int(slot.split("/")[1])] = node


func can_install(slot: String, id: String) -> String:
	if not owned:
		return Lang.t("Buy the server rack first.")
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
	if slot == "rack/switch":
		for node in nodes:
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
	if nodes[index].id == "":
		return Lang.t("There is no server in that bay.")
	if switch_id == "":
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


func node_total(index: int, key: String) -> float:
	var node := nodes[index]
	var sum := PartDB.stat(node.id, key) if node.id != "" else 0.0
	for card: String in node.cards:
		if card != "":
			sum += PartDB.stat(card, key)
	return sum


## What the running part of the rack adds up to.
func total(key: String) -> float:
	var sum := 0.0
	for i in BAYS:
		if nodes[i].on:
			sum += node_total(i, key)
	if sum > 0.0 and switch_id != "" and key in ["watts", "heat"]:
		sum += PartDB.stat(switch_id, key)
	return sum


func online() -> int:
	return nodes.filter(func(node: Dictionary) -> bool: return node.on).size()


func to_dict() -> Dictionary:
	var parts := {}
	for slot in all_slots():
		if part_in(slot) != "":
			parts[slot] = part_in(slot)
	return {"owned": owned, "parts": parts, "cabled": nodes.map(func(node: Dictionary) -> bool: return node.cabled)}


## Replays the saved parts through the rules. False if they do not add up.
func load_dict(data: Dictionary) -> bool:
	owned = bool(data.get("owned", false))
	if not (data.get("parts") is Dictionary and data.get("cabled") is Array and data.cabled.size() == BAYS):
		return false
	for slot in all_slots():
		var id := str(data.parts.get(slot, ""))
		if id == "":
			continue
		if slot_category(slot) == "accel":
			node_of(slot).open = true
		if not PartDB.has(id) or can_install(slot, id) != "":
			return false
		put(slot, id)
	for i in BAYS:
		nodes[i].open = false
		nodes[i].cabled = bool(data.cabled[i]) and nodes[i].id != "" and switch_id != ""
	return true
