class_name GameSim
extends RefCounted
## The whole game state and rules, with no scene-tree dependencies. Every player
## action is a method here that returns "" on success or a reason to show.

signal changed
signal happened(kind: String, data: Dictionary) ## News for the view: pranks, repairs, new crew.

const SAVE_VERSION := 1
const START_MONEY := 180.0
const STARTER: Array[String] = [
	"mobo_plinth_b1", "cpu_scrap_core", "cooler_stock", "ram_tally_4",
	"ssd_burrow_250", "gpu_varro_spark", "psu_hearth_300",
]
const AMBIENT := 20.0
const THROTTLE_AT := 70.0
const SHUTDOWN_AT := 98.0
const WARMS := 0.012 ## Degrees a second that each watt of the machines adds.
const COOLS := 0.0025 ## Of the excess, what each point of cooling takes away a second.
const HALL_AIR := 600.0 ## Times slower a hall warms up: it is full of cold air.
const HALL_COOLS := 40.0 ## And times slower it cools down again.
const BOX_FAN := {"price": 90.0, "watts": 45.0, "cooling": 70.0, "max": 2}
const CIRCUIT_UPGRADE_PRICE := 500.0 ## The garage's. Each place has its own in Places.
const RACK_PRICE := 1200.0
const COOLING_UNIT := {"price": 2500.0, "watts": 900.0, "cooling": 700.0}
const POWER_PRICE := 0.03 ## Dollars per watt each minute.
const RENT := 11.0 ## Dollars per minute for renting out 1 TF. It grows with the square root.
const BROKE_SPEED := 0.5
const SOLVENT := 20.0 ## Money that brings the crew back.
## How hard the PC is driven: [speed, watts and heat, wear], each times the rated value.
const MODES := {
	"eco": {"speed": 0.6, "power": 0.5, "wear": 0.4},
	"normal": {"speed": 1.0, "power": 1.0, "wear": 1.0},
	"turbo": {"speed": 1.35, "power": 1.75, "wear": 3.0},
	"overclock": {"speed": 1.7, "power": 2.5, "wear": 6.0},
}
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
var extra := "" ## A second RAM stick in the other hand; it goes to `held` when that one is used.
var tool := "" ## The thing in the hands: "duster", "paste" or "mess<spot>". It is not saved: it loads back where it was.
var lights := true ## The lamps of the garage.
var _blown := 0.0 ## Dust taken off by hand since it last counted as a cleaning.
var rig := Rig.new()
var rack := Rack.new()
var fittings := Fittings.new()
var power := Power.new()
var plugged := false
var powered := false
var tripped := false
var door_open := false
var home := "garage" ## The place one lives in, from Places.
var owned_places: Array[String] = ["garage"]
var wired: Array[String] = [] ## Places whose circuit was rewired: that stays in the house.
var circuit_upgraded: bool: ## Of the place one lives in.
	get:
		return home in wired
	set(value):
		if not value:
			wired.erase(home)
		elif not home in wired:
			wired.append(home)
var box_fans := 0
var cooling_unit := false
var temperature := AMBIENT
var garage_done := false ## The garage's final goal was reached: an AI published with GOAL_SCORE.
var _quality_wait := 0.0
var models: Array[TextModel] = [] ## The AIs the player made.
var active_model := 0
var training := false
var published: Array[String] = [] ## Sentences already sold to users. Selling them again draws nobody new.

var mode := "normal"
var renting := false ## The PC works for others instead of training.
var broke := false
var breaker_resets := 0
var upkeep := Upkeep.new()
var delivery := Delivery.new()
var loose := Loose.new()
var crew := Crew.new()
var mascot := Mascot.new()
var tasks := Tasks.new()
var hiring := Hiring.new()
var bounties := Bounties.new()
var market := Market.new()
var events := Events.new()
var used := Used.new()
var inbox := Inbox.new()
var history := History.new()
var odd := OddJob.new()
var lab := Lab.new()
var moving := Moving.new()

var _rating := {} ## Last rating of the current AI.
var _rating_wait := 0.0
var _training_debt := 0.0
var _user_data := 0.0 ## Sentences the users have half written.
var _rng := RandomNumberGenerator.new()


# --- Derived values ---

## What comes from the street and the generator: the wiring and the line of each rack.
func mains() -> float:
	var wiring: float = Places.LIST[home].circuit[int(circuit_upgraded)]
	return wiring * crew.gain("electrician", Crew.CIRCUIT, self) + Rack.FEED_WATTS * rack.live \
		+ Fittings.GENERATOR_WATTS * fittings.plugged("generator", self)


## Of the whole place. In a small one the cooling's line comes on top; in a hall every circuit hangs from the main breaker.
func circuit_limit() -> float:
	return mains() + (0.0 if Places.hall(home) else power.limit("cooling", self))


## What the PC draws in `p_mode`, or as it is set now.
func rig_watts(p_mode: String = "") -> float:
	return rig.total("watts") * float(MODES[p_mode if p_mode != "" else mode].power)


## Of the circuits whose own breaker is up.
func circuit_load(p_mode: String = "") -> float:
	var sum := 0.0
	for id in power.circuits(self):
		sum += power.load(id, self, p_mode) if not id in power.out else 0.0
	return sum


## What is paid for: nothing from a circuit that is out, nor in a hall that the street left in the dark.
func _drawn(p_mode: String) -> float:
	var sum := 0.0
	for id in power.circuits(self) if _hall_has_current() else []:
		sum += power.load(id, self, p_mode) if not power.is_out(id, self) else 0.0
	return sum


## A small place takes no notice: a blackout leaves nothing on there that needs cooling.
func _hall_has_current() -> bool:
	return has_current() or not Places.hall(home)


## What the room's cooling machines take out. They stop with their circuit's breaker.
func room_cooling() -> float:
	if power.is_out(power.circuit_of("cooling", self), self) or not _hall_has_current():
		return 0.0
	var sum := box_fans * float(BOX_FAN.cooling) + (float(COOLING_UNIT.cooling) if cooling_unit else 0.0) + fittings.total("cooling", self)
	return sum * (Fittings.AISLE if fittings.count("aisle", self) > 0 else 1.0)


## Room and PC together, with whoever looks after it.
func _all_cooling() -> float:
	var sum := room_cooling()
	if powered:
		sum += rig.total("cooling") * rig.airflow() * (1.0 - Upkeep.DUST_LOSS * upkeep.dust)
	return sum * crew.gain("cooler", Crew.COOLING, self)


## How fast the room loses heat by itself.
func _leak() -> float:
	return 0.08 * (2.6 if door_open else 1.0) * float(Places.LIST[home].air)


## The heat of the machines that are on, in watts.
func heat_load() -> float:
	return rack.total("heat") + (rig.total("heat") * float(MODES[mode].power) if powered else 0.0)


