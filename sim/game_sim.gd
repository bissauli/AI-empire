class_name GameSim
extends RefCounted
## The whole game state and rules, with no scene-tree dependencies. Every player
## action is a method here that returns "" on success or a reason to show.

signal changed

const SAVE_VERSION := 1
const START_MONEY := 180.0
const STARTER: Array[String] = [
	"mobo_plinth_b1", "cpu_scrap_core", "cooler_stock", "ram_tally_4",
	"ssd_burrow_250", "gpu_varro_spark", "psu_hearth_300",
]
## The web demo hands over a finished-looking build and a choice of graphics card.
const DEMO_KIT: Array[String] = [
	"mobo_cinder_x6", "cpu_cinder_6", "cooler_cinder_halo", "ram_quill_24",
	"ssd_burrow_nvme", "gpu_verdant_v60", "gpu_cinder_c900", "psu_anvil_850",
]
const AMBIENT := 20.0
const THROTTLE_AT := 70.0
const SHUTDOWN_AT := 98.0
const BOX_FAN := {"price": 90.0, "watts": 45.0, "cooling": 70.0, "max": 2}
const CIRCUIT_UPGRADE_PRICE := 500.0
const RACK_PRICE := 1200.0
const COOLING_UNIT := {"price": 2500.0, "watts": 900.0, "cooling": 700.0}
const GRADES: Array[String] = ["F", "D", "C", "B", "A", "S"]
const PAY_FACTOR: Array[float] = [0.0, 0.1, 0.25, 0.5, 0.75, 1.0]
const MAX_STEPS_PER_TICK := 12
const DEMO_PACE := 0.35 ## The demo learns slowly enough to watch,
const DEMO_LOSS := 1.5 ## and stops by itself once the answers are learnt, not guessed.
## slot -> checklist label, in the order that always works.
const BUILD_ORDER := {
	"mobo": "Motherboard", "cpu": "Processor", "cooler": "Cooler", "ram0": "Memory",
	"ssd": "Storage", "gpu0": "Graphics card", "psu": "Power supply",
}

var money := START_MONEY
var inventory: Array[String] = STARTER.duplicate()
var held := ""
var rig := Rig.new()
var rack := Rack.new()
var demo := false
var plugged := false
var powered := false
var tripped := false
var door_open := false
var circuit_upgraded := false
var box_fans := 0
var cooling_unit := false
var temperature := AMBIENT
var models: Array[AIModel] = [TextModel.new(), VisionModel.new(), MazeModel.new()]
var active_model := 0
var training := false
var best: Dictionary = {} ## model id -> best exam score (0..5)

var _training_debt := 0.0
var _practice := [-1, 0] ## [model and step it was measured at, score]


static func new_demo() -> GameSim:
	var sim := GameSim.new()
	sim.demo = true
	sim.inventory = DEMO_KIT.duplicate()
	return sim


# --- Derived values ---

func circuit_limit() -> float:
	return (2400.0 if circuit_upgraded else 650.0) + (Rack.FEED_WATTS if rack.owned else 0.0)


func circuit_load() -> float:
	var load_w := box_fans * float(BOX_FAN.watts) + rack.total("watts")
	if cooling_unit:
		load_w += float(COOLING_UNIT.watts)
	if powered:
		load_w += rig.total("watts")
	return load_w


## Rig and servers together. Training runs on all of it.
func compute(key: String) -> float:
	return rig.total(key) + rack.total(key)


func throttle() -> float:
	return clampf(1.0 - (temperature - THROTTLE_AT) / 25.0 * 0.75, 0.25, 1.0)


## What is being earned right now: the AIs need the rig on, rented servers earn by themselves.
func earning() -> float:
	return (income_per_minute() if powered else 0.0) + rack.total("rent")


func income_per_minute() -> float:
	var sum := 0.0
	for model in models:
		sum += model.max_income * PAY_FACTOR[int(best.get(model.id, 0))]
	return sum


func model() -> AIModel:
	return models[active_model]


func training_blocker() -> String:
	if not powered:
		return "The rig is off."
	if compute("ram") < model().required_ram:
		return "Needs %d GB of RAM." % int(model().required_ram)
	if compute("tf") < model().required_tf:
		return "Needs %.1f TF of compute." % model().required_tf
	return ""


# --- Actions ---

func take(id: String) -> String:
	if held != "":
		return "Your hands are full."
	if not id in inventory:
		return "That part is not on the shelf."
	inventory.erase(id)
	held = id
	return _done()


func shelve() -> String:
	if held == "":
		return "You are not holding anything."
	inventory.append(held)
	held = ""
	return _done()


func part_in(slot: String) -> String:
	return rack.part_in(slot) if Rack.is_slot(slot) else rig.part_in(slot)


