class_name Cheats
extends RefCounted
## Shortcuts to try the game quickly, for the F2 menu. They go through the same state as playing does, so whatever
## follows from them (the van, the girls at work, the breaker) is the real thing. Debug builds only.

const PAGES: Array[String] = ["Money and time", "Things that go wrong", "Unlock", "Tasks and crew"]
const LIST: Array[Array] = [ ## [id, page, name]
	["money_1", 0, "+ $1,000"], ["money_2", 0, "+ $20,000"], ["broke", 0, "Lose all the money"],
	["minute", 0, "Skip 1 minute"], ["ten", 0, "Skip 10 minutes"], ["deliver", 0, "Deliver the order now"],
	["surprise", 0, "Free order: 3 parts"], ["train", 0, "Teach and train an AI"], ["users", 0, "+ 50 users"],
	["mail", 0, "Three new letters"], ["jobs", 0, "Finish the clients' jobs"],
	["trip", 1, "Trip the breaker"], ["outage", 1, "Cut the internet"], ["mess", 1, "Throw things on the floor"],
	["dust", 1, "Fill the PC with dust"], ["wear", 1, "Wear the PC out"], ["heat", 1, "Heat the PC"], ["heatwave", 1, "Heatwave"], ["blackout", 1, "Blackout"], ["viral", 1, "Gone viral"], ["hike", 1, "Price rise"], ["inbox", 2, "Users write 5 sentences"], ["bargains", 2, "New used parts"], ["fix", 1, "Fix everything"],
	["build", 2, "Build the PC and turn it on"], ["parts", 2, "One of every part"], ["known", 3, "Everyone asks for work"], ["visit", 3, "A candidate arrives now"], ["hire", 3, "Hire everyone"],
	["fire", 3, "Dismiss everyone"], ["blubi", 2, "Blubi: next stage"], ["blubi_0", 2, "Blubi: first stage"], ["rack", 2, "Rack with a server"], ["power", 2, "Better circuit and cooling"], ["workshop", 2, "Move to the workshop or back"],
	["task", 3, "Finish the next task"], ["tasks", 3, "Finish every task"], ["forget", 3, "Forget every task"],
]
const LESSON := ["the cat", "the dog", "a bird", "my robot", "the girl", "the fish"]
const VERBS := ["likes", "sees", "wants", "finds", "draws"]
const THINGS := ["the sun", "the sea", "a red ball", "some cake", "the moon"]


static func available() -> bool:
	return OS.is_debug_build() and not OS.has_feature("web")