## The heat this place can take, in watts, before the machines slow down.
func heat_limit() -> float:
	return maxf(0.0, THROTTLE_AT - AMBIENT - events.extra_heat()) * (_leak() + _all_cooling() * COOLS) / WARMS


## What a cooling machine adds to that limit, in watts of machines.
static func heat_held(cooling: float) -> float:
	return (THROTTLE_AT - AMBIENT) * cooling * COOLS / WARMS


## Whether there is current in spite of a blackout: for everything once the generator starts, and for the first racks with charged batteries.
func has_current(frame: int = -1) -> bool:
	return not events.happening("blackout") or fittings.generator_on(self) \
		or (frame >= 0 and frame < Fittings.BATTERY_RACKS * fittings.plugged("battery", self) and fittings.battery(self) > 0.0)


## Rig and servers together. Training runs on all of it.
func compute(key: String) -> float:
	return rig.total(key) + rack.total(key)


## Dollars per minute for electricity.
func bill(p_mode: String = "") -> float:
	return _drawn(p_mode) * POWER_PRICE * events.price_factor() * crew.gain("electrician", Crew.BILL, self)


func wages() -> float:
	return crew.wages() if not broke else 0.0


## What is left each minute after the bill and the wages.
func net() -> float:
	return earning() - bill() - wages()


## Training steps per second, everything counted. Jobs for clients take their share first.
func speed() -> float:
	var tf := rig.total("tf") * float(MODES[mode].speed) * (1.0 - Upkeep.WEAR_LOSS * upkeep.wear) + rack.total("tf")
	var style := float(TextModel.STYLES[model().style][0]) if model() != null else 1.0
	return tf * (1.0 - bounties.share()) * style * throttle() * crew.gain("engineer", Crew.SPEED, self) * (BROKE_SPEED if broke else 1.0)


## What renting out the PC pays each minute.
func rent_offer() -> float:
	return RENT * sqrt(rig.total("tf") * float(MODES[mode].speed) * (1.0 - Upkeep.WEAR_LOSS * upkeep.wear) * (1.0 - bounties.share())) * throttle()


func throttle() -> float:
	return clampf(1.0 - (temperature - THROTTLE_AT) / 25.0 * 0.75, 0.25, 1.0)


## What is being earned right now: the AIs need the rig on, rented servers and Blubi earn by themselves.
func earning() -> float:
	var pc := 0.0
	if powered and upkeep.online:
		pc = income_per_minute() + (rent_offer() if renting else 0.0)
	return pc + rack.total("rent") + mascot.earning(upkeep.online)


func income_per_minute() -> float:
	return users() * PAY_PER_USER * crew.gain("support", Crew.PAY, self)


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


## Rating.rate() of the current AI, a few seconds old at most.
func rated() -> Dictionary:
	if _rating.is_empty() and model() != null:
		_rate_now()
	return _rating


func _rate_now() -> void:
	_rating_wait = 6.0
	_rating = Rating.rate(model()) if model() != null else {}
	if model() != null and mascot.learn(float(_rating.score)):
		happened.emit("stage", {"stage": mascot.stage})
		changed.emit()


func _memory_blocker(lines: int, words: int) -> String:
	var limit := memory_limit()
	if limit.sentences == 0:
		return Lang.t("Install some RAM first.")
	if lines > int(limit.sentences):
		return Lang.t("%d sentences do not fit: your memory holds %d. Add more RAM.", [lines, limit.sentences])
	if words > int(limit.words):
		return Lang.t("%d different words do not fit: your memory holds %d. Add more RAM.", [words, limit.words])
	return ""


func training_blocker() -> String:
	if not powered:
		return Lang.t("The rig is off.")
	if model() == null:
		return Lang.t("Create an AI first.")
	if model().sentences.is_empty():
		return Lang.t("Teach it some sentences first.")
	return _memory_blocker(model().sentences.size(), model().vocabulary())


# --- Actions ---

## Why nothing of the room can be touched right now, or "".
func moving_blocker() -> String:
	return Lang.t("It is moving day: finish the move first.") if moving.busy() else ""


func hands_full() -> bool:
	return held != "" or tool != "" or not loose.carried.is_empty()


## Leaves what is in the hands at `pos`; `height` is how tall it is, for what gets stacked on it.
func put_down(pos: Vector3, yaw: float, height: float = 0.0) -> String:
	if held != "":
		loose.add("part", held, pos, yaw, false, height)
		used.move(held, "held", "loose")
		held = ""
		_next_in_hand()
		return _done()
	if loose.carried.is_empty():
		return Lang.t("You are not holding anything.")
	if loose.carried.kind == "moving":
		return Lang.t("Put it in its place.") if moving.stage == "unloading" else Lang.t("Take it to the truck.")
	var at := loose.keep(pos)
	if loose.carried.kind == "prop":
		loose.moved[loose.carried.id] = {"pos": at, "yaw": yaw}
	else:
		loose.carried.merge({"pos": at, "yaw": yaw, "h": height}, true)
		loose.items.append(loose.carried)
	loose.carried = {}
	return _done()


## A loose part goes to the hands, and so does a box to be carried somewhere else.
func pick_loose(uid: int) -> String:
	if moving.busy():
		return moving_blocker()
	if hands_full():
		return Lang.t("Your hands are full.")
	var index := loose.index_of(uid)
	var second: bool = index >= 0 and loose.items[index].kind == "part" and can_take_second(loose.items[index].id)
	if hands_full() and not second:
		return Lang.t("Your hands are full.")
	if index < 0:
		return Lang.t("It is not there any more.")
	var item := loose.remove(index)
	if item.kind == "part":
		if held == "":
			held = item.id
		else:
			extra = item.id
		used.move(held, "loose", "held")
	else:
		loose.carried = item
	return _done()


func open_box(uid: int) -> String:
	if moving.busy():
		return moving_blocker()
	var index := loose.index_of(uid)
	if index < 0 or loose.items[index].kind != "box":
		return Lang.t("It is not there any more.")
	loose.items[index].open = true
	return _done()


func unpack(uid: int) -> String:
	if moving.busy():
		return moving_blocker()
	if hands_full():
		return Lang.t("Your hands are full.")
	var index := loose.index_of(uid)
	if index < 0 or not loose.items[index].open or loose.items[index].id == "":
		return Lang.t("There is nothing to take out.")
	held = loose.items[index].id
	loose.items[index].id = ""
	tasks.note("unpack", self)
	return _done()


func flatten_box(uid: int) -> String:
	var index := loose.index_of(uid)
	if index < 0 or loose.items[index].kind != "box":
		return Lang.t("It is not there any more.")
	if not loose.items[index].open or loose.items[index].id != "":
		return Lang.t("Empty the box first.")
	loose.items[index].kind = "flat"
	return _done()


