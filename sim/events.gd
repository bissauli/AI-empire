class_name Events
extends RefCounted
## Things that happen to everyone: they are announced, they last a while and they pass.

const WARNING := 30.0 ## Seconds between the notice and the event.
const EVERY := [420.0, 780.0] ## Seconds of calm between events.
const HEAT := 9.0 ## Degrees a heatwave adds to the air.
const HIKE := 1.6 ## What the electricity costs during a price rise.
const VIRAL := 1.5 ## Users after going viral.
const LIST := { ## id -> {title, notice, seconds}
	"heatwave": {"title": "Heatwave", "notice": "A heatwave is coming: the garage will be hotter.", "seconds": 150.0},
	"blackout": {"title": "Blackout", "notice": "The power company will cut the street for a moment.", "seconds": 40.0},
	"viral": {"title": "Gone viral", "notice": "Someone shared your AI. People are on their way.", "seconds": 1.0},
	"hike": {"title": "Price rise", "notice": "Electricity is going up for a while.", "seconds": 180.0},
}

var enabled := false ## The game turns it on; the rules tests stay still without it.
var id := "" ## The event announced or happening.
var active := false
var left := 0.0 ## Seconds until it starts, or until it ends.
var _calm := 500.0


func happening(which: String) -> bool:
	return active and id == which


func extra_heat() -> float:
	return HEAT if happening("heatwave") else 0.0


func price_factor() -> float:
	return HIKE if happening("hike") else 1.0


## Announces an event. Returns "" or why not.
func announce(which: String, sim: GameSim) -> String:
	if not LIST.has(which):
		return Lang.t("Unknown mode.")
	if id != "":
		return Lang.t("Something is already going on.")
	id = which
	active = false
	left = WARNING
	sim.happened.emit("notice", {"id": which})
	sim.changed.emit()
	return ""


func tick(sim: GameSim, delta: float, rng: RandomNumberGenerator) -> void:
	if id == "":
		if not enabled or sim.published.is_empty():
			return
		_calm -= delta
		if _calm <= 0.0:
			_calm = rng.randf_range(EVERY[0], EVERY[1])
			announce(LIST.keys()[rng.randi_range(0, LIST.size() - 1)], sim)
		return
	left -= delta
	if left > 0.0:
		return
	if not active:
		active = true
		left = float(LIST[id].seconds)
		_begin(sim)
	else:
		id = ""
		active = false
	sim.changed.emit()


func _begin(sim: GameSim) -> void:
	match id:
		"blackout":
			sim.powered = false
			sim.training = false
			sim.renting = false
			sim.lab.training = ""
			sim.rack.all_off()
		"viral":
			for item in sim.models:
				item.users *= VIRAL
	sim.happened.emit("event", {"id": id})


func to_dict() -> Dictionary:
	return {"id": id, "active": active, "left": left, "calm": _calm}


func load_dict(data: Dictionary) -> void:
	id = str(data.get("id", ""))
	if not LIST.has(id):
		id = ""
	active = bool(data.get("active", false)) and id != ""
	left = maxf(0.0, float(data.get("left", 0.0)))
	_calm = maxf(0.0, float(data.get("calm", 500.0)))
