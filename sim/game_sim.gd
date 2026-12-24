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
const RACK_PRICE := 1200.0
const COOLING_UNIT := {"price": 2500.0, "watts": 900.0, "cooling": 700.0}
const MAX_STEPS_PER_TICK := 12
const GOAL_SCORE := 8.0
const MEMORY_RAM := 8.0 ## GB needed for the memory quality.
const MEMORY_SCORE := 3.0
const HEARD := 10 ## Chat lines an AI keeps.
const USERS_PER_POINT := 10.0
const PAY_PER_USER := 0.8 ## Dollars per minute.
const USER_LIFE := 600.0 ## Seconds for the users to fall to 37%.
## [GB of memory needed, sentences, different words] that fit.
const MEMORY_TIERS: Array[Array] = [[4, 30, 120], [8, 60, 200], [16, 100, 300], [24, 150, 400]]
const MAX_PUBLISHED := 600 ## Sentences the market remembers.
const FRESH := 0.75 ## A sentence this close to a sold one is not new.
const USER_DATA_SECONDS := 1500.0 ## One user writes a sentence this often.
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
var plugged := false
var powered := false
var tripped := false
var door_open := false
var circuit_upgraded := false
var box_fans := 0
var cooling_unit := false
var temperature := AMBIENT
var garage_done := false ## The garage's final goal was reached: an AI published with GOAL_SCORE.
var _quality_wait := 0.0
var models: Array[TextModel] = [] ## The AIs the player made.
var active_model := 0
var training := false
var published: Array[String] = [] ## Sentences already sold to users. Selling them again draws nobody new.

var _training_debt := 0.0
var _user_data := 0.0 ## Sentences the users have half written.
var _rng := RandomNumberGenerator.new()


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
	return users() * PAY_PER_USER


func users() -> float:
	var sum := 0.0
	for model in models:
		sum += model.users
	return sum


## The AI being worked on, or null before the first one.
func model() -> TextModel:
	return models[active_model] if active_model < models.size() else null


## {"sentences", "words"} the installed memory can hold.
func memory_limit() -> Dictionary:
	var limit := {"sentences": 0, "words": 0}
	for tier in MEMORY_TIERS:
		if compute("ram") >= float(tier[0]):
			limit = {"sentences": int(tier[1]), "words": int(tier[2])}
	return limit


## How many AIs fit on the drive.
func model_slots() -> int:
	return int(compute("ai_slots"))


func _memory_blocker(lines: int, words: int) -> String:
	var limit := memory_limit()
	if limit.sentences == 0:
		return "Install some RAM first."
	if lines > int(limit.sentences):
		return "%d sentences do not fit: your memory holds %d. Add more RAM." % [lines, limit.sentences]
	if words > int(limit.words):
		return "%d different words do not fit: your memory holds %d. Add more RAM." % [words, limit.words]
	return ""


func training_blocker() -> String:
	if not powered:
		return "The rig is off."
	if model() == null:
		return "Create an AI first."
	if model().sentences.is_empty():
		return "Teach it some sentences first."
	return _memory_blocker(model().sentences.size(), model().vocabulary())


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


func create_model(title: String) -> String:
	title = title.strip_edges().left(24)
	if title == "":
		return "Give your AI a name."
	if models.size() >= model_slots():
		return "Install a drive first." if model_slots() == 0 else "Your drive is full: it holds %d AIs. Delete one or get a bigger drive." % model_slots()
	models.append(TextModel.new(title))
	active_model = models.size() - 1
	training = false
	_training_debt = 0.0
	return _done()


func delete_model() -> String:
	if model() == null:
		return "There is no AI to delete."
	models.remove_at(active_model)
	active_model = clampi(active_model, 0, maxi(models.size() - 1, 0))
	training = false
	return _done()


func select_model(index: int) -> String:
	if index < 0 or index >= models.size():
		return "Unknown AI."
	if index != active_model:
		active_model = index
		training = false
		_training_debt = 0.0
	return _done()


## Replaces what the current AI learns from. `text` has one sentence per line.
func set_data(text: String) -> String:
	if model() == null:
		return "Create an AI first."
	var lines := TextModel.parse(text)
	if lines == model().sentences:
		return ""
	var reason := _memory_blocker(lines.size(), TextModel.word_count(lines))
	if reason != "":
		return reason
	model().set_sentences(lines)
	if lines.is_empty():
		training = false
	return _done()