func throw_away() -> String:
	if loose.carried.get("kind", "") != "flat":
		return Lang.t("Only flattened boxes go in the bin.")
	loose.carried = {}
	tasks.note("recycle", self)
	return _done()


func move_prop(name: String) -> String:
	if moving.busy():
		return moving_blocker()
	if hands_full():
		return Lang.t("Your hands are full.")
	if not Loose.PROPS.has(name):
		return Lang.t("That cannot be moved.")
	var role: String = Loose.PROPS[name]
	if role in crew.hired:
		return Lang.t("%s looks after it: leave it where it is.", [Crew.ROLES[role].name])
	loose.carried = {"kind": "prop", "id": name}
	return _done()


## Whether RAM stick `id` fits in the other hand.
func can_take_second(id: String = "") -> bool:
	return extra == "" and held != "" and PartDB.category(held) == "ram" and (id == "" or PartDB.category(id) == "ram")


## The next stick comes to the hand that was emptied.
func _next_in_hand() -> void:
	if held == "":
		held = extra
		extra = ""


func take(id: String) -> String:
	if moving.busy():
		return moving_blocker()
	if hands_full() and not can_take_second(id):
		return Lang.t("Your hands are full.")
	if not id in inventory:
		return Lang.t("That part is not on the shelf.")
	inventory.erase(id)
	if held == "":
		held = id
	else:
		extra = id
	used.move(id, "shelf", "held")
	return _done()


func shelve() -> String:
	if held == "":
		return Lang.t("You are not holding anything.")
	inventory.append(held)
	used.move(held, "held", "shelf")
	held = ""
	_next_in_hand()
	return _done()


func part_in(slot: String) -> String:
	return rack.part_in(slot) if Rack.is_slot(slot) else rig.part_in(slot)


## Why the held part cannot go in `slot` right now, or "". An occupied slot swaps parts.
func install_blocker(slot: String) -> String:
	if held == "":
		return Lang.t("Pick up a part first.")
	if Rack.is_slot(slot):
		return rack.can_install(slot, held)
	if powered:
		return Lang.t("Turn the rig off first.")
	var old := rig.part_in(slot)
	if old == "":
		return rig.can_install(slot, held)
	if PartDB.category(held) != Rig.slot_category(slot):
		return Lang.t("%s does not fit the %s.", [PartDB.display_name(held), Rig.SLOT_NAMES[slot]])
	var reason := rig.can_remove(slot)
	if reason == "":
		rig.slots[slot] = ""
		reason = rig.can_install(slot, held)
		rig.slots[slot] = old
	return reason


func install(slot: String) -> String:
	if moving.busy():
		return moving_blocker()
	var reason := install_blocker(slot)
	if reason != "":
		return reason
	var old := part_in(slot)
	if slot in crew.left_empty:
		tasks.note("swap", self)
	if Rack.is_slot(slot):
		rack.put(slot, held)
	else:
		rig.slots[slot] = held
		crew.left_empty.erase(slot)
	used.move(old, slot, "swapped")
	used.move(held, "held", slot)
	used.move(old, "swapped", "held")
	held = old
	_next_in_hand()
	return _done()


func remove(slot: String) -> String:
	if moving.busy():
		return moving_blocker()
	if hands_full():
		return Lang.t("Your hands are full.")
	var in_rack := Rack.is_slot(slot)
	if powered and not in_rack:
		return Lang.t("Turn the rig off first.")
	var reason := rack.can_remove(slot) if in_rack else rig.can_remove(slot)
	if reason != "":
		return reason
	held = part_in(slot)
	used.move(held, slot, "held")
	if in_rack:
		rack.put(slot, "")
	else:
		rig.slots[slot] = ""
		if not slot in crew.left_empty:
			crew.left_empty.append(slot)
	if slot == "psu":
		plugged = false
	return _done()


func connect_node(index: int) -> String:
	if moving.busy():
		return moving_blocker()
	return _finish(rack.connect_node(index))


func toggle_node_open(index: int) -> String:
	if moving.busy():
		return moving_blocker()
	return _finish(rack.toggle_open(index))


func toggle_node_power(index: int) -> String:
	if moving.busy():
		return moving_blocker()
	if not has_current(index / Rack.BAYS) and not rack.nodes[index].on:
		return Lang.t("There is a blackout. Wait for the power to come back.")
	if index < rack.live * Rack.BAYS and not rack.nodes[index].on:
		var out := power.blocker(power.circuit_of("rack:%d" % (index / Rack.BAYS), self), self)
		if out != "":
			return out
	var reason := rack.toggle_power(index)
	if reason == "":
		reason = power.check(self)
	return _finish(reason)


## All the servers of a rack that can run, at once: on if any of them is off, or else off. Stops at the first refusal.
func toggle_rack(frame: int) -> String:
	if moving.busy():
		return moving_blocker()
	if frame < 0 or frame >= rack.live:
		return Lang.t("There is no rack there.")
	var ready := range(frame * Rack.BAYS, (frame + 1) * Rack.BAYS).filter(rack.ready)
	if ready.is_empty():
		return Lang.t("No server of this rack is ready: connect them first.")
	var off := ready.filter(func(i: int) -> bool: return not rack.nodes[i].on)
	for i: int in off if not off.is_empty() else ready:
		var reason := toggle_node_power(i)
		if reason != "":
			return reason
	return ""


func toggle_cable() -> String:
	if moving.busy():
		return moving_blocker()
	if powered:
		return Lang.t("Turn the rig off before unplugging it.")
	if rig.part_in("psu") == "":
		return Lang.t("There is no power supply to plug in.")
	plugged = not plugged
	return _done()


## Whether the power supply can feed the PC in `p_mode` without tripping the breaker.
func fits_mode(p_mode: String) -> bool:
	return rig.missing_for_boot(float(MODES[p_mode].power)) == "" and power.load("room", self, p_mode) <= power.limit("room", self) and circuit_load(p_mode) <= circuit_limit()


func set_mode(p_mode: String) -> String:
	if not MODES.has(p_mode):
		return Lang.t("Unknown mode.")
	var reason := rig.missing_for_boot(float(MODES[p_mode].power))
	if powered and reason != "":
		return reason
	if p_mode != mode:
		tasks.note("mode", self)
	mode = p_mode
	return _finish(power.check(self))


func set_style(p_style: String) -> String:
	if model() == null:
		return Lang.t("Create an AI first.")
	if not TextModel.STYLES.has(p_style):
		return Lang.t("Unknown mode.")
	model().style = p_style
	return _done()


## Lends the PC to others for money. It cannot train meanwhile.
func set_renting(enabled: bool) -> String:
	if enabled and not powered:
		return Lang.t("The rig is off.")
	renting = enabled
	if enabled:
		training = false
		lab.training = ""
		tasks.note("rent", self)
	return _done()


