class_name Upkeep
extends RefCounted
## What wears the workshop down: dust, loose parts, mess on the floor and a router that drops the line.
## Everything here can be fixed by hand; the crew only saves the trips.

const DUST := 0.016 ## Per minute on an open bench.
const DUST_FAN := 0.004 ## Extra per minute for each fan that moves air.
const DUST_DOOR := 0.02 ## Extra per minute with the garage door open.
const DUST_MESS := 0.006 ## Extra per minute for each thing on the floor.
const CASE_FILTER := 0.35 ## A case lets this share of the dust in.
const DUST_LOSS := 0.6 ## Cooling lost when everything is covered.
const WIPE := 0.34 ## Dust one click takes off.
const WEAR := 0.012 ## Per minute of work at normal power.
const WEAR_HOT := 3.0 ## Times faster while it is too hot.
const WEAR_LOSS := 0.4 ## Speed lost when everything is loose and the paste is dry.
const NEEDS_CARE := 0.15 ## Dust or wear worth a trip.
const MESS_SPOTS := 6
const OUTAGE := [240.0, 480.0] ## Seconds between drops of the line.

var dust := 0.0
var wear := 0.0
var online := true
var mess: Array[int] = [] ## Occupied spots of the floor.
var mess_at := {} ## spot -> Vector2 (x, z) of what was thrown and missed the bin.
var cleaned := 0 ## Things done by hand: the crew comes to those who know the job.
var serviced := 0
var reconnected := 0
var _outage := 360.0


func dust_rate(sim: GameSim) -> float:
	var rate := DUST + DUST_FAN * (sim.rig.fans() + sim.box_fans if sim.powered else 0)
	rate *= CASE_FILTER if sim.rig.in_case() else 1.0
	return rate + (DUST_DOOR if sim.door_open else 0.0) + DUST_MESS * mess.size()


func tick(sim: GameSim, delta: float, rng: RandomNumberGenerator) -> void:
	dust = minf(dust + dust_rate(sim) / 60.0 * delta, 1.0)
	if sim.powered:
		var hot := WEAR_HOT if sim.temperature > GameSim.THROTTLE_AT else 1.0
		wear = minf(wear + WEAR * float(GameSim.MODES[sim.mode].wear) * hot / 60.0 * delta, 1.0)
	if online and sim.powered and sim.users() >= 1.0:
		_outage -= delta
		if _outage <= 0.0:
			_outage = rng.randf_range(OUTAGE[0], OUTAGE[1])
			online = false
			sim.happened.emit("outage", {})
			sim.changed.emit()


## Drops something on a free spot of the floor. Returns the spot, or -1 when it is full.
func litter(rng: RandomNumberGenerator) -> int:
	var free: Array[int] = []
	for i in MESS_SPOTS:
		if not i in mess:
			free.append(i)
	if free.is_empty():
		return -1
	var spot := free[rng.randi_range(0, free.size() - 1)]
	mess.append(spot)
	return spot


func to_dict() -> Dictionary:
	return {"dust": dust, "wear": wear, "online": online, "mess": mess.duplicate(), "mess_at": _places(), "cleaned": cleaned, "serviced": serviced, "reconnected": reconnected}


func _places() -> Dictionary:
	var result := {}
	for spot: int in mess_at:
		result[str(spot)] = [mess_at[spot].x, mess_at[spot].y]
	return result


## Older saves have none of this and start clean.
func load_dict(data: Dictionary) -> void:
	dust = clampf(float(data.get("dust", 0.0)), 0.0, 1.0)
	wear = clampf(float(data.get("wear", 0.0)), 0.0, 1.0)
	online = bool(data.get("online", true))
	mess.clear()
	var saved: Variant = data.get("mess", [])
	if saved is Array:
		for spot: Variant in saved:
			if int(spot) >= 0 and int(spot) < MESS_SPOTS and not int(spot) in mess:
				mess.append(int(spot))
	mess_at.clear()
	var places: Variant = data.get("mess_at", {})
	if places is Dictionary:
		for spot: Variant in places:
			var at: Variant = places[spot]
			if at is Array and at.size() == 2 and int(spot) in mess:
				mess_at[int(spot)] = Vector2(clampf(float(at[0]), -3.4, 3.4), clampf(float(at[1]), -2.9, 2.9))
	cleaned = maxi(0, int(data.get("cleaned", 0)))
	serviced = maxi(0, int(data.get("serviced", 0)))
	reconnected = maxi(0, int(data.get("reconnected", 0)))