## Why the held part cannot go in `slot` right now, or "". An occupied slot swaps parts.
func install_blocker(slot: String) -> String:
	if held == "":
		return "Pick up a part first."
	if Rack.is_slot(slot):
		return rack.can_install(slot, held)
	if powered:
		return "Turn the rig off first."
	var old := rig.part_in(slot)
	if old == "":
		return rig.can_install(slot, held)
	if PartDB.category(held) != Rig.slot_category(slot):
		return "%s does not fit the %s." % [PartDB.display_name(held), Rig.SLOT_NAMES[slot]]
	var reason := rig.can_remove(slot)
	if reason == "":
		rig.slots[slot] = ""
		reason = rig.can_install(slot, held)
		rig.slots[slot] = old
	return reason


func install(slot: String) -> String:
	var reason := install_blocker(slot)
	if reason != "":
		return reason
	var old := part_in(slot)
	if Rack.is_slot(slot):
		rack.put(slot, held)
	else:
		rig.slots[slot] = held
	held = old
	return _done()


func remove(slot: String) -> String:
	if held != "":
		return "Your hands are full."
	var in_rack := Rack.is_slot(slot)
	if powered and not in_rack:
		return "Turn the rig off first."
	var reason := rack.can_remove(slot) if in_rack else rig.can_remove(slot)
	if reason != "":
		return reason
	held = part_in(slot)
	if in_rack:
		rack.put(slot, "")
	else:
		rig.slots[slot] = ""
	if slot == "psu":
		plugged = false
	return _done()


func connect_node(index: int) -> String:
	return _finish(rack.connect_node(index))


func toggle_node_open(index: int) -> String:
	return _finish(rack.toggle_open(index))


func toggle_node_power(index: int) -> String:
	if tripped and not rack.nodes[index].on:
		return "The breaker is tripped. Reset it at the panel."
	var reason := rack.toggle_power(index)
	if reason != "":
		return reason
	if circuit_load() > circuit_limit():
		_trip()
		return "The breaker tripped: too much load on this circuit."
	return _done()


func toggle_cable() -> String:
	if powered:
		return "Turn the rig off before unplugging it."
	if rig.part_in("psu") == "":
		return "There is no power supply to plug in."
	plugged = not plugged
	return _done()


func toggle_power() -> String:
	if powered:
		powered = false
		training = false
		return _done()
	if tripped:
		return "The breaker is tripped. Reset it at the panel."
	var reason := rig.missing_for_boot()
	if reason != "":
		return reason
	if not plugged:
		return "Plug the power cable into the wall."
	powered = true
	if circuit_load() > circuit_limit():
		_trip()
		return "The breaker tripped: too much load on this circuit."
	return _done()


func reset_breaker() -> String:
	if not tripped:
		return "The breaker is fine."
	if circuit_load() > circuit_limit():
		return "Still overloaded."
	tripped = false
	return _done()


func toggle_door() -> String:
	door_open = not door_open
	return _done()


func buy(id: String) -> String:
	if not PartDB.has(id):
		return "Unknown part."
	if not _pay(PartDB.price(id)):
		return "Not enough money."
	inventory.append(id)
	return _done()


func buy_box_fan() -> String:
	if box_fans >= int(BOX_FAN.max):
		return "No room for more box fans."
	if not _pay(float(BOX_FAN.price)):
		return "Not enough money."
	box_fans += 1
	if not tripped and circuit_load() > circuit_limit():
		_trip()
	return _done()


func buy_circuit_upgrade() -> String:
	if circuit_upgraded:
		return "Already installed."
	if not _pay(CIRCUIT_UPGRADE_PRICE):
		return "Not enough money."
	circuit_upgraded = true
	return _done()


func buy_rack() -> String:
	if rack.owned:
		return "You already have a rack."
	if not _pay(RACK_PRICE):
		return "Not enough money."
	rack.owned = true
	return _done()


func buy_cooling_unit() -> String:
	if cooling_unit:
		return "Already installed."
	if not _pay(float(COOLING_UNIT.price)):
		return "Not enough money."
	cooling_unit = true
	if not tripped and circuit_load() > circuit_limit():
		_trip()
	return _done()


func select_model(index: int) -> String:
	if index < 0 or index >= models.size():
		return "Unknown model."
	active_model = index
	_training_debt = 0.0
	return _done()


func set_training(enabled: bool) -> String:
	if enabled:
		var reason := training_blocker()
		if reason != "":
			return reason
	training = enabled
	return _done()


## Grades the active model. Returns {"error"} or {"results", "score", "grade"}.
func take_exam() -> Dictionary:
	var reason := training_blocker()
	if reason != "":
		return {"error": reason}
	var results := model().exam()
	var score := 0
	for result in results:
		score += 1 if result.passed else 0
	best[model().id] = maxi(score, int(best.get(model().id, 0)))
	_done()
	return {"error": "", "results": results, "score": score, "grade": GRADES[score]}