## Asks a candidate to come to the garage.
func invite(role: String) -> String:
	if moving.busy():
		return moving_blocker()
	return _finish(hiring.invite(role, self))


## One of Hiring.questions() for whoever is sitting here.
func ask_candidate(index: int) -> String:
	var reason := hiring.ask(index, self)
	if reason == "":
		tasks.note("interview", self)
	return _finish(reason)


## Sends her home to improve those things. She comes back with another résumé.
func postpone_candidate(kinds: Array) -> String:
	return _finish(hiring.postpone(kinds, self))


func turn_down_candidate() -> String:
	return _finish(hiring.turn_down(self))


## Signs the contract with whoever is sitting here. She starts to work, and to be paid, at that moment.
func hire(role: String) -> String:
	if role in crew.hired:
		return Lang.t("She already works here.")
	if not role in crew.known:
		return Lang.t("She is not available yet.")
	if hiring.visitor != role or not hiring.arrived():
		return Lang.t("Interview her first: invite her from the computer.")
	if not _pay(float(Crew.ROLES[role].fee)):
		return Lang.t("Not enough money.")
	hiring.hired()
	crew.hired.append(role)
	happened.emit("hired", {"role": role})
	return _done()


func dismiss(role: String) -> String:
	if not role in crew.hired:
		return Lang.t("She does not work here.")
	crew.hired.erase(role)
	return _done()


## Takes a job that came by mail.
func accept_bounty(id: String) -> String:
	return _finish(bounties.accept(id, self))


func drop_bounty(id: String) -> String:
	return _finish(bounties.drop(id, self))


func collect_bounty(id: String) -> String:
	return _finish(bounties.collect(id, self))


func buy_job_slot() -> String:
	if bounties.extra:
		return Lang.t("Already installed.")
	if not _pay(Bounties.EXTRA_SLOT):
		return Lang.t("Not enough money.")
	bounties.extra = true
	return _done()


func take_tool(name: String) -> String:
	if moving.busy():
		return moving_blocker()
	if hands_full():
		return Lang.t("Your hands are full.")
	tool = name
	return _done()


## Takes what is in the hands back to its place on the bench.
func stow_tool() -> String:
	if not tool.begins_with("mess"):
		loose.moved.erase(tool)
	tool = ""
	return _done()


## The tool was thrown and comes to rest at `pos`.
func drop_tool(pos: Vector3, yaw: float) -> String:
	if tool == "":
		return ""
	loose.moved[tool] = {"pos": pos, "yaw": yaw}
	tool = ""
	return _done()


## Air from the duster takes `amount` of the dust off.
func blow(amount: float) -> String:
	if tool != "duster" or amount <= 0.0:
		return ""
	upkeep.dust = maxf(0.0, upkeep.dust - amount)
	_blown += amount
	if _blown >= Upkeep.WIPE or (upkeep.dust < 0.03 and _blown >= 0.03):
		_blown = 0.0
		upkeep.cleaned += 1
		tasks.note("wipe", self)
	return _done()


func toggle_lights() -> String:
	lights = not lights
	return _done()


## Something on the floor is picked up to be thrown in the bin.
func take_mess(spot: int) -> String:
	if not spot in upkeep.mess:
		return Lang.t("There is nothing there.")
	return take_tool("mess%d" % spot)


## The thing from the floor missed the bin and lies at `at`.
func miss_mess(spot: int, at: Vector2) -> String:
	if tool != "mess%d" % spot:
		return ""
	upkeep.mess_at[spot] = at
	tool = ""
	return _done()


func wipe() -> String:
	if upkeep.dust < 0.03:
		return Lang.t("It is already clean.")
	upkeep.dust = maxf(0.0, upkeep.dust - Upkeep.WIPE)
	upkeep.cleaned += 1
	tasks.note("wipe", self)
	return _done()


func pick_up(spot: int) -> String:
	if not spot in upkeep.mess:
		return Lang.t("There is nothing there.")
	upkeep.mess.erase(spot)
	upkeep.mess_at.erase(spot)
	if tool == "mess%d" % spot:
		tool = ""
	upkeep.cleaned += 1
	tasks.note("pick", self)
	return _done()


## New paste, tight screws.
func service() -> String:
	if powered:
		return Lang.t("Turn the rig off first.")
	if upkeep.wear < 0.03:
		return Lang.t("It is in perfect shape.")
	upkeep.wear = 0.0
	upkeep.serviced += 1
	return _done()


func restart_router() -> String:
	if upkeep.online:
		return Lang.t("The line is fine.")
	upkeep.online = true
	upkeep.reconnected += 1
	return _done()


func set_quiet(enabled: bool) -> String:
	mascot.quiet = enabled
	return _done()


## Gives Blubi a job, and wakes her up if she was napping.
func set_task(task: String) -> String:
	var reason := mascot.assign(task)
	if reason == "":
		tasks.note("order", self)
	return _finish(reason)


## Collects the prize of a finished task.
func claim_task(id: String) -> String:
	return tasks.claim(id, self)


func toggle_power() -> String:
	if moving.busy():
		return moving_blocker()
	if powered:
		_pc_off()
		return _done()
	if not has_current():
		return Lang.t("There is a blackout. Wait for the power to come back.")
	var out := power.blocker("room", self)
	if out != "":
		return out
	var reason := rig.missing_for_boot(float(MODES[mode].power))
	if reason != "" and mode != "normal" and rig.missing_for_boot() == "":
		mode = "normal"
		reason = ""
	if reason != "":
		return reason
	if not plugged:
		return Lang.t("Plug the power cable into the wall.")
	powered = true
	return _finish(power.check(self))


func reset_breaker() -> String:
	if not tripped:
		return Lang.t("The breaker is fine.")
	if not power.mains_fit(self):
		return Lang.t("Still overloaded.")
	tripped = false
	breaker_resets += 1
	power.check(self)
	return _done()


func toggle_door() -> String:
	door_open = not door_open
	tasks.note("door", self)
	return _done()


func buy(id: String) -> String:
	if not PartDB.has(id):
		return Lang.t("Unknown part.")
	if not _pay(PartDB.price(id)):
		return Lang.t("Not enough money.")
	if delivery.enabled:
		delivery.order(id)
		happened.emit("ordered", {"id": id})
	else:
		inventory.append(id)
	return _done()


func buy_box_fan() -> String:
	if moving.busy():
		return moving_blocker()
	if box_fans >= int(BOX_FAN.max):
		return Lang.t("No room for more box fans.")
	if not _pay(float(BOX_FAN.price)):
		return Lang.t("Not enough money.")
	box_fans += 1
	power.check(self)
	return _done()


