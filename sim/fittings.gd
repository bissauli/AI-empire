class_name Fittings
extends RefCounted
## What is bolted to a building with a hall: air conditioners, batteries, a generator and the cold aisle.
## They stay with the building when one moves, and work only where one lives. Each machine is connected, switched on and
## cleaned on its own.

const LIST := {
	"wall_ac": {"name": "Wall air conditioner", "price": 1800.0, "watts": 900.0, "cooling": 900.0, "max": 6, "note": "hangs high on the wall and cools the whole room"},
	"crac": {"name": "Precision cooler", "price": 9500.0, "watts": 2600.0, "cooling": 3200.0, "max": 4, "note": "the big one that server halls use"},
	"battery": {"name": "Battery bank", "price": 6000.0, "watts": 60.0, "cooling": 0.0, "max": 2, "note": "8 racks keep running through a blackout"},
	"generator": {"name": "Diesel generator", "price": 18000.0, "watts": 0.0, "cooling": 0.0, "max": 1, "note": "20,000 W more, and no blackout turns you off"},
	"aisle": {"name": "Cold aisle", "price": 7000.0, "watts": 0.0, "cooling": 0.0, "max": 1, "note": "keeps the cold air between the racks: 25% more cooling"},
}
const COOLERS: Array[String] = ["wall_ac", "crac"] ## The ones with a switch and a filter.
const GENERATOR_WATTS := 20000.0
const BATTERY_RACKS := 8 ## Racks that each bank keeps running.
const AISLE := 1.25 ## Times what every cooling machine of the room does.
const DIRT_LOSS := 0.45 ## Cooling lost with the filter full.
const DIRT_TIME := 840.0 ## Seconds of work that fill a filter.
const BATTERY_LASTS := 90.0 ## Seconds a full charge keeps its racks on.
const BATTERY_FILLS := 180.0
const GENERATOR_STARTS := 8.0 ## Seconds it takes in a blackout.

var counts := {} ## place id -> {fitting id: how many}
var units := {} ## "place/fitting" -> [{plugged, on, dirt}]
var charge := {} ## place -> 0 to 1, of all its batteries.
var _started := 0.0 ## Seconds the generator has been starting.
var _dropped: Array[int] = [] ## Servers that this blackout switched off.
var _pc := {} ## What the PC was doing when it went off: {training, renting, lab}.
var _kept := 0 ## Servers that were on when the blackout came, while none goes off.


## How many there are where one lives.
func count(id: String, sim: GameSim) -> int:
	return int(counts.get(sim.home, {}).get(id, 0))


func add(id: String, place: String, amount: int = 1) -> void:
	var here: Dictionary = counts.get_or_add(place, {})
	here[id] = clampi(int(here.get(id, 0)) + amount, 0, int(LIST[id].max))


## One machine: {plugged, on, dirt}. Those nobody touched are connected, on and clean.
func unit(id: String, index: int, place: String) -> Dictionary:
	var list: Array = units.get_or_add(place + "/" + id, [])
	while list.size() <= index:
		list.append({"plugged": true, "on": true, "dirt": 0.0})
	return list[index]


## The first machine here that passes `test(id, index, unit)`: [id, index], or nothing.
func find(sim: GameSim, test: Callable) -> Array:
	for id: String in LIST:
		for i in count(id, sim):
			if test.call(id, i, unit(id, i, sim.home)):
				return [id, i]
	return []


func unplugged(sim: GameSim) -> Array:
	return find(sim, func(_id: String, _i: int, it: Dictionary) -> bool: return not it.plugged)


## A connected cooler that is switched off.
func idle(sim: GameSim) -> Array:
	return find(sim, func(id: String, _i: int, it: Dictionary) -> bool: return id in COOLERS and it.plugged and not it.on)


## Connected ones.
func plugged(id: String, sim: GameSim) -> int:
	return range(count(id, sim)).filter(func(i: int) -> bool: return unit(id, i, sim.home).plugged).size()


func running(id: String, index: int, sim: GameSim) -> bool:
	if index >= count(id, sim):
		return false
	var it := unit(id, index, sim.home)
	return it.plugged and it.on and not sim.power.is_out(sim.power.circuit_of(id, sim), sim) and sim.has_current()


## What all of them add up to here: "watts" of those switched on, "cooling" of those that run.
func total(key: String, sim: GameSim) -> float:
	var sum := 0.0
	for id: String in LIST:
		var each := float(LIST[id].get(key, 0.0))
		for i in count(id, sim) if each > 0.0 else 0:
			var it := unit(id, i, sim.home)
			if key == "cooling":
				sum += each * (1.0 - DIRT_LOSS * it.dirt) if running(id, i, sim) else 0.0
			elif it.plugged and it.on:
				sum += each
	return sum