func set_training(enabled: bool) -> String:
	if enabled:
		var reason := training_blocker()
		if reason != "":
			return reason
	training = enabled
	return _done()


## Adds bought sentences to the current AI, as many as its memory has room for.
func buy_pack(id: String, premium: bool) -> String:
	if model() == null:
		return "Create an AI first."
	if not DataPacks.all().has(id):
		return "Unknown data."
	var lines: Array[String] = model().sentences.duplicate()
	var added := 0
	for line in DataPacks.sentences(id, premium, _rng):
		if _add_line(lines, line):
			added += 1
	if added == 0:
		return "No room for more sentences. Delete some or add more RAM."
	if not _pay(DataPacks.price(premium)):
		return "Not enough money."
	for line in lines:
		if not line in model().sentences and not line in model().bought:
			model().bought.append(line)
	model().set_sentences(lines)
	return _done()


## Says something to the current AI and returns how it goes on.
func chat(prompt: String) -> String:
	var item := model()
	if item == null:
		return ""
	var reply := item.recall(prompt) if item.has_memory else ""
	if reply == "":
		reply = item.complete(prompt)
	var said := TextModel.clean(prompt)
	if said != "":
		item.heard.append(said)
		while item.heard.size() > HEARD:
			item.heard.pop_front()
	return reply


## A good enough AI on a PC with enough RAM starts to remember.
func _tick_qualities(delta: float) -> void:
	_quality_wait -= delta
	if _quality_wait > 0.0:
		return
	_quality_wait = 5.0
	var item := model()
	if item == null or item.has_memory or compute("ram") < MEMORY_RAM:
		return
	if float(Rating.rate(item).score) >= MEMORY_SCORE:
		item.has_memory = true
		changed.emit()


func _add_line(lines: Array[String], line: String) -> bool:
	if line in lines:
		return false
	lines.append(line)
	if _memory_blocker(lines.size(), TextModel.word_count(lines)) == "":
		return true
	lines.pop_back()
	return false


## People using an AI write to it: the start of one of its sentences, then the end of another.
func _tick_user_data(delta: float) -> void:
	var item := model()
	for candidate in models:
		if item == null or candidate.users > item.users:
			item = candidate
	if item == null or item.users < 1.0 or item.sentences.is_empty():
		return
	_user_data += item.users * delta / USER_DATA_SECONDS
	if _user_data < 1.0:
		return
	_user_data = 0.0
	var lines: Array[String] = item.sentences.duplicate()
	for attempt in 20:
		var first := lines[_rng.randi_range(0, lines.size() - 1)].split(" ")
		var second := lines[_rng.randi_range(0, lines.size() - 1)].split(" ")
		for i in range(1, first.size() - 1):
			var at := second.find(first[i])
			if at > 0 and at < second.size() - 1:
				var line := " ".join(first.slice(0, i) + second.slice(at))
				if _add_line(lines, line):
					item.set_sentences(lines)
					changed.emit()
					return


## Puts the current AI online. Users come for what is new: fresh sentences or a better score.
func publish() -> String:
	var reason := training_blocker()
	if reason != "":
		return reason
	var rating := Rating.rate(model())
	if int(rating.counted) < Rating.MIN_SENTENCES:
		return "It needs at least %d different sentences." % Rating.MIN_SENTENCES
	var score := float(rating.score)
	if score <= 0.0:
		return "Nobody would use it yet. Train it, and use sentences that share words and patterns."
	var fresh: Array[String] = []
	for line in Rating.distinct(model().sentences):
		if not published.any(func(old: String) -> bool: return Rating.similar(line, old, FRESH)):
			fresh.append(line)
	var share := fresh.size() / float(rating.counted)
	# Only an AI that was already online earns users for getting better; a copy of a sold one does not.
	var better := score - model().published_score if model().published_score > 0.0 else 0.0
	var gained := USERS_PER_POINT * maxf(score * share, better)
	if gained < 1.0:
		return "Users already have this. Teach it new things or make it better."
	model().users = minf(model().users + gained, maxf(model().users, score * USERS_PER_POINT))
	model().published_score = maxf(score, model().published_score)
	if score >= GOAL_SCORE:
		garage_done = true
	published.append_array(fresh)
	while published.size() > MAX_PUBLISHED:
		published.pop_front()
	return _done()