func buy_circuit_upgrade() -> String:
	if circuit_upgraded:
		return Lang.t("Already installed.")
	if not _pay(float(Places.LIST[home].wire)):
		return Lang.t("Not enough money.")
	circuit_upgraded = true
	return _done()


func buy_place(id: String) -> String:
	if not Places.LIST.has(id):
		return Lang.t("There is no such place.")
	if id in owned_places:
		return Lang.t("It is already yours.")
	var reason := _move_blocker()
	if reason != "":
		return reason
	if not _pay(float(Places.LIST[id].price)):
		return Lang.t("Not enough money.")
	owned_places.append(id)
	return move_to(id)


func _move_blocker() -> String:
	if moving.busy():
		return Lang.t("It is moving day already.")
	if delivery.arrived():
		return Lang.t("Sign for your delivery first.")
	if hiring.visitor != "":
		return Lang.t("Finish the interview first.")
	return ""


## Takes the machines to another place of one's own: with a truck and helpers, or at once when `moving` is off.
func move_to(id: String) -> String:
	if not id in owned_places:
		return Lang.t("That place is not yours.")
	if id == home:
		return Lang.t("Your things are already here.")
	var reason := _move_blocker()
	if reason != "":
		return reason
	if moving.enabled:
		moving.start(id, self)
		return ""
	_pack_up()
	_change_home(id)
	happened.emit("moved", {"place": id})
	_settled()
	return _done()


## Hands empty, machines off and every cable out.
func _pack_up() -> void:
	if held != "":
		shelve()
	if loose.carried.has("pos"): # A box goes back to where it was picked up. The things of the room never left theirs.
		loose.items.append(loose.carried)
	loose.carried = {}
	_pc_off()
	plugged = false
	rack.uncable()


## From here on one lives in `id`. Returns the loose things that came, laid out in order. Racks that do not fit stay behind.
func _change_home(id: String) -> Array[int]:
	var coming := loose.stay_put(Places.x(home) - Places.x(id))
	home = id
	rack.room = Places.racks(id)
	tripped = false
	power.leave()
	fittings.leave()
	door_open = false
	temperature = AMBIENT
	loose.settle_in(home, owned_places)
	return loose.tidy(coming)


## Everything is in its place. Whoever knows about cables has connected them.
func _settled() -> void:
	if crew.working("electrician", self) and rig.part_in("psu") != "":
		plugged = true
	if crew.working("network", self):
		rack.cable_all()
	happened.emit("settled", {"place": home})


func buy_rack() -> String:
	if moving.busy():
		return moving_blocker()
	if rack.frames >= Places.racks(home):
		return Lang.t("There is no room for more racks here.")
	if not _pay(RACK_PRICE):
		return Lang.t("Not enough money.")
	rack.frames += 1
	return _done()


## Something for a building with a hall: it is fixed there.
func buy_fitting(id: String) -> String:
	if moving.busy():
		return moving_blocker()
	var reason := fittings.blocker(id, self)
	if reason != "":
		return reason
	if not _pay(float(Fittings.LIST[id].price)):
		return Lang.t("Not enough money.")
	fittings.unit(id, fittings.count(id, self), home).merge({"plugged": id == "aisle", "on": id == "aisle", "dirt": 0.0}, true)
	fittings.add(id, home)
	return _done()


## Why a machine of the building cannot be touched, or "".
func _fitting_blocker(id: String, index: int) -> String:
	if moving.busy():
		return moving_blocker()
	return "" if index >= 0 and index < fittings.count(id, self) else Lang.t("It is not there any more.")


## Coolers have a switch of their own; the rest works as soon as it is connected.
func plug_fitting(id: String, index: int) -> String:
	var reason := _fitting_blocker(id, index)
	if reason != "":
		return reason
	var unit := fittings.unit(id, index, home)
	if unit.plugged:
		return Lang.t("It is already connected.")
	unit.plugged = true
	unit.on = not id in Fittings.COOLERS
	return _finish(power.check(self))


func toggle_fitting(id: String, index: int) -> String:
	var reason := _fitting_blocker(id, index)
	if reason != "":
		return reason
	var unit := fittings.unit(id, index, home)
	if not unit.plugged:
		return Lang.t("Connect it to the cooling circuit first.")
	if not id in Fittings.COOLERS:
		return Lang.t("It has no switch: it works by itself.")
	unit.on = not unit.on
	return _finish(power.check(self))


func clean_fitting(id: String, index: int) -> String:
	var reason := _fitting_blocker(id, index)
	if reason != "":
		return reason
	var unit := fittings.unit(id, index, home)
	if unit.dirt < 0.03:
		return Lang.t("It is already clean.")
	unit.dirt = 0.0
	tasks.note("filter", self)
	return _done()


func buy_cooling_unit() -> String:
	if moving.busy():
		return moving_blocker()
	if cooling_unit:
		return Lang.t("Already installed.")
	if not _pay(float(COOLING_UNIT.price)):
		return Lang.t("Not enough money.")
	cooling_unit = true
	power.check(self)
	return _done()


func create_model(title: String) -> String:
	title = title.strip_edges().left(24)
	if title == "":
		return Lang.t("Give your AI a name.")
	if models.size() >= model_slots():
		return Lang.t("Install a drive first.") if model_slots() == 0 else Lang.t("Your drive is full: it holds %d AIs. Delete one or get a bigger drive.", [model_slots()])
	models.append(TextModel.new(title))
	active_model = models.size() - 1
	_rating = {}
	training = false
	_training_debt = 0.0
	return _done()


func delete_model() -> String:
	if model() == null:
		return Lang.t("There is no AI to delete.")
	history.keep(model())
	models.remove_at(active_model)
	_rating = {}
	active_model = clampi(active_model, 0, maxi(models.size() - 1, 0))
	training = false
	return _done()


func select_model(index: int) -> String:
	if index < 0 or index >= models.size():
		return Lang.t("Unknown AI.")
	if index != active_model:
		active_model = index
		_rating = {}
		training = false
		_training_debt = 0.0
	return _done()


## Replaces what the current AI learns from. `text` has one sentence per line.
func set_data(text: String) -> String:
	if model() == null:
		return Lang.t("Create an AI first.")
	var lines := TextModel.parse(text)
	if lines == model().sentences:
		return ""
	var reason := _memory_blocker(lines.size(), TextModel.word_count(lines))
	if reason != "":
		return reason
	model().set_sentences(lines)
	_rating = {}
	if lines.is_empty():
		training = false
	return _done()


func set_training(enabled: bool) -> String:
	if enabled:
		var reason := training_blocker()
		if reason != "":
			return reason
		renting = false
		lab.training = ""
		tasks.note("train", self)
	training = enabled
	return _done()


