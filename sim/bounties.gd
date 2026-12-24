class_name Bounties
extends RefCounted
## Jobs that strangers ask for by mail. Each one takes a share of the computer for a while and is paid when it is done.
## Better paid than renting the PC out, but what they use does not train the AI. The clients are in data/clients.json.

const PATH := "res://data/clients.json"
const INBOX := 4 ## Letters waiting at most.
const SLOTS := 2 ## Jobs at the same time.
const EXTRA_SLOT := 600.0 ## Price of the third.
const FIRST := 25.0 ## Seconds from turning the PC on to the first letter.
const EVERY := [70.0, 120.0] ## Seconds between letters.
const RECENT := 4 ## Clients that do not write again at once.
const DEADLINE := 3.0 ## Times the job's own minutes that the client waits, plus GRACE seconds.
const GRACE := 120.0
const LATE_FINE := 0.25 ## Share of the pay that is charged for being late.
const ON_TIME := 5.0 ## Reputation won, and lost, with each job.
const LATE := -10.0
const LEFT := -6.0
const SHADY := -12.0

static var _clients: Dictionary = {}

var offers: Array[Dictionary] = [] ## {id, pay, read}
var jobs: Array[Dictionary] = [] ## {id, pay, left, due}: seconds of work at normal speed (0 is done and waiting to be paid) and until the client gives up.
var extra := false
var finished := 0
var _next := FIRST
var _recent: Array[String] = []


static func clients() -> Dictionary:
	if _clients.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		assert(parsed is Dictionary, PATH + " is missing or malformed")
		_clients = parsed
	return _clients


static func seconds(id: String) -> float:
	return float(clients()[id].minutes) * 60.0


static func deadline(id: String) -> float:
	return seconds(id) * DEADLINE + GRACE


static func is_shady(id: String) -> bool:
	return bool(clients()[id].get("shady", false))


func slots() -> int:
	return SLOTS + (1 if extra else 0)


## Jobs still being worked on.
func working() -> Array[Dictionary]:
	return jobs.filter(func(job: Dictionary) -> bool: return float(job.left) > 0.0)


## Share of the computer that the jobs take, from 0 to 1. With the PC off or no internet they wait, but keep their place.
func share() -> float:
	var sum := 0.0
	for job in working():
		sum += float(clients()[job.id].share)
	return minf(sum, 1.0)


## Seconds of work done each second.
static func pace(sim: GameSim) -> float:
	if not sim.powered or not sim.upkeep.online:
		return 0.0
	return float(GameSim.MODES[sim.mode].speed) * (1.0 - Upkeep.WEAR_LOSS * sim.upkeep.wear) * sim.throttle() * sim.crew.gain("engineer", Crew.SPEED, sim) * (GameSim.BROKE_SPEED if sim.broke else 1.0)


## What renting out that share would pay in that time, to compare.
static func rented(id: String, tf: float) -> float:
	return GameSim.RENT * sqrt(tf) * float(clients()[id].share) * float(clients()[id].minutes)


## [have, need, text] for everything the client asks for.
static func needs(id: String, sim: GameSim) -> Array[Array]:
	var list: Array[Array] = []
	for key: String in clients()[id].needs:
		var amount := float(clients()[id].needs[key])
		match key:
			"tf": list.append([sim.compute("tf"), amount, Lang.t("Needs %d TF", [int(amount)])])
			"ram": list.append([sim.compute("ram"), amount, Lang.t("Needs %d GB of RAM", [int(amount)])])
			"score": list.append([best_score(sim), amount, Lang.t("Needs an AI published with %d", [int(amount)])])
			"rep": list.append([sim.market.reputation, amount, Lang.t("Needs a reputation of %d", [int(amount)])])
	return list


static func best_score(sim: GameSim) -> float:
	var best := 0.0
	for item in sim.models:
		best = maxf(best, item.published_score)
	return best


## The first thing that is missing, or "".
static func missing(id: String, sim: GameSim) -> String:
	for need in needs(id, sim):
		if float(need[0]) < float(need[1]):
			return need[2]
	return ""


func unread() -> int:
	return offers.filter(func(offer: Dictionary) -> bool: return not offer.read).size() + jobs.filter(func(job: Dictionary) -> bool: return float(job.left) <= 0.0).size()


func offer(id: String) -> Dictionary:
	for item in offers:
		if item.id == id:
			return item
	return {}


func job(id: String) -> Dictionary:
	for item in jobs:
		if item.id == id:
			return item
	return {}


func tick(sim: GameSim, delta: float, rng: RandomNumberGenerator) -> void:
	# Nobody writes before the PC has worked once.
	if "boot" in sim.tasks.done and sim.upkeep.online and offers.size() < INBOX:
		_next -= delta
		if _next <= 0.0:
			_next = rng.randf_range(EVERY[0], EVERY[1])
			write(sim, rng)
	for item in working():
		item.due = float(item.due) - delta
		if float(item.due) <= 0.0:
			jobs.erase(item)
			_remember(str(item.id))
			sim.money = maxf(0.0, sim.money - roundf(float(item.pay) * LATE_FINE))
			sim.market.praise(LATE)
			sim.happened.emit("bounty_late", {"id": item.id})
			sim.changed.emit()
	var step := pace(sim) * delta
	if step <= 0.0:
		return
	for item in working():
		item.left = maxf(0.0, float(item.left) - step)
		if float(item.left) <= 0.0:
			sim.happened.emit("bounty_done", {"id": item.id, "pay": item.pay})
			sim.changed.emit()