func tick(delta: float) -> void:
	_tick_thermals(delta)
	_tick_qualities(delta)
	money += earning() / 60.0 * delta
	for item in models:
		item.users *= exp(-delta / USER_LIFE)
	if powered:
		_tick_user_data(delta)
	if not powered:
		return
	if training and training_blocker() == "":
		_training_debt += compute("tf") * model().pace * throttle() * delta
		# A wide vocabulary makes each step dearer, so fewer of them fit in a frame.
		var limit := clampi(int(2400.0 / maxi(model().vocabulary(), 1)), 1, MAX_STEPS_PER_TICK)
		var count := mini(int(_training_debt), limit)
		if count > 0:
			# Cap the backlog so a slow frame never snowballs.
			_training_debt = minf(_training_debt - count, float(MAX_STEPS_PER_TICK))
			model().train(count, clampf((temperature - THROTTLE_AT) / 30.0, 0.0, 0.6))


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
	steps.append(["Publish your first AI", not published.is_empty()])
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
					return _hint("Take the %s from the shelf." % PartDB.display_name(id), "part:" + id)
				wrong = reason
		if powered:
			return _hint("Turn the rig off to add the %s." % str(BUILD_ORDER[slot]).to_lower(), "power")
		return _hint(wrong if wrong != "" else "Buy a part at the computer: %s." % str(BUILD_ORDER[slot]).to_lower(), "computer")
	if not plugged:
		return _hint("Plug the rig into the wall outlet.", "outlet")
	if not powered:
		var problem := rig.missing_for_boot()
		return _hint(problem if problem != "" else "Press the power button.", "computer" if problem != "" else "power")
	if models.is_empty():
		return _hint("Go to the computer and create your own AI.", "computer")
	if published.is_empty():
		return _hint("Teach your AI, train it, talk to it and publish it.", "computer")
	if rack.owned:
		return _guide_rack()
	return _hint("Users drift away: improve your AI or make a new one, and upgrade your PC.", "")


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
	return {
		"version": SAVE_VERSION, "money": money, "inventory": shelf, "slots": rig.slots.duplicate(),
		"plugged": plugged, "tripped": tripped, "door_open": door_open,
		"circuit_upgraded": circuit_upgraded, "box_fans": box_fans, "cooling_unit": cooling_unit, "temperature": temperature,
		"rack": rack.to_dict(),
		"active_model": active_model, "published": published.duplicate(), "garage_done": garage_done,
		"ais": models.map(func(item: TextModel) -> Dictionary: return item.to_dict()),
	}


## Builds a new game from saved data, or returns null if any of it is invalid.
static func from_dict(data: Variant) -> GameSim:
	if not data is Dictionary or int(data.get("version", 0)) != SAVE_VERSION:
		return null
	if not (data.get("inventory") is Array and data.get("slots") is Dictionary):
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
	# Saves from before the player made their own AIs have no list: the fixed models are dropped.
	var saved_ais: Variant = data.get("ais", [])
	var saved_published: Variant = data.get("published", [])
	if not (saved_ais is Array and saved_published is Array):
		return null
	for saved: Variant in saved_ais:
		var item := TextModel.new()
		if not (saved is Dictionary and item.load_dict(saved)):
			return null
		sim.models.append(item)
	for line: Variant in saved_published:
		sim.published.append(str(line))
	sim.garage_done = bool(data.get("garage_done", false))
	sim.plugged = bool(data.get("plugged", false)) and sim.rig.part_in("psu") != ""
	sim.tripped = bool(data.get("tripped", false))
	sim.door_open = bool(data.get("door_open", false))
	sim.circuit_upgraded = bool(data.get("circuit_upgraded", false))
	sim.box_fans = clampi(int(data.get("box_fans", 0)), 0, int(BOX_FAN.max))
	sim.temperature = clampf(float(data.get("temperature", AMBIENT)), AMBIENT, SHUTDOWN_AT)
	sim.active_model = clampi(int(data.get("active_model", 0)), 0, maxi(sim.models.size() - 1, 0))
	return sim


# --- Internals ---

func _tick_thermals(delta: float) -> void:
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