## Adds bought sentences to the current AI, as many as its memory has room for.
func buy_pack(id: String, premium: bool) -> String:
	if model() == null:
		return Lang.t("Create an AI first.")
	if not DataPacks.all().has(id):
		return Lang.t("Unknown data.")
	var lines: Array[String] = model().sentences.duplicate()
	var added := 0
	for line in DataPacks.sentences(id, premium or crew.working("curator", self), _rng):
		if _add_line(lines, line):
			added += 1
	if added == 0:
		return Lang.t("No room for more sentences. Delete some or add more RAM.")
	if not _pay(DataPacks.price(premium)):
		return Lang.t("Not enough money.")
	for line in lines:
		if not line in model().sentences and not line in model().bought:
			model().bought.append(line)
	model().set_sentences(lines)
	_rating = {}
	tasks.note("pack", self)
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
		tasks.note("talk_ai", self)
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
	if float(rated().score) >= MEMORY_SCORE:
		item.has_memory = true
		_rating = {}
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
	_user_data += item.users * delta / USER_DATA_SECONDS * crew.gain("curator", 2.0, self)
	if _user_data < 1.0:
		return
	_user_data = 0.0
	var by_hand := inbox.review and not crew.working("curator", self)
	var lines: Array[String] = item.sentences.duplicate()
	for attempt in 20:
		var first := lines[_rng.randi_range(0, lines.size() - 1)].split(" ")
		var second := lines[_rng.randi_range(0, lines.size() - 1)].split(" ")
		for i in range(1, first.size() - 1):
			var at := second.find(first[i])
			if at > 0 and at < second.size() - 1:
				var line := " ".join(first.slice(0, i) + second.slice(at))
				if by_hand:
					if not line in lines:
						inbox.add(line, _rng)
						changed.emit()
						return
				elif _add_line(lines, line):
					item.gathered.append(line)
					item.set_sentences(lines)
					changed.emit()
					return


## Puts the current AI online. Users come for what is new: fresh sentences or a better score.
func publish() -> String:
	var reason := training_blocker()
	if reason != "":
		return reason
	_rate_now()
	var rating := _rating
	if int(rating.counted) < Rating.MIN_SENTENCES:
		return Lang.t("It needs at least %d different sentences.", [Rating.MIN_SENTENCES])
	var score := float(rating.score)
	if score <= 0.0:
		return Lang.t("Nobody would use it yet. Train it, and use sentences that share words and patterns.")
	var fresh: Array[String] = []
	for line in Rating.distinct(model().sentences):
		if not published.any(func(old: String) -> bool: return Rating.similar(line, old, FRESH)):
			fresh.append(line)
	var share := fresh.size() / float(rating.counted)
	# Only an AI that was already online earns users for getting better; a copy of a sold one does not.
	var better := score - model().published_score if model().published_score > 0.0 else 0.0
	var gained := USERS_PER_POINT * maxf(score * share, better) * market.pull()
	if gained < 1.0:
		return Lang.t("Users already have this. Teach it new things or make it better.")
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
	moving.tick(self, delta)
	delivery.tick(self, delta)
	upkeep.tick(self, delta, _rng)
	crew.tick(self, delta, _rng)
	hiring.tick(self, delta)
	bounties.tick(self, delta, _rng)
	market.tick(self, delta)
	events.tick(self, delta, _rng)
	fittings.tick(self, delta)
	power.tick(self, delta)
	used.tick(self, delta, _rng)
	history.tick(self, delta)
	lab.tick(self, delta)
	mascot.tick(self, delta, _rng)
	tasks.tick(self, delta)
	_tick_money(delta)
	var leaving := Mascot.LOYALTY[mascot.stage] if mascot.doing("follow") else 1.0
	leaving *= crew.gain("network", Crew.LOYALTY, self) * crew.gain("support", Crew.PATIENCE, self) * market.leaving(self)
	for item in models:
		item.users *= exp(-delta / USER_LIFE * leaving * (1.0 - TextModel.CARE_LOYALTY * item.care))
	if not powered:
		return
	if upkeep.online:
		_tick_user_data(delta)
	if training and training_blocker() == "":
		_rating_wait -= delta
		_training_debt += speed() * model().pace * delta
		# A wide vocabulary makes each step dearer, so fewer of them fit in a frame.
		var limit := clampi(int(2400.0 / maxi(model().vocabulary(), 1)), 1, MAX_STEPS_PER_TICK)
		var count := mini(int(_training_debt), limit)
		if count > 0:
			# Cap the backlog so a slow frame never snowballs.
			_training_debt = minf(_training_debt - count, float(MAX_STEPS_PER_TICK))
			model().train(count, clampf((temperature - THROTTLE_AT) / 30.0, 0.0, 0.6))
		if _rating_wait <= 0.0:
			_rate_now()


## The bill and the wages leave the money at zero at worst; then the crew stops and the PC slows down.
func _tick_money(delta: float) -> void:
	money += net() / 60.0 * delta
	if money <= 0.0 and not broke and bill() + wages() > 0.0:
		broke = true
		happened.emit("broke", {})
		changed.emit()
	elif broke and money >= SOLVENT:
		broke = false
		changed.emit()
	money = maxf(money, 0.0)


func objective() -> String:
	return guide().text


## The build as a checklist: [label, done]. The first pending entry is what guide() explains.
func checklist() -> Array[Array]:
	var steps: Array[Array] = []
	for slot: String in BUILD_ORDER:
		var filled := rig.total("ram") > 0.0 if slot == "ram0" else rig.part_in(slot) != ""
		steps.append([Lang.t(BUILD_ORDER[slot]), filled])
	steps.append([Lang.t("Plug it into the wall"), plugged])
	steps.append([Lang.t("Turn it on"), powered])
	steps.append([Lang.t("Publish your first AI"), not published.is_empty()])
	return steps