func tick(delta: float) -> void:
	_tick_thermals(delta)
	money += earning() / 60.0 * delta
	if not powered:
		return
	if training and training_blocker() == "":
		_training_debt += compute("tf") * model().pace * throttle() * delta * (DEMO_PACE if demo else 1.0)
		var count := mini(int(_training_debt), MAX_STEPS_PER_TICK)
		if count > 0:
			# Cap the backlog so a slow frame never snowballs.
			_training_debt = minf(_training_debt - count, float(MAX_STEPS_PER_TICK))
			model().train(count, clampf((temperature - THROTTLE_AT) / 30.0, 0.0, 0.6))
			if demo and model().loss < DEMO_LOSS and practice_score() == AIModel.EXAM_SIZE:
				training = false
				changed.emit()


## Exam questions the active AI would get right now.
func practice_score() -> int:
	var at := model().steps * models.size() + active_model
	if _practice[0] != at:
		_practice = [at, model().exam().filter(func(result: Dictionary) -> bool: return result.passed).size()]
	return _practice[1]


func objective() -> String:
	return guide().text


## The build as a checklist: [label, done]. The first pending entry is what guide() explains.
func checklist() -> Array[Array]:
	var steps: Array[Array] = []
	for slot: String in BUILD_ORDER:
		var filled := rig.total("ram") > 0.0 if slot == "ram0" else rig.part_in(slot) != ""
		steps.append([BUILD_ORDER[slot], filled])
	steps.append(["Plug it into the wall", plugged])
	steps.append(["Turn it on", powered])
	steps.append(["Train the first AI", int(best.get("autocomplete", 0)) > 0])
	return steps


## The next useful thing to do: {"text", "target"}. Targets are "shelf", "part:<id>", "slot:<slot>",
## "outlet", "power", "computer", "breaker", "bay:<n>" (a server's front), "panel:<n>" (its controls) or "".
func guide() -> Dictionary:
	if tripped:
		return _hint("Too much power was drawn. Reset the breaker.", "breaker")
	if held != "":
		return _guide_held()
	for slot: String in BUILD_ORDER:
		if rig.part_in(slot) != "" or (slot == "ram0" and rig.total("ram") > 0.0):
			continue
		var kind := Rig.slot_category(slot)
		var wrong := ""
		for id in inventory:
			if PartDB.category(id) == kind:
				var reason := rig.can_install(slot, id)
				if reason == "":
					if demo and slot == "gpu0":
						return _hint("Pick a graphics card: Verdant or Cinder, both work.", "part:" + id)
					return _hint("Pick up the %s." % PartDB.display_name(id) if demo else "Take the %s from the shelf." % PartDB.display_name(id), "part:" + id)
				wrong = reason
		if powered:
			return _hint("Turn the rig off to add the %s." % str(BUILD_ORDER[slot]).to_lower(), "power")
		return _hint(wrong if wrong != "" else "Buy a part at the computer: %s." % str(BUILD_ORDER[slot]).to_lower(), "computer")
	if not plugged:
		return _hint("Plug the rig into the wall outlet.", "outlet")
	if not powered:
		var problem := rig.missing_for_boot()
		return _hint(problem if problem != "" else "Press the power button.", "computer" if problem != "" else "power")
	if best.get("autocomplete", 0) == 0:
		return _hint("Go to the computer: train your first AI and test it.", "computer")
	if demo:
		return _hint("Your AI works. Try swapping the graphics card!", "")
	if best.get("maze", 0) < AIModel.EXAM_SIZE:
		return _hint("Earn money, upgrade, and get an S on Gen 3.", "")
	return _guide_rack()


func _guide_held() -> Dictionary:
	var item := PartDB.display_name(held)
	var slots: Array[String] = Rack.all_slots() if PartDB.category(held) in ["switch", "node", "accel"] else Rig.SLOTS
	var reason := ""
	for slot in slots:
		if (Rack.slot_category(slot) if Rack.is_slot(slot) else Rig.slot_category(slot)) != PartDB.category(held) or part_in(slot) != "":
			continue
		var blocker := install_blocker(slot)
		if blocker == "":
			return _hint("Put the %s in the %s." % [item, Rack.slot_name(slot) if Rack.is_slot(slot) else Rig.slot_title(slot, held)], "slot:" + slot)
		if blocker == "Slide the server out first.":
			return _hint(blocker, "bay:" + slot.split("/")[1])
		if reason == "":
			reason = blocker
	if reason == "Turn the rig off first.":
		return _hint(reason, "power")
	return _hint("%s Put it back." % reason if reason != "" else "Swap it with an installed part, or put it back.", "shelf")


