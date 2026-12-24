class_name Crew
extends RefCounted
## The specialists the player can hire. Each one takes care of a single problem that can also be solved by hand.
## They are paid by the minute; without money they stop working and nothing is lost.

const ORDER: Array[String] = ["engineer", "electrician", "cleaner", "curator", "network"]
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
}
const SPEED := 1.1
const BILL := 0.75
const CIRCUIT := 1.15
const LOYALTY := 0.75 ## Users leave at this share of the usual pace.
const REPAIR := 0.08 ## Wear undone per minute.
const SWEEP := 0.12 ## Dust removed per minute.
const PACE := {"electrician": 8.0, "cleaner": 14.0, "curator": 20.0, "network": 8.0} ## Seconds each job takes.

var hired: Array[String] = []
var known: Array[String] = [] ## Roles that were unlocked once stay available.
var _wait := {} ## role -> seconds into the job at hand.


## Hired and being paid.
func working(role: String, sim: GameSim) -> bool:
	return role in hired and not sim.broke


func wages() -> float:
	var sum := 0.0
	for role in hired:
		sum += float(ROLES[role].wage)
	return sum


func _earned(role: String, sim: GameSim) -> bool:
	match role:
		"engineer": return sim.powered
		"electrician": return sim.breaker_resets > 0 or sim.circuit_load() >= 400.0
		"cleaner": return sim.upkeep.cleaned >= 4
		"curator": return sim.models.any(func(item: TextModel) -> bool: return item.sentences.size() >= 20)
		"network": return sim.upkeep.reconnected > 0 or sim.users() >= 40.0
	return false


func tick(sim: GameSim, delta: float, rng: RandomNumberGenerator) -> void:
	for role in ORDER:
		if not role in known and _earned(role, sim):
			known.append(role)
			sim.happened.emit("unlocked", {"role": role})
			sim.changed.emit()
	if working("engineer", sim):
		sim.upkeep.wear = maxf(0.0, sim.upkeep.wear - REPAIR / 60.0 * delta)
	if working("cleaner", sim):
		sim.upkeep.dust = maxf(0.0, sim.upkeep.dust - SWEEP / 60.0 * delta)
	for role: String in PACE:
		if not working(role, sim) or not _has_job(role, sim):
			_wait.erase(role)
			continue
		_wait[role] = float(_wait.get(role, 0.0)) + delta
		if _wait[role] >= float(PACE[role]):
			_wait.erase(role)
			_do_job(role, sim, rng)


## Whether she has something to walk to right now.
func _has_job(role: String, sim: GameSim) -> bool:
	match role:
		"electrician": return sim.tripped and sim.circuit_load() <= sim.circuit_limit()
		"cleaner": return not sim.upkeep.mess.is_empty()
		"curator": return sim.model() != null and not sim.model().gathered_or_bought().is_empty()
		"network": return not sim.upkeep.online
	return false


## The job she is doing, for the view: "breaker", "mess:<spot>", "router", "bench", "computer" or "".
func job(role: String, sim: GameSim) -> String:
	if not working(role, sim):
		return ""
	match role:
		"engineer": return "bench" if sim.upkeep.wear > 0.02 and sim.powered else ""
		"electrician": return "breaker" if _has_job(role, sim) else ""
		"cleaner": return "mess:%d" % sim.upkeep.mess[0] if _has_job(role, sim) else "bench" if sim.upkeep.dust > 0.1 else ""
		"curator": return "computer" if sim.model() != null and sim.training else ""
		"network": return "router" if _has_job(role, sim) else ""
	return ""


func _do_job(role: String, sim: GameSim, _rng: RandomNumberGenerator) -> void:
	match role:
		"electrician": sim.tripped = false
		"cleaner": sim.upkeep.mess.pop_front()
		"network": sim.upkeep.online = true
		"curator":
			var removed := sim.model().drop_repeated()
			if removed == "":
				return
			sim.happened.emit("curated", {"line": removed})
			sim.changed.emit()
			return
	sim.happened.emit("fixed", {"role": role})
	sim.changed.emit()


func to_dict() -> Dictionary:
	return {"hired": hired.duplicate(), "known": known.duplicate()}


func load_dict(data: Dictionary) -> void:
	for entry: Array in [[hired, data.get("hired", [])], [known, data.get("known", [])]]:
		entry[0].clear()
		if entry[1] is Array:
			for role: Variant in entry[1]:
				if str(role) in ORDER and not str(role) in entry[0]:
					entry[0].append(str(role))
	for role in hired:
		if not role in known:
			known.append(role)
