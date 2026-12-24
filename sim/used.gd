class_name Used
extends RefCounted
## Second-hand parts and broken ones. A used part may be dead: it shows only once the PC runs with it.
## Parts also die from overclocking and from long neglect. Only memory, drives, cards and power supplies:
## nothing else in the PC sits on them.

const CATEGORIES: Array[String] = ["ram", "ssd", "gpu", "psu"]
const OFFERS := 3
const REFRESH := 300.0
const BAD := 0.25 ## Chance that a used part is dead.
const TEST := 6.0 ## Seconds of running that show it.
const SCRAP := 0.1 ## Share of the new price that a dead part still fetches.
const WORN := 0.8 ## Wear from which parts start to die.
const RISK := {"overclock": 0.06, "worn": 0.02} ## Chance per minute that something dies.

var offers: Array[Dictionary] = [] ## {id, price, bad}
var suspects: Array[Dictionary] = [] ## {id, bad, where}: untested parts; where is "shelf", "held" or a slot.
var scrap: Array[String] = [] ## Dead parts, waiting to be sold or thrown out.
var _refresh := 0.0
var _tested := 0.0


func is_suspect(id: String) -> bool:
	return suspects.any(func(item: Dictionary) -> bool: return item.id == id)


## Follows a part as it moves between the shelf, the hands and the slots.
func move(id: String, from: String, to: String) -> void:
	for item in suspects:
		if item.id == id and item.where == from:
			item.where = to
			return


func restock(rng: RandomNumberGenerator) -> void:
	offers.clear()
	_refresh = REFRESH
	var ids: Array = PartDB.all().keys().filter(func(id: String) -> bool: return PartDB.category(id) in CATEGORIES)
	for i in OFFERS:
		var id: String = ids[rng.randi_range(0, ids.size() - 1)]
		offers.append({"id": id, "price": maxi(5, roundi(PartDB.price(id) * rng.randf_range(0.3, 0.55))), "bad": rng.randf() < BAD})


## A used part is handed over in person: it goes straight to the shelf.
func buy(index: int, sim: GameSim) -> String:
	if index < 0 or index >= offers.size():
		return Lang.t("That offer is gone.")
	var offer := offers[index]
	if sim.money < float(offer.price):
		return Lang.t("Not enough money.")
	sim.money -= float(offer.price)
	sim.inventory.append(str(offer.id))
	suspects.append({"id": str(offer.id), "bad": bool(offer.bad), "where": "shelf"})
	offers.remove_at(index)
	sim.tasks.note("used", sim)
	return ""


static func worth(id: String) -> int:
	return maxi(1, roundi(PartDB.price(id) * SCRAP))


func sell(index: int, sim: GameSim) -> String:
	if index < 0 or index >= scrap.size():
		return Lang.t("There is nothing to sell.")
	sim.money += float(worth(scrap[index]))
	scrap.remove_at(index)
	return ""


## The part in `slot` dies: it goes to the scrap box and the PC stops.
func kill(slot: String, sim: GameSim) -> void:
	var id := sim.rig.part_in(slot)
	if id == "":
		return
	sim.rig.slots[slot] = ""
	for i in range(suspects.size() - 1, -1, -1):
		if suspects[i].where == slot:
			suspects.remove_at(i)
	scrap.append(id)
	sim.powered = false
	sim.training = false
	sim.renting = false
	sim.lab.training = ""
	if slot == "psu":
		sim.plugged = false
	sim.happened.emit("broke_part", {"id": id})
	sim.changed.emit()


func tick(sim: GameSim, delta: float, rng: RandomNumberGenerator) -> void:
	_refresh -= delta
	if _refresh <= 0.0:
		restock(rng)
		sim.changed.emit()
	if not sim.powered:
		_tested = 0.0
		return
	_tested += delta
	if _tested >= TEST:
		for item in suspects.duplicate():
			if item.where in ["shelf", "held", "loose"]:
				continue
			if bool(item.bad):
				kill(str(item.where), sim)
				return
			suspects.erase(item)
			sim.happened.emit("tested", {"id": item.id})
			sim.changed.emit()
	var risk := 0.0
	if sim.mode == "overclock":
		risk += float(RISK.overclock)
	if sim.upkeep.wear >= WORN:
		risk += float(RISK.worn)
	if risk > 0.0 and rng.randf() < risk * delta / 60.0:
		var slots: Array[String] = []
		for slot in Rig.SLOTS:
			if Rig.slot_category(slot) in CATEGORIES and sim.rig.part_in(slot) != "":
				slots.append(slot)
		if not slots.is_empty():
			kill(slots[rng.randi_range(0, slots.size() - 1)], sim)


func to_dict() -> Dictionary:
	var saved := suspects.duplicate(true)
	for item in saved:
		if item.where == "held": # What is in the hands is saved on the shelf.
			item.where = "shelf"
	return {"offers": offers.duplicate(true), "suspects": saved, "scrap": scrap.duplicate(), "refresh": _refresh}


func load_dict(data: Dictionary) -> void:
	_refresh = maxf(0.0, float(data.get("refresh", 0.0)))
	for saved: Variant in data.get("offers", []) if data.get("offers") is Array else []:
		if saved is Dictionary and PartDB.has(str(saved.get("id", ""))) and offers.size() < OFFERS:
			offers.append({"id": str(saved.id), "price": maxi(5, int(saved.get("price", 5))), "bad": bool(saved.get("bad", false))})
	for saved: Variant in data.get("suspects", []) if data.get("suspects") is Array else []:
		if saved is Dictionary and PartDB.has(str(saved.get("id", ""))):
			suspects.append({"id": str(saved.id), "bad": bool(saved.get("bad", false)), "where": str(saved.get("where", "shelf"))})
	for id: Variant in data.get("scrap", []) if data.get("scrap") is Array else []:
		if PartDB.has(str(id)):
			scrap.append(str(id))
