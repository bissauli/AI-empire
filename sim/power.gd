class_name Power
extends RefCounted
## The circuits of each place, each with its own breaker behind the main one, which is GameSim.tripped.
## What they grow stays with the building. A small place has a single circuit until its cooling gets a line of its own.

## First the watts it comes with (0: it is not there until it is bought), then [watts, price] of each step.
## The room of a small place is today's wiring: it grows by rewiring.
const SMALL := {"room": [], "cooling": [0, [1500, 400], [3000, 900]]}
const HALL := {"room": [3000, [6000, 900]], "cooling": [6000, [12000, 2500], [20000, 4500]],
	"row_a": [16000, [36000, 4000], [64000, 8000]], "row_b": [0, [16000, 3000], [36000, 4000], [64000, 8000]]}
const NAMES := {"room": "Room", "cooling": "Cooling", "row_a": "Racks 1 to 8", "row_b": "Racks 9 to 16"}
const STRAINED := 0.9 ## Share of the limit that is told as a strain.
const RELAXED := 0.85 ## Under this it can be told again.
const EVERY := 0.5 ## Seconds between looks at the load.

var levels := {} ## place -> {circuit: step}
var out: Array[String] = [] ## Circuits whose own breaker is down, here.
var _strained: Array[String] = []
var _wait := 0.0


static func _steps(id: String, place: String) -> Array:
	return (HALL if Places.hall(place) else SMALL).get(id, [])


static func _watts(steps: Array, step: int) -> float:
	return float(steps[step][0] if step > 0 else steps[0])


func _level(id: String, place: String) -> int:
	return int(levels.get(place, {}).get(id, 0))


## The ones this kind of place can have, in order.
func circuits(sim: GameSim) -> Array[String]:
	var list: Array[String] = []
	list.assign((HALL if Places.hall(sim.home) else SMALL).keys())
	return list


func limit(id: String, sim: GameSim) -> float:
	var steps := _steps(id, sim.home)
	if steps.is_empty():
		return sim.mains() if id == "room" else 0.0
	return _watts(steps, _level(id, sim.home))


## What is switched on in it, even if its breaker is down.
func load(id: String, sim: GameSim, mode: String = "") -> float:
	var sum := sim.rig_watts(mode) if id == "room" and sim.powered else 0.0
	if id == circuit_of("cooling", sim):
		sum += sim.box_fans * float(GameSim.BOX_FAN.watts) + (float(GameSim.COOLING_UNIT.watts) if sim.cooling_unit else 0.0) + sim.fittings.total("watts", sim)
	if id == circuit_of("rack:0", sim):
		sum += sim.rack.total("watts", 0, Places.RACK_ROW)
	elif id == "row_b":
		sum += sim.rack.total("watts", Places.RACK_ROW)
	return sum


## Its own breaker, or the main one. In a small place the main one is the room's, and the cooling's line does not go through it.
func is_out(id: String, sim: GameSim) -> bool:
	return id in out or (sim.tripped and (id == "room" or Places.hall(sim.home)))


## "none" (not bought), "ok", "strained" or "out".
func state(id: String, sim: GameSim) -> String:
	if limit(id, sim) <= 0.0:
		return "none"
	if is_out(id, sim):
		return "out"
	return "strained" if self.load(id, sim) >= limit(id, sim) * STRAINED else "ok"


## Of "pc", "fan", "cooling", "wall_ac", "crac", "battery" or "rack:<frame>". The rest hangs from none.
func circuit_of(what: String, sim: GameSim) -> String:
	var hall := Places.hall(sim.home)
	match what.get_slice(":", 0):
		"pc": return "room"
		"fan", "cooling", "wall_ac", "crac", "battery": return "cooling" if hall or _level("cooling", sim.home) > 0 else "room"
		"rack": return "room" if not hall else "row_a" if int(what.get_slice(":", 1)) < Places.RACK_ROW else "row_b"
	return ""


## Why nothing starts there, or "".
func blocker(id: String, sim: GameSim) -> String:
	if limit(id, sim) <= 0.0:
		return Lang.t("The second row has no circuit yet: add it at the panel.")
	if sim.tripped and is_out(id, sim):
		return Lang.t("The breaker is tripped. Reset it at the panel.")
	return Lang.t("The %s circuit is out: reset it at the panel.", [Lang.t(NAMES[id])]) if is_out(id, sim) else ""


## Whether `watts` more fit there and in the whole place.
func has_room(id: String, watts: float, sim: GameSim) -> bool:
	return not is_out(id, sim) and self.load(id, sim) + watts <= limit(id, sim) and sim.circuit_load() + watts <= sim.circuit_limit()


## {watts, price}, or {} when it does not grow any more.
func next_step(id: String, sim: GameSim) -> Dictionary:
	var steps := _steps(id, sim.home)
	var step := _level(id, sim.home) + 1
	return {"watts": float(steps[step][0]), "price": float(steps[step][1])} if step < steps.size() else {}


