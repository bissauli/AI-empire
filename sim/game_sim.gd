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
const AMBIENT := 20.0
const THROTTLE_AT := 70.0
const SHUTDOWN_AT := 98.0
const BOX_FAN := {"price": 90.0, "watts": 45.0, "cooling": 70.0, "max": 2}
const CIRCUIT_UPGRADE_PRICE := 500.0
const GRADES: Array[String] = ["F", "D", "C", "B", "A", "S"]
const PAY_FACTOR: Array[float] = [0.0, 0.1, 0.25, 0.5, 0.75, 1.0]
const MAX_STEPS_PER_TICK := 12

var money := START_MONEY
var inventory: Array[String] = STARTER.duplicate()
var held := ""
var rig := Rig.new()
var plugged := false
var powered := false
var tripped := false
var door_open := false
var circuit_upgraded := false
var box_fans := 0
var temperature := AMBIENT
var models: Array[AIModel] = [TextModel.new(), VisionModel.new(), MazeModel.new()]
var active_model := 0
var training := false
var best: Dictionary = {} ## model id -> best exam score (0..5)

var _training_debt := 0.0


# --- Derived values ---

func circuit_limit() -> float:
	return 2400.0 if circuit_upgraded else 650.0


func circuit_load() -> float:
	var load_w := box_fans * float(BOX_FAN.watts)
	if powered:
		load_w += rig.total("watts")
	return load_w


func throttle() -> float:
	return clampf(1.0 - (temperature - THROTTLE_AT) / 25.0 * 0.75, 0.25, 1.0)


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
	if rig.total("ram") < model().required_ram:
		return "Needs %d GB of RAM." % int(model().required_ram)
	if rig.total("tf") < model().required_tf:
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


func install(slot: String) -> String:
	if held == "":
		return "Pick up a part first."
	if powered:
		return "Turn the rig off first."
	var reason := rig.can_install(slot, held)
	if reason != "":
		return reason
	rig.slots[slot] = held
	held = ""
	return _done()


func remove(slot: String) -> String:
	if held != "":
		return "Your hands are full."
	if powered:
		return "Turn the rig off first."
	var reason := rig.can_remove(slot)
	if reason != "":
		return reason
	held = rig.part_in(slot)
	rig.slots[slot] = ""
	if slot == "psu":
		plugged = false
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
	if not powered:
		return
	money += income_per_minute() / 60.0 * delta
	if training and training_blocker() == "":
		_training_debt += rig.total("tf") * model().pace * throttle() * delta
		var count := mini(int(_training_debt), MAX_STEPS_PER_TICK)
		if count > 0:
			# Cap the backlog so a slow frame never snowballs.
			_training_debt = minf(_training_debt - count, float(MAX_STEPS_PER_TICK))
			model().train(count, clampf((temperature - THROTTLE_AT) / 30.0, 0.0, 0.6))


func objective() -> String:
	if tripped:
		return "Reset the breaker at the wall panel."
	for slot: String in ["mobo", "cpu", "cooler", "ram0", "ssd", "gpu0", "psu"]:
		if rig.part_in(slot) == "" and not (slot == "ram0" and rig.total("ram") > 0.0):
			return "Build the rig: fill the %s (parts are on the shelf)." % Rig.SLOT_NAMES[slot]
	if not plugged:
		return "Plug the rig into the wall outlet."
	if not powered:
		return "Press the power button."
	if best.get("autocomplete", 0) == 0:
		return "At the computer: train Gen 1, then take its exam."
	if best.get("maze", 0) < AIModel.EXAM_SIZE:
		return "Earn money, upgrade, and get an S on Gen 3."
	return "You built an AI empire. Keep tinkering!"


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
		"circuit_upgraded": circuit_upgraded, "box_fans": box_fans, "temperature": temperature,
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
	var heat := rig.total("heat") if powered else 0.0
	var cooling := box_fans * float(BOX_FAN.cooling) if not tripped else 0.0
	if powered:
		cooling += rig.total("cooling")
	var excess := temperature - AMBIENT
	var passive := excess * 0.08 * (2.6 if door_open else 1.0)
	temperature = clampf(temperature + (heat * 0.012 - passive - excess * cooling * 0.0025) * delta, AMBIENT, 105.0)
	if powered and temperature >= SHUTDOWN_AT:
		powered = false
		training = false
		changed.emit()


func _trip() -> void:
	tripped = true
	powered = false
	training = false
	changed.emit()


func _pay(amount: float) -> bool:
	if money < amount:
		return false
	money -= amount
	return true


func _done() -> String:
	changed.emit()
	return ""