## Returns "" or why nothing happened.
static func run(id: String, sim: GameSim) -> String:
	match id:
		"money_1": sim.money += 1000.0
		"money_2": sim.money += 20000.0
		"broke": sim.money = 0.0
		"minute": _skip(sim, 60.0)
		"ten": _skip(sim, 600.0)
		"deliver":
			if sim.delivery.orders.is_empty():
				return Lang.t("There is nothing to sign for.")
			sim.delivery.wait = minf(sim.delivery.wait, 0.01)
		"surprise":
			for part: String in ["fan_halo_120", "case_corbel_mid", "ram_tally_8"]:
				sim.delivery.order(part)
			sim.happened.emit("ordered", {"id": sim.delivery.orders[0]})
		"train": return _train(sim)
		"users":
			if sim.model() == null:
				return Lang.t("Create an AI first.")
			sim.model().users += 50.0
			sim.model().published_score = maxf(sim.model().published_score, 1.0)
		"trip": sim._trip()
		"outage":
			sim.upkeep.online = false
			sim.happened.emit("outage", {})
		"mess":
			for i in 3:
				sim.upkeep.litter(sim._rng)
		"dust": sim.upkeep.dust = 1.0
		"wear": sim.upkeep.wear = 1.0
		"heat": sim.temperature = 92.0
		"heatwave", "blackout", "viral", "hike":
			sim.events.id = ""
			sim.events.announce(id, sim)
			sim.events.left = 0.01
		"inbox":
			for i in 5:
				sim.inbox.add("the %s %s %s" % [["cat", "dog", "bird", "fish", "girl"][i], VERBS[i], THINGS[i]], sim._rng)
		"bargains": sim.used.restock(sim._rng)
		"fix":
			sim.upkeep.dust = 0.0
			sim.upkeep.wear = 0.0
			sim.upkeep.online = true
			sim.upkeep.mess.clear()
			sim.tripped = false
			sim.temperature = GameSim.AMBIENT
		"build": return _build(sim)
		"parts":
			for part: String in PartDB.all().keys():
				if not part in sim.inventory:
					sim.inventory.append(part)
		"known", "hire":
			for role in Crew.ORDER:
				if not role in sim.crew.known:
					sim.crew.known.append(role)
					sim.hiring.applied(role)
					sim.happened.emit("unlocked", {"role": role})
				if id == "hire" and not role in sim.crew.hired:
					if sim.hiring.visitor == role:
						sim.hiring.hired()
					sim.crew.hired.append(role)
					sim.happened.emit("hired", {"role": role})
		"visit":
			if sim.hiring.visitor == "":
				for role: String in sim.hiring.away: # Whoever is away comes back first.
					sim.hiring.away[role] = 0.01
				sim.hiring.tick(sim, 0.1)
				for role in Crew.ORDER:
					if role in sim.crew.hired:
						continue
					if not role in sim.crew.known:
						sim.crew.known.append(role)
						sim.hiring.applied(role)
					sim.hiring.invite(role, sim)
					break
			if sim.hiring.visitor == "":
				return Lang.t("Everyone works here already.")
			sim.hiring.wait = minf(sim.hiring.wait, 0.01)
		"mail":
			var came := 0
			for i in 3:
				came += 1 if sim.bounties.write(sim, sim._rng) != "" else 0
			if came == 0:
				return Lang.t("The mailbox is full.")
		"jobs":
			if sim.bounties.working().is_empty():
				return Lang.t("There is no job to finish.")
			for job in sim.bounties.working():
				job.left = 0.0
				sim.happened.emit("bounty_done", {"id": job.id, "pay": job.pay})
		"fire": sim.crew.hired.clear()
		"blubi":
			if sim.mascot.stage >= Mascot.STAGES.size() - 1:
				return Lang.t("She is already a genius.")
			sim.mascot.stage += 1
			sim.happened.emit("stage", {"stage": sim.mascot.stage})
		"blubi_0": sim.mascot.stage = 0
		"rack": return _rack(sim)
		"workshop":
			if not "workshop" in sim.owned_places:
				sim.owned_places.append("workshop")
			return sim.move_to("garage" if sim.home == "workshop" else "workshop")
		"power":
			sim.circuit_upgraded = true
			sim.cooling_unit = true
			sim.box_fans = int(GameSim.BOX_FAN.max)
		"task":
			var next := sim.tasks.next(1)
			if next.is_empty():
				return Lang.t("Every task is done.")
			sim.tasks.note(next[0].id, sim)
		"tasks":
			for task in Tasks.LIST:
				sim.tasks.note(task.id, sim)
		"forget":
			sim.tasks.done.clear()
			sim.tasks.claimed.clear()
		_: return Lang.t("Unknown mode.")
	sim.changed.emit()
	return ""


## Lives the time in small steps, so the heat and the crew behave as they do in play.
static func _skip(sim: GameSim, seconds: float) -> void:
	for i in int(seconds * 2.0):
		sim.tick(0.5)


static func _build(sim: GameSim) -> String:
	if sim.powered:
		return Lang.t("It is already on.")
	if sim.held != "":
		sim.shelve()
	for slot in Rig.SLOTS:
		if slot == "case" or sim.rig.part_in(slot) != "":
			continue
		for id in sim.inventory + GameSim.STARTER:
			if sim.rig.can_install(slot, id) == "":
				sim.inventory.erase(id)
				sim.rig.slots[slot] = id
				break
	sim.plugged = true
	sim.tripped = false
	return sim.toggle_power()


static func _train(sim: GameSim) -> String:
	if not sim.powered:
		var reason := _build(sim)
		if reason != "":
			return reason
	if sim.model() == null:
		var reason := sim.create_model("Test")
		if reason != "":
			return reason
	var lines: Array[String] = sim.model().sentences.duplicate()
	var room := sim.memory_limit()
	for i in 150:
		var line: String = "%s %s %s" % [LESSON[i % 6], VERBS[(i + i / 6) % 5], THINGS[(i * 3 + i / 5) % 5]]
		if lines.size() < mini(room.sentences, 60) and not line in lines and TextModel.word_count(lines) + 5 <= int(room.words):
			lines.append(line)
	var kept := sim.set_data("\n".join(lines))
	if kept != "":
		return kept
	sim.model().train(12000, 0.0)
	sim._rating = {}
	return ""


static func _rack(sim: GameSim) -> String:
	sim.rack.owned = true
	if sim.rack.switch_id == "":
		sim.rack.switch_id = "prop_net_switch"
	for i in Rack.BAYS:
		if sim.rack.nodes[i].id != "":
			continue
		for id: String in PartDB.all().keys():
			if PartDB.category(id) == "node" and sim.rack.can_install("rack/%d" % i, id) == "":
				sim.rack.nodes[i].id = id
				sim.rack.nodes[i].cabled = true
				return ""
	return Lang.t("The rack is full.")