func _guide_rack() -> Dictionary:
	if not rack.owned:
		return _hint("Next: buy a server rack at the computer.", "computer")
	if rack.switch_id == "":
		return _hint("Buy a network switch for the rack.", "computer") if not "prop_net_switch" in inventory else _hint("Take the network switch from the shelf.", "part:prop_net_switch")
	for i in Rack.BAYS:
		var node := rack.nodes[i]
		if node.id == "" or node.on:
			continue
		if node.open:
			return _hint("Add cards, then slide the server back in.", "bay:%d" % i)
		return _hint("Turn the server on." if node.cabled else "Connect the server's power and network.", "panel:%d" % i)
	if rack.online() == 0:
		for id in inventory:
			if PartDB.category(id) == "node":
				return _hint("Take the server and mount it in the rack.", "part:" + id)
		return _hint("Buy a server at the computer.", "computer")
	return _hint("Servers online. Fill the rack!", "")


static func _hint(text: String, target: String) -> Dictionary:
	return {"text": text, "target": target}


# --- Persistence ---

func to_dict() -> Dictionary:
	var shelf := inventory.duplicate()
	if held != "":
		shelf.append(held)
	var trained := {}
	for item in models:
		trained[item.id] = item.to_dict()
	return {
		"version": SAVE_VERSION, "money": money, "inventory": shelf, "slots": rig.slots.duplicate(),
		"plugged": plugged, "tripped": tripped, "door_open": door_open,
		"circuit_upgraded": circuit_upgraded, "box_fans": box_fans, "cooling_unit": cooling_unit, "temperature": temperature,
		"rack": rack.to_dict(),
		"active_model": active_model, "best": best.duplicate(), "models": trained,
	}


## Builds a new game from saved data, or returns null if any of it is invalid.
static func from_dict(data: Variant) -> GameSim:
	if not data is Dictionary or int(data.get("version", 0)) != SAVE_VERSION:
		return null
	if not (data.get("inventory") is Array and data.get("slots") is Dictionary and data.get("models") is Dictionary and data.get("best") is Dictionary):
		return null
	var sim := GameSim.new()
	sim.money = maxf(0.0, float(data.get("money", 0.0)))
	sim.inventory.clear()
	for id: Variant in data.inventory:
		if not (id is String and PartDB.has(id)):
			return null
		sim.inventory.append(id)
	# Slots are listed in dependency order, so replaying them validates the build.
	for slot in Rig.SLOTS:
		var id := str(data.slots.get(slot, ""))
		if id == "":
			continue
		if sim.rig.can_install(slot, id) != "":
			return null
		sim.rig.slots[slot] = id
	# Saves from before the rack existed have no entry for it.
	if data.has("rack") and not (data.rack is Dictionary and sim.rack.load_dict(data.rack)):
		return null
	sim.cooling_unit = bool(data.get("cooling_unit", false))
	for item in sim.models:
		var saved: Variant = data.models.get(item.id)
		if not (saved is Dictionary and item.load_dict(saved)):
			return null
		if data.best.has(item.id):
			sim.best[item.id] = clampi(int(data.best[item.id]), 0, AIModel.EXAM_SIZE)
	sim.plugged = bool(data.get("plugged", false)) and sim.rig.part_in("psu") != ""
	sim.tripped = bool(data.get("tripped", false))
	sim.door_open = bool(data.get("door_open", false))
	sim.circuit_upgraded = bool(data.get("circuit_upgraded", false))
	sim.box_fans = clampi(int(data.get("box_fans", 0)), 0, int(BOX_FAN.max))
	sim.temperature = clampf(float(data.get("temperature", AMBIENT)), AMBIENT, SHUTDOWN_AT)
	sim.active_model = clampi(int(data.get("active_model", 0)), 0, sim.models.size() - 1)
	return sim


# --- Internals ---

func _tick_thermals(delta: float) -> void:
	if demo:
		return
	var heat := rack.total("heat") + (rig.total("heat") if powered else 0.0)
	var cooling := box_fans * float(BOX_FAN.cooling) if not tripped else 0.0
	if cooling_unit and not tripped:
		cooling += float(COOLING_UNIT.cooling)
	if powered:
		cooling += rig.total("cooling")
	var excess := temperature - AMBIENT
	var passive := excess * 0.08 * (2.6 if door_open else 1.0)
	temperature = clampf(temperature + (heat * 0.012 - passive - excess * cooling * 0.0025) * delta, AMBIENT, 105.0)
	if temperature >= SHUTDOWN_AT and (powered or rack.online() > 0):
		powered = false
		training = false
		rack.all_off()
		changed.emit()


func _trip() -> void:
	tripped = true
	powered = false
	rack.all_off()
	training = false
	changed.emit()


func _pay(amount: float) -> bool:
	if money < amount:
		return false
	money -= amount
	return true


func _finish(reason: String) -> String:
	return reason if reason != "" else _done()


func _done() -> String:
	changed.emit()
	return ""
