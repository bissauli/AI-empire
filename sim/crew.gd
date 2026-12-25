class_name Crew
extends RefCounted
## The specialists the player can hire. Each one takes care of a single problem that can also be solved by hand.
## How they get the job is in hiring.gd. Whoever was sent home to improve works better or asks for less.
## They are paid by the minute; without money they stop working and nothing is lost.

const ORDER: Array[String] = ["engineer", "electrician", "cleaner", "curator", "network", "cooler", "support", "assembler"]
const ROLES := {
	"engineer": {
		"name": "Akane", "title": "Engineer", "category": "Hardware", "fee": 120.0, "wage": 5.0,
		"problem": "Parts work loose and the thermal paste dries: up to 40% less speed.",
		"effect": "+10% speed, and she undoes the wear while the PC runs.",
		"without": "Turn the PC off and service it yourself with the thermal paste.",
		"unlock": "Build your PC and turn it on.",
	},
	"electrician": {
		"name": "Hikari", "title": "Electrician", "category": "Power", "fee": 200.0, "wage": 6.0,
		"problem": "The power bill, and a breaker that trips when you ask for too much.",
		"effect": "-25% power bill, +15% breaker limit, and she resets the breaker.",
		"without": "Watch the load and walk to the panel every time it trips.",
		"unlock": "Reset a tripped breaker, or draw 400 W.",
	},
	"cleaner": {
		"name": "Sora", "title": "Cleaner", "category": "Upkeep", "fee": 100.0, "wage": 4.0,
		"problem": "Dust chokes the fans: up to 60% less cooling. Blubi leaves things on the floor.",
		"effect": "She keeps the dust down and picks up what Blubi drops.",
		"without": "Wipe the PC and pick things up by hand.",
		"unlock": "Clean or pick up 4 things yourself.",
	},
	"curator": {
		"name": "Yuki", "title": "Data curator", "category": "Data", "fee": 180.0, "wage": 6.0,
		"problem": "Junk and repeated sentences fill the memory and teach nothing.",
		"effect": "Bought data arrives without junk, users write twice as much, and she removes repeated data that you did not write.",
		"without": "Read the list and delete the useless lines yourself.",
		"unlock": "Own an AI with 20 sentences.",
	},
	"network": {
		"name": "Rin", "title": "Network technician", "category": "Network", "fee": 250.0, "wage": 7.0,
		"problem": "The line drops every few minutes, and your users pay nothing until it is back.",
		"effect": "She brings the line back in seconds, and users leave 25% slower.",
		"without": "Restart the router yourself when it blinks red.",
		"unlock": "Restart the router once, or have 40 users.",
	},
	"cooler": {
		"name": "Ameko", "title": "Cooling technician", "category": "Cooling", "fee": 160.0, "wage": 5.0,
		"problem": "Over 70 degrees the PC slows down, and at 98 it shuts down.",
		"effect": "+15% cooling, and she takes 10 degrees off when it goes over 70.",
		"without": "Open the garage door, use eco mode or buy fans.",
		"unlock": "Reach 65 degrees, or buy a box fan.",
	},
	"support": {
		"name": "Shapell", "title": "User support", "category": "Users", "fee": 220.0, "wage": 6.0,
		"problem": "Users with questions nobody answers pay less and leave.",
		"effect": "Users pay 15% more and leave 10% slower.",
		"without": "Publish better versions more often to bring new users.",
		"unlock": "Have 15 users.",
	},
	"assembler": {
		"name": "Shiki", "title": "Assembler", "category": "Assembly", "fee": 140.0, "wage": 5.0,
		"problem": "The parts you buy do nothing until they leave the shelf.",
		"effect": "With the PC off, she takes parts from the shelf and fits them in its empty slots.",
		"without": "Carry each part to the bench and fit it yourself.",
		"unlock": "Fit 8 parts in your PC.",
	},
}
const SPEED := 1.1
const BILL := 0.75
const CIRCUIT := 1.15
const LOYALTY := 0.75 ## Users leave at this share of the usual pace.
const REPAIR := 0.08 ## Wear undone per minute.
const SWEEP := 0.12 ## Dust removed per minute.
const COOLING := 1.15
const COOL_DOWN := 10.0 ## Degrees she takes off each time.
const WARM_ROOM := 60.0 ## Degrees at which a cooler that is off is missed.
const DIRTY := 0.5 ## Dirt of a filter worth a trip.
const PAY := 1.15
const PATIENCE := 0.9 ## Users leave at this share of the usual pace with someone to answer them.
const PACE := {"electrician": 8.0, "cleaner": 14.0, "curator": 20.0, "network": 8.0, "cooler": 12.0, "assembler": 12.0} ## Seconds each job takes.