func blocker(id: String, sim: GameSim) -> String:
	if not LIST.has(id):
		return Lang.t("Unknown part.")
	if not Places.hall(sim.home):
		return Lang.t("This place has no room for it.")
	if count(id, sim) >= int(LIST[id].max):
		return Lang.t("Already installed.") if int(LIST[id].max) == 1 else Lang.t("There is no room for another one.")
	return ""


# --- Blackouts ---

## Of the batteries here, 0 to 1.
func battery(sim: GameSim) -> float:
	return float(charge.get(sim.home, 1.0))


func generator_on(sim: GameSim) -> bool:
	return plugged("generator", sim) > 0 and generator_in(sim) <= 0.0


## Seconds until it gives current, in a blackout. 0 if there is nothing to wait for.
func generator_in(sim: GameSim) -> float:
	return maxf(0.0, GENERATOR_STARTS - _started) if sim.events.happening("blackout") and plugged("generator", sim) > 0 else 0.0


func blackout_begins(sim: GameSim) -> void:
	leave()
	_kept = sim.rack.online()
	_cut(sim)


func blackout_ends(sim: GameSim) -> void:
	if _kept > 0 and sim.rack.online() >= _kept:
		sim.tasks.note("dark", sim)
	leave()


## Nothing of the last blackout matters any more.
func leave() -> void:
	_started = 0.0
	_dropped.clear()
	_pc = {}
	_kept = 0


## Switches off whatever is left without current.
func _cut(sim: GameSim) -> void:
	if sim.powered and not sim.has_current():
		_pc = {"training": sim.training, "renting": sim.renting, "lab": sim.lab.training}
		sim._pc_off()
	for i in sim.rack.nodes.size():
		if sim.rack.nodes[i].on and not sim.has_current(i / Rack.BAYS):
			sim.rack.nodes[i].on = false
			_dropped.append(i)
			_kept = 0
	sim.changed.emit()


## The generator gives current: what the blackout switched off comes back.
func _bring_back(sim: GameSim) -> void:
	for i in _dropped:
		if sim.rack.ready(i) and sim.power.blocker(sim.power.circuit_of("rack:%d" % (i / Rack.BAYS), sim), sim) == "":
			sim.rack.nodes[i].on = true
	_dropped.clear()
	if not _pc.is_empty() and not sim.powered and sim.toggle_power() == "":
		sim.training = _pc.training and sim.training_blocker() == ""
		sim.renting = _pc.renting
		sim.lab.training = _pc.lab
	_pc = {}
	sim.power.check(sim)
	sim.happened.emit("generator", {})
	sim.changed.emit()


func tick(sim: GameSim, delta: float) -> void:
	if generator_in(sim) > 0.0:
		_started += delta
		if generator_on(sim):
			_bring_back(sim)
	for id in COOLERS:
		for i in count(id, sim):
			if running(id, i, sim):
				var it := unit(id, i, sim.home)
				it.dirt = minf(1.0, it.dirt + delta / DIRT_TIME)
	var banks := plugged("battery", sim)
	if banks == 0:
		return
	if sim.has_current():
		if not sim.power.is_out("cooling", sim):
			charge[sim.home] = minf(1.0, battery(sim) + delta / BATTERY_FILLS)
	elif range(BATTERY_RACKS * banks).any(func(frame: int) -> bool: return sim.rack.online_in(frame) > 0):
		charge[sim.home] = maxf(0.0, battery(sim) - delta / BATTERY_LASTS)
		if battery(sim) <= 0.0:
			_cut(sim)


# --- Persistence ---

func to_dict() -> Dictionary:
	return {"counts": counts.duplicate(true), "units": units.duplicate(true), "charge": charge.duplicate(), "started": _started}


## Saves from before each machine was looked after have only the counts: all of them connected, on and clean.
func load_dict(data: Dictionary) -> void:
	counts.clear()
	units.clear()
	charge.clear()
	var saved: Dictionary = data.counts if data.get("counts") is Dictionary else data
	for place: Variant in saved:
		if not (Places.LIST.has(str(place)) and Places.hall(str(place)) and saved[place] is Dictionary):
			continue
		for id: Variant in saved[place]:
			if LIST.has(str(id)):
				add(str(id), str(place), int(saved[place][id]))
		var full: Variant = data.get("charge")
		charge[str(place)] = clampf(float(full.get(place, 1.0)), 0.0, 1.0) if full is Dictionary else 1.0
	var looked: Variant = data.get("units")
	for place: String in counts if looked is Dictionary else {}:
		for id: String in counts[place]:
			var list: Variant = looked.get(place + "/" + id)
			for i in mini(list.size(), counts[place][id]) if list is Array else 0:
				if list[i] is Dictionary:
					unit(id, i, place).merge({"plugged": bool(list[i].get("plugged", true)), "on": bool(list[i].get("on", true)), "dirt": clampf(float(list[i].get("dirt", 0.0)), 0.0, 1.0)}, true)
	_started = maxf(0.0, float(data.get("started", 0.0)))