func expand(id: String, sim: GameSim) -> String:
	if sim.moving.busy():
		return sim.moving_blocker()
	var step := next_step(id, sim)
	if step.is_empty():
		return Lang.t("This circuit does not get any bigger.")
	if not sim._pay(step.price):
		return Lang.t("Not enough money.")
	_raise(id, sim.home)
	return sim._done()


func _raise(id: String, place: String) -> void:
	levels.get_or_add(place, {})[id] = _level(id, place) + 1


func reset(id: String, sim: GameSim) -> String:
	if sim.moving.busy():
		return sim.moving_blocker()
	var mains := id == "room" and not Places.hall(sim.home)
	if not (sim.tripped if mains else id in out):
		return Lang.t("The breaker is fine.")
	if self.load(id, sim) > limit(id, sim):
		return Lang.t("Switch something off or make this circuit bigger first.")
	if mains:
		return sim.reset_breaker()
	out.erase(id)
	sim.breaker_resets += 1
	return sim._finish(check(sim)) # Together with the rest it can be too much for the main one.


## Whether the main breaker would hold.
func mains_fit(sim: GameSim) -> bool:
	return sim.circuit_load() <= sim.circuit_limit() if Places.hall(sim.home) else self.load("room", sim) <= limit("room", sim)


## The breaker that can be put back right now, for whoever looks after them: "main", a circuit or "".
func to_reset(sim: GameSim) -> String:
	if sim.tripped and mains_fit(sim):
		return "main"
	for id in out:
		if self.load(id, sim) <= limit(id, sim) and sim.circuit_load() + self.load(id, sim) <= sim.circuit_limit():
			return id
	return ""


func mend(sim: GameSim) -> void:
	var id := to_reset(sim)
	if id == "main":
		sim.tripped = false
	out.erase(id)
	check(sim)


## Trips what is overloaded: first each circuit, then the main one. Returns "" or what to tell.
func check(sim: GameSim) -> String:
	var why := ""
	for id in circuits(sim):
		if state(id, sim) in ["ok", "strained"] and self.load(id, sim) > limit(id, sim):
			why = _trip(id, sim)
	if not sim.tripped and not mains_fit(sim):
		why = _trip_main(sim)
	return why


func _trip_main(sim: GameSim) -> String:
	sim._trip()
	return Lang.t("The breaker tripped: too much load on this circuit.")


func _trip(id: String, sim: GameSim) -> String:
	if id == "room" and not Places.hall(sim.home):
		return _trip_main(sim)
	out.append(id)
	if id == "room":
		sim._pc_off()
	for i in sim.rack.nodes.size():
		if circuit_of("rack:%d" % (i / Rack.BAYS), sim) == id:
			sim.rack.nodes[i].on = false
	sim.happened.emit("circuit", {"circuit": id})
	sim.changed.emit()
	return Lang.t("The %s breaker tripped: too much load on it.", [Lang.t(NAMES[id])])


func tick(sim: GameSim, delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = EVERY
	for id in circuits(sim):
		var most := limit(id, sim)
		var share := self.load(id, sim) / most if most > 0.0 and not is_out(id, sim) else 0.0
		if share < RELAXED:
			_strained.erase(id)
		elif share >= STRAINED and not id in _strained:
			_strained.append(id)
			sim.happened.emit("strain", {"circuit": id})


## The home changes: the breakers left behind do not matter.
func leave() -> void:
	out.clear()
	_strained.clear()


## Grows the circuits of a hall until everything in it can be on. For the shortcuts and for saves from before the circuits.
func suit(place: String, sim: GameSim) -> void:
	var needs := {"room": sim.rig_watts(), "row_a": sim.rack.rated("watts", 0, Places.RACK_ROW), "row_b": sim.rack.rated("watts", Places.RACK_ROW),
		"cooling": sim.box_fans * float(GameSim.BOX_FAN.watts) + (float(GameSim.COOLING_UNIT.watts) if sim.cooling_unit else 0.0)}
	for id: String in Fittings.LIST:
		needs.cooling += int(sim.fittings.counts.get(place, {}).get(id, 0)) * float(Fittings.LIST[id].watts)
	for id: String in needs:
		var steps := _steps(id, place)
		while _level(id, place) < steps.size() - 1 and _watts(steps, _level(id, place)) < needs[id]:
			_raise(id, place)


func to_dict() -> Dictionary:
	return {"levels": levels.duplicate(true), "out": out.duplicate()}


func load_dict(data: Dictionary, home: String) -> void:
	levels.clear()
	out.clear()
	var saved: Variant = data.get("levels")
	for place: Variant in saved if saved is Dictionary else {}:
		if not (Places.LIST.has(str(place)) and saved[place] is Dictionary):
			continue
		for id: Variant in saved[place]:
			var steps := _steps(str(id), str(place))
			if not steps.is_empty():
				levels.get_or_add(str(place), {})[str(id)] = clampi(int(saved[place][id]), 0, steps.size() - 1)
	var down: Variant = data.get("out")
	for id: Variant in down if down is Array else []:
		if not _steps(str(id), home).is_empty() and not str(id) in out:
			out.append(str(id))