## A new letter. Returns its client or "". At most one letter asks for more than the garage has: something to aim for.
func write(sim: GameSim, rng: RandomNumberGenerator) -> String:
	if offers.size() >= INBOX:
		return ""
	var dream := offers.any(func(item: Dictionary) -> bool: return missing(item.id, sim) != "")
	var ready: Array[String] = []
	var next := "" # The easiest of what is still out of reach.
	for id: String in clients():
		if not offer(id).is_empty() or not job(id).is_empty() or id in _recent:
			continue
		if missing(id, sim) == "":
			ready.append(id)
		elif next == "":
			next = id
	var chosen := ""
	if next != "" and not dream and not offers.is_empty() and (ready.is_empty() or rng.randf() < 0.35):
		chosen = next
	elif not ready.is_empty():
		chosen = ready[rng.randi_range(0, ready.size() - 1)]
	if chosen == "":
		return ""
	offers.append({"id": chosen, "pay": price(chosen, sim), "read": false})
	sim.happened.emit("mail", {"id": chosen})
	sim.changed.emit()
	return chosen


## What a client offers. Whoever asks for a better PC pays as for one.
static func price(id: String, sim: GameSim) -> int:
	var tf := maxf(sim.compute("tf"), float(clients()[id].needs.get("tf", 1.0)))
	return maxi(5, roundi(rented(id, tf) * float(clients()[id].bonus)))


func accept(id: String, sim: GameSim) -> String:
	var item := offer(id)
	if item.is_empty():
		return Lang.t("That letter is not there any more.")
	if not sim.powered:
		return Lang.t("The rig is off.")
	var lack := missing(id, sim)
	if lack != "":
		return lack
	if jobs.size() >= slots():
		return Lang.t("Every job slot is taken. Finish one first.")
	if share() + float(clients()[id].share) > 1.0:
		return Lang.t("Only %d%% of the PC is free.", [roundi((1.0 - share()) * 100.0)])
	offers.erase(item)
	jobs.append({"id": id, "pay": int(item.pay), "left": seconds(id), "due": deadline(id)})
	return ""


## Throws a letter away, or leaves a job half done without being paid.
func drop(id: String, sim: GameSim) -> String:
	if not offer(id).is_empty():
		offers.erase(offer(id))
	elif not job(id).is_empty() and float(job(id).left) > 0.0:
		jobs.erase(job(id))
		sim.market.praise(LEFT)
	else:
		return Lang.t("That letter is not there any more.")
	_remember(id)
	return ""


func collect(id: String, sim: GameSim) -> String:
	var item := job(id)
	if item.is_empty() or float(item.left) > 0.0:
		return Lang.t("That is not done yet.")
	jobs.erase(item)
	sim.money += float(item.pay)
	finished += 1
	_remember(id)
	if is_shady(id):
		sim.market.praise(SHADY)
		_leave_behind(id, sim)
		sim.tasks.note("shady", sim)
	else:
		sim.market.praise(ON_TIME)
	sim.tasks.note("bounty", sim)
	return ""


## A shady job leaves its sentences in the AI you are working on.
func _leave_behind(id: String, sim: GameSim) -> void:
	if sim.model() == null:
		return
	var all: Array[String] = sim.model().sentences.duplicate()
	var added: Array[String] = []
	for line: Variant in clients()[id].get("teaches", []):
		var said := TextModel.clean(Lang.t(str(line)))
		if sim._add_line(all, said):
			added.append(said)
	if added.is_empty():
		return
	sim.model().gathered.append_array(added)
	sim.model().set_sentences(all)
	sim._rating = {}


func _remember(id: String) -> void:
	_recent.append(id)
	while _recent.size() > RECENT:
		_recent.pop_front()


func to_dict() -> Dictionary:
	return {"offers": offers.duplicate(true), "jobs": jobs.duplicate(true), "extra": extra, "finished": finished, "recent": _recent.duplicate()}


func load_dict(data: Dictionary) -> void:
	extra = bool(data.get("extra", false))
	finished = maxi(0, int(data.get("finished", 0)))
	for saved: Variant in data.get("offers", []) if data.get("offers") is Array else []:
		if _valid(saved) and offers.size() < INBOX:
			offers.append({"id": str(saved.id), "pay": int(saved.pay), "read": bool(saved.get("read", false))})
	for saved: Variant in data.get("jobs", []) if data.get("jobs") is Array else []:
		if _valid(saved) and jobs.size() < slots():
			jobs.append({"id": str(saved.id), "pay": int(saved.pay), "left": clampf(float(saved.get("left", 0.0)), 0.0, seconds(saved.id)), "due": clampf(float(saved.get("due", deadline(saved.id))), 1.0, deadline(saved.id))})
	for id: Variant in data.get("recent", []) if data.get("recent") is Array else []:
		if clients().has(str(id)):
			_remember(str(id))


func _valid(saved: Variant) -> bool:
	return saved is Dictionary and clients().has(str(saved.get("id", ""))) and int(saved.get("pay", 0)) > 0 and offer(str(saved.id)).is_empty() and job(str(saved.id)).is_empty()