const BETTER := 1.25 ## What somebody who improved does, times what she did before.
const DISCOUNT := 1.0 ## Dollars per minute less from whoever improved what she asks for.

var hired: Array[String] = []
var better := {} ## role -> what she improved: "skill", "pay" (see Hiring.KINDS)
var known: Array[String] = [] ## Roles that were unlocked once stay available.
var left_empty: Array[String] = [] ## Slots the player emptied: the assembler leaves them alone.
var _wait := {} ## role -> seconds into the job at hand.


## Hired and being paid.
func working(role: String, sim: GameSim) -> bool:
	return role in hired and not sim.broke


func wages() -> float:
	var sum := 0.0
	for role in hired:
		sum += wage(role)
	return sum


func has_better(role: String, kind: String) -> bool:
	return kind in better.get(role, [])


func wage(role: String) -> float:
	return float(ROLES[role].wage) - (DISCOUNT if has_better(role, "pay") else 0.0)


## How much of her usual work she does.
func skill(role: String) -> float:
	return BETTER if has_better(role, "skill") else 1.0


## `factor` is what she multiplies something by. 1 if she is not working, and further from 1 if she improved.
func gain(role: String, factor: float, sim: GameSim) -> float:
	return 1.0 + (factor - 1.0) * skill(role) if working(role, sim) else 1.0


func _earned(role: String, sim: GameSim) -> bool:
	match role:
		"engineer": return sim.powered
		"electrician": return sim.breaker_resets > 0 or sim.circuit_load() >= 400.0
		"cleaner": return sim.upkeep.cleaned >= 4
		"curator": return sim.models.any(func(item: TextModel) -> bool: return item.sentences.size() >= 20)
		"network": return sim.upkeep.reconnected > 0 or sim.users() >= 40.0
		"cooler": return sim.temperature >= 65.0 or sim.box_fans > 0
		"support": return sim.users() >= 15.0
		"assembler": return Rig.SLOTS.filter(func(slot: String) -> bool: return sim.rig.part_in(slot) != "").size() >= 8
	return false


func tick(sim: GameSim, delta: float, rng: RandomNumberGenerator) -> void:
	for role in ORDER:
		if not role in known and _earned(role, sim):
			known.append(role)
			sim.hiring.applied(role)
			sim.happened.emit("unlocked", {"role": role})
			sim.changed.emit()
	if working("engineer", sim):
		sim.upkeep.wear = maxf(0.0, sim.upkeep.wear - REPAIR * skill("engineer") / 60.0 * delta)
	if working("cleaner", sim):
		sim.upkeep.dust = maxf(0.0, sim.upkeep.dust - SWEEP * skill("cleaner") / 60.0 * delta)
	for role: String in PACE:
		if not working(role, sim) or not _has_job(role, sim) or sim.moving.busy():
			_wait.erase(role)
			continue
		_wait[role] = float(_wait.get(role, 0.0)) + delta * skill(role)
		if _wait[role] >= float(PACE[role]):
			_wait.erase(role)
			_do_job(role, sim, rng)


## Whether she has something to walk to right now.
func _has_job(role: String, sim: GameSim) -> bool:
	match role:
		"electrician": return _electric_job(sim) != ""
		"cleaner": return not sim.upkeep.mess.is_empty()
		"curator": return sim.model() != null and not sim.model().gathered_or_bought().is_empty()
		"network": return not sim.upkeep.online
		"cooler": return not _cooler_job(sim).is_empty() or (sim.powered and sim.temperature > GameSim.THROTTLE_AT)
		"assembler": return not next_part(sim).is_empty()
	return false


func _electric_job(sim: GameSim) -> String:
	if sim.power.to_reset(sim) != "":
		return "breaker"
	var fitting := sim.fittings.unplugged(sim)
	return "plug:%s:%d" % fitting if not fitting.is_empty() else ""


## A cooler to switch on or a filter to clean: ["on" or "filter", id, index], or nothing.
func _cooler_job(sim: GameSim) -> Array:
	if sim.temperature > WARM_ROOM:
		var idle := sim.fittings.idle(sim)
		if not idle.is_empty() and sim.power.has_room("cooling", float(Fittings.LIST[idle[0]].watts), sim):
			return ["on"] + idle
	var dirty := sim.fittings.find(sim, func(_id: String, _i: int, it: Dictionary) -> bool: return it.dirt > DIRTY)
	return ["filter"] + dirty if not dirty.is_empty() else []