## The next useful thing to do: {"text", "target"}. Targets are "shelf", "part:<id>", "slot:<slot>", "visitor",
## "outlet", "power", "computer", "breaker", "fitting:<id>:<index>", "bay:<n>" (a server's front), "panel:<n>" (its controls), "move" (what is left to carry), "truck" or "".
func guide() -> Dictionary:
	match moving.stage:
		"coming": return _hint(Lang.t("Hiyori is on her way with the truck."), "")
		"loading": return _hint(Lang.t("Moving day: help Hiyori load the truck."), "move")
		"ready": return _hint(Lang.t("Everything is in the truck. Get in."), "truck")
		"unloading": return _hint(Lang.t("Help Hiyori put everything in its place."), "move")
	if tripped:
		return _hint(Lang.t("Too much power was drawn. Reset the breaker."), "breaker")
	if not power.out.is_empty():
		return _hint(power.blocker(power.out[0], self), "breaker")
	if held != "":
		return _guide_held()
	if loose.carried.get("kind", "") == "flat":
		return _hint(Lang.t("Throw the flattened box in the bin."), "bin")
	if delivery.arrived():
		return _hint(Lang.t("The courier is at the door. Sign for your delivery."), "delivery")
	if hiring.arrived():
		return _hint(Lang.t("%s is here for her interview. Sit down with her.", [Crew.ROLES[hiring.visitor].name]), "visitor")
	if not upkeep.online and users() >= 1.0:
		return _hint(Lang.t("The internet is down. Restart the router."), "router")
	var fitting := fittings.unplugged(self)
	if not fitting.is_empty():
		return _hint(Lang.t("Connect the %s.", [_fitting_name(fitting)]), "fitting:%s:%d" % fitting)
	fitting = fittings.idle(self) if temperature > Crew.WARM_ROOM else []
	if not fitting.is_empty():
		return _hint(Lang.t("Switch the %s on.", [_fitting_name(fitting)]), "fitting:%s:%d" % fitting)
	for slot: String in BUILD_ORDER:
		if rig.part_in(slot) != "" or (slot == "ram0" and rig.total("ram") > 0.0):
			continue
		var kind := Rig.slot_category(slot)
		var wrong := ""
		for id in inventory:
			if PartDB.category(id) == kind:
				var reason := rig.can_install(slot, id)
				if reason == "":
					return _hint(Lang.t("Take the %s from the shelf.", [PartDB.display_name(id)]), "part:" + id)
				wrong = reason
		for item in loose.items:
			if item.id != "" and PartDB.category(item.id) == kind and rig.can_install(slot, item.id) == "":
				var name := PartDB.display_name(item.id)
				var text := Lang.t("Unpack the %s.", [name]) if item.kind == "box" else Lang.t("Pick up the %s.", [name])
				return _hint(text, "loose:%d" % item.uid)
		if powered:
			return _hint(Lang.t("Turn the rig off to add the %s.", [Lang.t(BUILD_ORDER[slot]).to_lower()]), "power")
		if delivery.expects(kind):
			return _hint(Lang.t("Your order is on the way."), "")
		return _hint(wrong if wrong != "" else Lang.t("Buy a part at the computer: %s.", [Lang.t(BUILD_ORDER[slot]).to_lower()]), "computer")
	if not plugged:
		return _hint(Lang.t("Plug the rig into the wall outlet."), "outlet")
	if not powered:
		var problem := rig.missing_for_boot()
		return _hint(problem if problem != "" else Lang.t("Press the power button."), "computer" if problem != "" else "power")
	if models.is_empty():
		return _hint(Lang.t("Go to the computer and create your own AI."), "computer")
	if published.is_empty():
		return _hint(Lang.t("Teach your AI, train it, talk to it and publish it."), "computer")
	if rack.owned:
		return _guide_rack()
	return _hint(Lang.t("Users drift away: improve your AI or make a new one, and upgrade your PC."), "")


static func _fitting_name(fitting: Array) -> String:
	return Lang.t(Fittings.LIST[fitting[0]].name).to_lower()


func _guide_held() -> Dictionary:
	var item := PartDB.display_name(held)
	var slots: Array[String] = rack.all_slots() if PartDB.category(held) in ["switch", "node", "accel"] else Rig.SLOTS
	var reason := ""
	for slot in slots:
		if (Rack.slot_category(slot) if Rack.is_slot(slot) else Rig.slot_category(slot)) != PartDB.category(held) or part_in(slot) != "":
			continue
		var blocker := install_blocker(slot)
		if blocker == "":
			return _hint(Lang.t("Put the %s in the %s.", [item, Rack.slot_name(slot) if Rack.is_slot(slot) else Rig.slot_title(slot, held)]), "slot:" + slot)
		if blocker == Lang.t("Slide the server out first."):
			return _hint(blocker, "bay:" + slot.split("/")[1])
		if reason == "":
			reason = blocker
	if reason == Lang.t("Turn the rig off first."):
		return _hint(reason, "power")
	return _hint(Lang.t("%s Put it back.", [reason]) if reason != "" else Lang.t("Swap it with an installed part, or put it back."), "shelf")


func _guide_rack() -> Dictionary:
	if not rack.owned:
		return _hint(Lang.t("Next: buy a server rack at the computer."), "computer")
	if rack.online() > 0 and temperature > THROTTLE_AT and Places.hall(home):
		return _hint(Lang.t("The room is hot: buy an air conditioner for the warehouse."), "computer")
	# First what is half done, in any rack, and then the racks that are still empty.
	var bare := -1
	for frame in rack.live:
		var filled := range(frame * Rack.BAYS, (frame + 1) * Rack.BAYS).any(func(i: int) -> bool: return rack.nodes[i].id != "")
		if rack.switches[frame] == "":
			if filled:
				return _guide_switch(frame)
			if bare < 0:
				bare = frame
			continue
		for i in range(frame * Rack.BAYS, (frame + 1) * Rack.BAYS):
			var node := rack.nodes[i]
			if node.id == "" or node.on:
				continue
			if node.open:
				return _hint(Lang.t("Add cards, then slide the server back in."), "bay:%d" % i)
			var row := power.circuit_of("rack:%d" % frame, self)
			if node.cabled and power.limit(row, self) <= 0.0:
				return _hint(power.blocker(row, self), "breaker")
			return _hint(Lang.t("Turn the server on.") if node.cabled else Lang.t("Connect the server's power and network."), "panel:%d" % i)
	if bare == 0 or (bare > 0 and rack.online() > 0):
		return _guide_switch(bare)
	if range(rack.live * Rack.BAYS).any(func(i: int) -> bool: return rack.nodes[i].id == ""):
		for id in inventory:
			if PartDB.category(id) == "node":
				return _hint(Lang.t("Take the server and mount it in the rack."), "part:" + id)
	if rack.online() == 0:
		if delivery.expects("node"):
			return _hint(Lang.t("Your order is on the way."), "")
		return _hint(Lang.t("Buy a server at the computer."), "computer")
	return _hint(Lang.t("Servers online. Fill the rack!"), "")


func _guide_switch(frame: int) -> Dictionary:
	if "prop_net_switch" in inventory:
		return _hint(Lang.t("Take the network switch from the shelf."), "part:prop_net_switch")
	if delivery.expects("switch"):
		return _hint(Lang.t("Your order is on the way."), "")
	return _hint(Lang.t("Buy a network switch for the rack.") if frame == 0 else Lang.t("Buy a network switch for rack %d.", [frame + 1]), "computer")


static func _hint(text: String, target: String) -> Dictionary:
	return {"text": text, "target": target}


func buy_used(index: int) -> String:
	return _finish(used.buy(index, self))