## The next part the assembler would fit: [slot, id], or nothing. The case is the player's choice.
func next_part(sim: GameSim) -> Array[String]:
	if sim.powered:
		return []
	for slot in Rig.SLOTS:
		if slot == "case" or slot in left_empty or sim.rig.part_in(slot) != "":
			continue
		var best := ""
		for id in sim.inventory:
			if sim.rig.can_install(slot, id) == "" and (best == "" or PartDB.price(id) > PartDB.price(best)):
				best = id
		if best != "":
			return [slot, best]
	return []


## 0 to 1: how far she is into the job at hand.
func progress(role: String) -> float:
	return float(_wait.get(role, 0.0)) / float(PACE.get(role, 1.0))


## The job she is doing, for the view: "breaker", "plug:<id>:<index>", "filter:<id>:<index>" (also to switch
## that cooler on), "mess:<spot>", "dust", "router", "bench", "computer",
## "fan", "desk", "install:<slot>:<part>", "move" on moving day, or "".
func job(role: String, sim: GameSim) -> String:
	if sim.moving.busy():
		return "move" if sim.moving.helpers.has(role) else ""
	if not working(role, sim):
		return ""
	match role:
		"engineer": return "bench" if sim.upkeep.wear > 0.02 and sim.powered else ""
		"electrician": return _electric_job(sim)
		"cleaner": return "mess:%d" % sim.upkeep.mess[0] if _has_job(role, sim) else "dust" if sim.upkeep.dust > 0.1 else ""
		"curator": return "computer" if sim.model() != null and sim.training else ""
		"network": return "router" if _has_job(role, sim) else ""
		"cooler":
			var next := _cooler_job(sim)
			if not next.is_empty():
				return "filter:%s:%d" % next.slice(1)
			return "fan" if sim.powered and sim.temperature > 55.0 else ""
		"support": return "desk" if sim.users() >= 1.0 and sim.upkeep.online else ""
		"assembler":
			var next := next_part(sim)
			return "install:%s:%s" % next if not next.is_empty() else ""
	return ""


func _do_job(role: String, sim: GameSim, _rng: RandomNumberGenerator) -> void:
	var news := {"role": role, "job": job(role, sim)}
	match role:
		"electrician":
			if news.job == "breaker":
				sim.power.mend(sim)
			else:
				var fitting := sim.fittings.unplugged(sim)
				sim.plug_fitting(fitting[0], fitting[1])
		"cleaner": sim.upkeep.mess.pop_front()
		"network": sim.upkeep.online = true
		"cooler":
			var next := _cooler_job(sim)
			if next.is_empty():
				sim.temperature = maxf(GameSim.AMBIENT, sim.temperature - COOL_DOWN)
			elif next[0] == "on":
				sim.toggle_fitting(next[1], next[2])
			else:
				sim.fittings.unit(next[1], next[2], sim.home).dirt = 0.0
		"assembler":
			var next := next_part(sim)
			sim.inventory.erase(next[1])
			sim.rig.slots[next[0]] = next[1]
			news["part"] = next[1]
		"curator":
			var removed := sim.model().drop_repeated()
			if removed == "":
				return
			sim.happened.emit("curated", {"line": removed})
			sim.changed.emit()
			return
	sim.happened.emit("fixed", news)
	sim.changed.emit()


func to_dict() -> Dictionary:
	return {"hired": hired.duplicate(), "known": known.duplicate(), "left_empty": left_empty.duplicate(), "better": better.duplicate(true)}


func load_dict(data: Dictionary) -> void:
	for entry: Array in [[hired, data.get("hired", [])], [known, data.get("known", [])]]:
		entry[0].clear()
		if entry[1] is Array:
			for role: Variant in entry[1]:
				if str(role) in ORDER and not str(role) in entry[0]:
					entry[0].append(str(role))
	left_empty.clear()
	if data.get("left_empty") is Array:
		for slot: Variant in data.left_empty:
			if str(slot) in Rig.SLOTS:
				left_empty.append(str(slot))
	better.clear()
	if data.get("better") is Dictionary:
		for role: String in data.better:
			if role in ORDER and data.better[role] is Array:
				better[role] = (data.better[role] as Array).filter(func(kind: Variant) -> bool: return kind in Hiring.KINDS)
	for role in hired:
		if not role in known:
			known.append(role)