func sell_scrap(index: int) -> String:
	return _finish(used.sell(index, self))


func accept_line(index: int) -> String:
	return _finish(inbox.accept(index, self))


func reject_line(index: int) -> String:
	return _finish(inbox.reject(index, self))


func set_review(enabled: bool) -> String:
	inbox.review = enabled
	return _done()


func answer_odd(junk: bool) -> String:
	return _finish(odd.answer(junk, self))


func add_drawing(title: String, cells: String) -> String:
	var reason := lab.vision.add_example(title, cells)
	if reason == "":
		lab.training = ""
		lab.solved.erase("vision")
	return _finish(reason)


func clear_drawings() -> String:
	lab.vision.set_data([], [])
	lab.training = ""
	return _done()


func cycle_maze(pos: Vector2i) -> String:
	lab.maze.cycle(pos)
	lab.training = ""
	return _done()


func train_lab(kind: String) -> String:
	return _finish(lab.set_training(kind, self))


# --- Persistence ---

func to_dict() -> Dictionary:
	var shelf := inventory.duplicate()
	if held != "":
		shelf.append(held)
	if extra != "":
		shelf.append(extra)
	return {
		"version": SAVE_VERSION, "money": money, "inventory": shelf, "orders": delivery.orders.duplicate(), "slots": rig.slots.duplicate(),
		"plugged": plugged, "tripped": tripped, "door_open": door_open, "lights": lights,
		"home": home, "owned_places": owned_places.duplicate(), "wired": wired.duplicate(), "box_fans": box_fans, "cooling_unit": cooling_unit, "temperature": temperature,
		"rack": rack.to_dict(), "fittings": fittings.to_dict(), "power": power.to_dict(), "moving": moving.to_dict(self), "mode": mode, "breaker_resets": breaker_resets,
		"upkeep": upkeep.to_dict(), "crew": crew.to_dict(), "mascot": mascot.to_dict(), "tasks": tasks.to_dict(),
		"hiring": hiring.to_dict(), "bounties": bounties.to_dict(),
		"market": market.to_dict(), "events": events.to_dict(), "used": used.to_dict(),
		"loose": loose.to_dict(), "inbox": inbox.to_dict(), "history": history.to_dict(), "lab": lab.to_dict(),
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
	# Saves from before the courier have no orders. A paid order drives over again.
	var orders: Variant = data.get("orders", [])
	if not orders is Array:
		return null
	for id: Variant in orders:
		if not (id is String and PartDB.has(id)):
			return null
		sim.delivery.order(id)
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
	# Saves from before there were places to buy live in the garage. The places come first: what lies about depends on them.
	var places: Variant = data.get("owned_places", [])
	for id: Variant in places if places is Array else []:
		if Places.LIST.has(str(id)) and not str(id) in sim.owned_places:
			sim.owned_places.append(str(id))
	sim.home = str(data.get("home", "garage")) if str(data.get("home", "garage")) in sim.owned_places else "garage"
	var rewired: Variant = data.get("wired", [])
	for id: Variant in rewired if rewired is Array else []:
		if Places.LIST.has(str(id)) and not str(id) in sim.wired:
			sim.wired.append(str(id))
	if bool(data.get("circuit_upgraded", false)) and not "garage" in sim.wired:
		sim.wired.append("garage")
	sim.rack.room = Places.racks(sim.home)
	sim.loose.settle_in(sim.home, sim.owned_places)
	# So do saves from before the crew, the dust, Blubi and the notebook.
	for part: Array in [[sim.upkeep, "upkeep"], [sim.crew, "crew"], [sim.mascot, "mascot"], [sim.tasks, "tasks"], [sim.bounties, "bounties"],
			[sim.fittings, "fittings"], [sim.market, "market"], [sim.events, "events"], [sim.used, "used"], [sim.inbox, "inbox"], [sim.loose, "loose"], [sim.history, "history"], [sim.lab, "lab"]]:
		if data.get(part[1]) is Dictionary:
			part[0].load_dict(data[part[1]])
	if data.get("hiring") is Dictionary:
		sim.hiring.load_dict(data.hiring, sim.crew)
	else: # Whoever was waiting in the garage in an older save has now sent her résumé.
		for role in sim.crew.known:
			if not role in sim.crew.hired:
				sim.hiring.applied(role)
	sim.mode = str(data.get("mode", "normal")) if MODES.has(data.get("mode", "normal")) else "normal"
	sim.breaker_resets = maxi(0, int(data.get("breaker_resets", 0)))
	sim.cooling_unit = bool(data.get("cooling_unit", false))
	if data.get("power") is Dictionary:
		sim.power.load_dict(data.power, sim.home)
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
	sim.lights = bool(data.get("lights", true))
	sim.box_fans = clampi(int(data.get("box_fans", 0)), 0, int(BOX_FAN.max))
	sim.temperature = clampf(float(data.get("temperature", AMBIENT)), AMBIENT, SHUTDOWN_AT)
	if not data.get("power") is Dictionary and "warehouse" in sim.owned_places:
		sim.power.suit("warehouse", sim) # From before the circuits: what ran goes on running.
	sim.active_model = clampi(int(data.get("active_model", 0)), 0, maxi(sim.models.size() - 1, 0))
	if data.get("moving") is Dictionary: # Last: what there is to carry comes from all the rest.
		sim.moving.load_dict(data.moving, sim)
	return sim


# --- Internals ---

func _tick_thermals(delta: float) -> void:
	var cooling := _all_cooling()
	# Solved exactly, so big machines and long steps do not make it swing: the excess over the air goes to source / loss.
	var air := AMBIENT + events.extra_heat()
	var source := heat_load() * WARMS
	var passive := _leak()
	var excess := temperature - air
	if excess < 0.0: # Colder than the air: the machines do nothing until it catches up.
		var goal := source / passive
		var catch_up := log((goal - excess) / goal) / passive if goal > 0.0 else INF
		if catch_up >= delta:
			excess = goal + (excess - goal) * exp(-passive * delta)
			delta = 0.0
		else:
			excess = 0.0
			delta -= catch_up
	if delta > 0.0:
		var loss := passive + cooling * COOLS
		var pace := loss / (1.0 if not Places.hall(home) else HALL_AIR if source / loss > excess else HALL_COOLS)
		excess = source / loss + (excess - source / loss) * exp(-pace * delta)
	temperature = clampf(air + excess, AMBIENT, 105.0)
	if temperature >= SHUTDOWN_AT and (powered or rack.online() > 0):
		_pc_off()
		rack.all_off()
		happened.emit("overheated", {})
		changed.emit()


func _trip() -> void:
	tripped = true
	_pc_off()
	rack.all_off()
	changed.emit()


func _pc_off() -> void:
	powered = false
	training = false
	renting = false
	lab.training = ""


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
