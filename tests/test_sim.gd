extends RefCounted
## Headless tests of the simulation. No scene tree needed.

var failures := 0


func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		print("FAIL: ", label)


static func build_starter(sim: GameSim) -> void:
	var slots := {
		"mobo": "mobo_plinth_b1", "cpu": "cpu_scrap_core", "cooler": "cooler_stock",
		"ram0": "ram_tally_4", "ssd": "ssd_burrow_250", "gpu0": "gpu_varro_spark", "psu": "psu_hearth_300",
	}
	for slot: String in slots:
		sim.take(slots[slot])
		sim.install(slot)


func run() -> int:
	_assembly()
	_power()
	_learning()
	_own_ai()
	_rating()
	_qualities()
	_persistence()
	_rack()
	_guided()
	_case()
	_driving()
	_upkeep()
	_crew()
	_specialists()
	_resumes()
	_interview()
	_bounties()
	_mascot()
	_delivery()
	_tasks()
	_rivals()
	_events()
	_used_parts()
	_inbox_and_odd()
	_history()
	_labs()
	_cheats()
	_language()
	_playthrough()
	return failures


## The notebook: done by doing, paid once, kept in the save, and empty in older ones.
func _tasks() -> void:
	var sim := GameSim.new()
	check(sim.claim_task("door") != "", "a prize needs its task")
	sim.toggle_door()
	check("door" in sim.tasks.done and sim.tasks.waiting().size() == 1, "opening the door is noticed")
	var money := sim.money
	check(sim.claim_task("door") == "" and sim.money == money + 10.0, "the prize is paid")
	check(sim.claim_task("door") != "" and sim.money == money + 10.0, "and only once")
	sim.box_fans = 1
	sim.tick(1.0)
	check("fan" in sim.tasks.done, "what the garage shows counts too")
	var loaded := GameSim.from_dict(JSON.parse_string(JSON.stringify(sim.to_dict())))
	check(loaded.tasks.done == sim.tasks.done and loaded.tasks.claimed == sim.tasks.claimed, "the notebook survives saving")
	var old := sim.to_dict()
	old.erase("tasks")
	loaded = GameSim.from_dict(old)
	check(loaded != null and loaded.tasks.claimed.is_empty(), "a save from before the notebook loads")
	var ids := {}
	for task in Tasks.LIST:
		ids[task.id] = true
		check(int(task.page) < Tasks.PAGES.size() and int(task.prize) > 0, "%s has a page and a prize" % task.id)
	check(ids.size() == Tasks.LIST.size(), "no task is repeated")
	# Everything that is not read from the garage has to be told by some action.
	Cheats.run("build", sim)
	sim.money = 20000.0
	check(sim.buy_place("workshop") == "" and sim.move_to("garage") == "", "a place is bought and one goes back")
	check(sim.toggle_cable() == "" and sim.toggle_power() == "", "the PC runs again after the move")
	sim.set_mode("eco")
	Cheats.run("train", sim)
	sim.set_training(true)
	sim.set_renting(true)
	sim.chat("the cat")
	sim.set_data("")
	sim.buy_pack(DataPacks.all().keys()[0], true)
	sim.set_task("tablet")
	sim.upkeep.dust = 1.0
	sim.wipe()
	sim.upkeep.litter(RandomNumberGenerator.new())
	sim.pick_up(sim.upkeep.mess[0])
	sim.toggle_power()
	sim.remove("gpu0")
	sim.install("gpu0")
	sim.delivery.enabled = true
	for i in 3:
		sim.buy("cooler_stock")
	sim.tick(Delivery.SECONDS + 0.1)
	sim.delivery.sign_for(sim)
	for id: String in ["mode", "train", "rent", "talk_ai", "pack", "order", "wipe", "pick", "swap", "sign", "bulk"]:
		check(id in sim.tasks.done, "the notebook notices: " + id)


static func _reload(sim: GameSim) -> GameSim:
	return GameSim.from_dict(JSON.parse_string(JSON.stringify(sim.to_dict())))


func _rivals() -> void:
	var sim := GameSim.new()
	Cheats.run("train", sim)
	check(sim.market.leaving(sim) == 1.0 and sim.market.pull() == 1.0, "nothing changes before the rivals play")
	sim.market.enabled = true
	sim.tick(1.0)
	check(sim.market.minutes == 0.0, "the rivals wait for the first release")
	check(sim.publish() == "", "published")
	sim.market.minutes = 1000.0
	check(sim.market.leader() == 60.0 and sim.market.leaving(sim) == 1.5, "far behind, users leave faster")
	check(not sim.market.ranking(sim)[0].you, "a rival leads")
	sim.models[0].published_score = 99.0
	sim.tick(1.0)
	check(sim.market.ranking(sim)[0].you and "first" in sim.tasks.done, "first place is noticed")

	# Jobs: on time, late, shady and reserved for a good name.
	sim.bounties.offers = [{"id": "grandma", "pay": 40, "read": false}]
	check(sim.accept_bounty("grandma") == "", "accepted")
	sim.bounties.job("grandma").left = 0.0
	sim.collect_bounty("grandma")
	check(sim.market.reputation == 55.0, "a job on time helps")
	sim.money = 100.0
	sim.bounties.offers = [{"id": "bakery", "pay": 40, "read": false}]
	sim.accept_bounty("bakery")
	sim.upkeep.online = false
	sim.bounties.tick(sim, Bounties.deadline("bakery") + 1.0, sim._rng)
	check(sim.bounties.job("bakery").is_empty() and sim.money == 90.0 and sim.market.reputation == 45.0, "a late job fines and hurts")
	sim.upkeep.online = true
	check(Bounties.missing("museum", sim) != "", "good clients want a good name")
	sim.set_data("\n".join(PETS)) # Room for what the job leaves behind.
	var before := sim.model().sentences.size()
	sim.bounties.offers = [{"id": "clicks", "pay": 40, "read": false}]
	check(sim.accept_bounty("clicks") == "", "a shady job")
	sim.bounties.job("clicks").left = 0.0
	sim.collect_bounty("clicks")
	check(sim.market.reputation == 33.0 and sim.model().sentences.size() > before, "it costs the name and leaves its words")
	var loaded := _reload(sim)
	check(loaded != null and loaded.market.reputation == 33.0 and is_equal_approx(loaded.market.minutes, sim.market.minutes), "reputation survives saving")


func _events() -> void:
	var sim := GameSim.new()
	sim.mascot.quiet = true # Her pranks open the door, which would move the temperature.
	Cheats.run("build", sim)
	check(sim.events.announce("blackout", sim) == "" and sim.events.announce("hike", sim) != "", "one event at a time")
	sim.tick(Events.WARNING - 1.0)
	check(sim.powered, "there is a warning first")
	sim.tick(2.0)
	check(not sim.powered and sim.toggle_power() != "", "a blackout keeps it off")
	check(_reload(sim).events.happening("blackout"), "and survives saving")
	sim.tick(float(Events.LIST.blackout.seconds) + 1.0)
	check(sim.events.id == "" and sim.toggle_power() == "", "then the power comes back")
	var bill := sim.bill()
	Cheats.run("hike", sim)
	sim.tick(0.1)
	check(is_equal_approx(sim.bill(), bill * Events.HIKE), "a price rise costs more")
	sim.events.id = ""
	sim.events.active = false
	for i in 300:
		sim.tick(0.5)
	var normal := sim.temperature
	Cheats.run("heatwave", sim)
	for i in 200:
		sim.tick(0.5)
	check(sim.temperature > normal + 3.0, "a heatwave heats the PC: %.1f over %.1f" % [sim.temperature, normal])


func _used_parts() -> void:
	var sim := GameSim.new()
	Cheats.run("build", sim)
	sim.toggle_power()
	sim.money = 5000.0
	sim.used.offers = [{"id": "ram_tally_8", "price": 50, "bad": true}, {"id": "gpu_varro_spark", "price": 20, "bad": false}]
	check(sim.buy_used(0) == "" and "ram_tally_8" in sim.inventory and sim.money == 4950.0, "a used part goes to the shelf")
	sim.take("ram_tally_8")
	check(sim.used.to_dict().suspects[0].where == "shelf", "held parts are saved as shelved")
	check(sim.install("ram0") == "" and sim.held == "ram_tally_4", "fitted")
	check(_reload(sim).used.suspects[0].where == "ram0", "the doubt survives saving")
	sim.shelve()
	sim.toggle_power()
	sim.tick(Used.TEST + 0.5)
	check(sim.used.scrap == (["ram_tally_8"] as Array[String]) and not sim.powered and sim.rig.part_in("ram0") == "", "a dead one shows when it runs")
	check(_reload(sim) != null, "a PC with a part missing loads")
	var money := sim.money
	check(sim.sell_scrap(0) == "" and sim.money == money + Used.worth("ram_tally_8") and sim.used.scrap.is_empty(), "scrap sells for little")
	sim.take("ram_tally_4")
	sim.install("ram0")
	sim.used.offers = [{"id": "gpu_varro_spark", "price": 20, "bad": false}] # The first tick restocked.
	sim.buy_used(0)
	sim.take("gpu_varro_spark")
	sim.install("gpu0")
	sim.shelve()
	sim.toggle_power()
	sim.tick(Used.TEST + 0.5)
	check(sim.powered and sim.used.suspects.is_empty(), "a good one passes")
	check(sim.set_mode("overclock") in ["", sim.rig.missing_for_boot(2.5)], "overclocking needs a supply that can take it")
	sim.used.kill("psu", sim)
	check(not sim.plugged and not sim.powered and "psu_hearth_300" in sim.used.scrap, "a dead supply unplugs the PC")


func _inbox_and_odd() -> void:
	var sim := GameSim.new()
	Cheats.run("train", sim)
	var count := sim.model().sentences.size()
	sim.set_data("\n".join(sim.model().sentences.slice(0, 10)))
	sim.inbox.lines = ["the cat likes the moon", "free1 rubbish"] as Array[String]
	check(sim.accept_line(0) == "" and "the cat likes the moon" in sim.model().gathered, "a kept line is learned from")
	check(sim.reject_line(0) == "" and sim.inbox.lines.is_empty() and "review" in sim.tasks.done, "a thrown one is gone")
	check(sim.accept_line(0) != "" and count > 0, "nothing left")
	sim.model().users = 100.0
	for i in 100:
		sim._tick_user_data(20.0)
	check(sim.inbox.lines.size() > 0 and sim.inbox.lines.size() <= Inbox.SIZE and sim.model().sentences.size() == 11, "users' lines wait to be read")
	check(_reload(sim).inbox.lines == sim.inbox.lines, "and are saved")

	sim.money = 500.0
	check(sim.answer_odd(true) != "", "no odd job with money")
	sim.money = 10.0
	sim.odd.next(sim._rng)
	check(sim.answer_odd(sim.odd.is_junk) == "" and sim.money == 10.0 + OddJob.PAY, "a right answer pays")
	check(sim.answer_odd(not sim.odd.is_junk) == "" and sim.money == 10.0 + OddJob.PAY - OddJob.FINE, "a wrong one costs")


func _history() -> void:
	var sim := GameSim.new()
	Cheats.run("train", sim)
	sim.tick(History.EVERY + 1.0)
	sim.tick(History.EVERY + 1.0)
	check((sim.history.samples.money as Array).size() == 2, "it keeps samples")
	var said := sim.chat("the cat")
	sim.delete_model()
	var old := _reload(sim).history.recall(0)
	check(old != null and old.complete("the cat") == said, "a deleted AI can still be talked to")


func _labs() -> void:
	var sim := GameSim.new()
	Cheats.run("build", sim)
	check(sim.train_lab("vision") != "", "4 GB are not enough for vision")
	sim.rig.slots["ram0"] = "ram_tally_16"
	check(sim.train_lab("vision") != "", "nothing drawn yet")
	for cells: String in ["0111010001100011000101110", "0111010001100011000101100"]:
		check(sim.add_drawing("ring", cells) == "", "a ring")
	for cells: String in ["0010000100001000010000100", "0010000100001000010000000"]:
		check(sim.add_drawing("stick", cells) == "", "a stick")
	var money := sim.money
	check(sim.train_lab("vision") == "", "it studies")
	for i in 600:
		sim.lab.tick(sim, 1.0)
		sim.temperature = GameSim.AMBIENT
	check("vision" in sim.lab.solved and sim.money >= money + float(Lab.PRIZE.vision), "it passes and is paid once")
	check(sim.lab.vision.guess("0111010001100011000101110").label == "ring", "it knows a ring")

	check(sim.lab.maze.solvable(), "the first maze has a way")
	sim.cycle_maze(Vector2i(1, 0))
	check(sim.lab.maze.cell(Vector2i(1, 0)) == "#", "a click builds a wall")
	sim.cycle_maze(Vector2i(0, 1))
	check(not sim.lab.maze.solvable() and sim.train_lab("maze") != "", "a shut maze cannot be studied")
	sim.cycle_maze(Vector2i(0, 1))
	sim.cycle_maze(Vector2i(0, 1))
	check(sim.train_lab("maze") == "", "open again")
	for i in 1500:
		sim.lab.tick(sim, 1.0)
		sim.temperature = GameSim.AMBIENT
	var path := sim.lab.maze.rollout(Vector2i.ZERO)
	check(sim.lab.maze.cell(path[-1]) == "G" and "maze" in sim.lab.solved, "it finds the way through")
	var loaded := _reload(sim)
	check(loaded.lab.vision.guess("0111010001100011000101110").label == "ring" and loaded.lab.maze.rows == sim.lab.maze.rows and loaded.lab.maze.rollout(Vector2i.ZERO) == path, "both labs survive saving")
	var plain := sim.to_dict()
	for key: String in ["market", "events", "used", "inbox", "history", "lab"]:
		plain.erase(key)
	check(GameSim.from_dict(plain) != null, "a save from before all this loads")


## Every shortcut of the F2 menu works from a new game and leaves a garage that can be saved.
func _cheats() -> void:
	for cheat in Cheats.LIST:
		var sim := GameSim.new()
		sim.delivery.enabled = true
		if cheat[0] == "users":
			Cheats.run("train", sim)
		elif cheat[0] == "deliver":
			Cheats.run("surprise", sim)
		elif cheat[0] == "jobs":
			Cheats.run("build", sim)
			sim.bounties.offers.append({"id": "grandma", "pay": 10, "read": false})
			check(sim.accept_bounty("grandma") == "", "a job to finish")
		var reason := Cheats.run(cheat[0], sim)
		check(reason == "", "F2, %s: %s" % [cheat[2], reason])
		check(GameSim.from_dict(JSON.parse_string(JSON.stringify(sim.to_dict()))) != null, "F2, %s: the game can be saved" % cheat[2])
	var trained := GameSim.new()
	Cheats.run("train", trained)
	check(trained.powered and trained.publish() == "", "a new game can publish after two clicks")
	var rack := GameSim.new()
	Cheats.run("rack", rack)
	check(rack.toggle_node_power(0) == "" and rack.rack.online() == 1, "the server of the shortcut turns on")


func _delivery() -> void:
	var sim := GameSim.new()
	sim.delivery.enabled = true
	var parts := sim.inventory.size()
	check(sim.delivery.sign_for(sim) != "", "nothing to sign for")
	check(sim.buy("cooler_stock") == "" and sim.money == GameSim.START_MONEY - PartDB.price("cooler_stock"), "an order is paid at once")
	check(sim.inventory.size() == parts and sim.delivery.expects("cooler"), "the part is on the way, not on the shelf")
	check(sim.delivery.sign_for(sim) != "", "nothing to sign before she arrives")
	sim.tick(Delivery.SECONDS * 0.5)
	sim.buy("cooler_stock")
	sim.tick(Delivery.SECONDS * 0.6)
	check(sim.delivery.arrived() and sim.delivery.orders.size() == 2, "both orders come on one trip")
	check(sim.guide().target == "delivery", "the guide points at the courier")
	var loaded := GameSim.from_dict(JSON.parse_string(JSON.stringify(sim.to_dict())))
	check(loaded != null and loaded.delivery.orders.size() == 2 and not loaded.delivery.arrived(), "a paid order survives saving")
	var old := sim.to_dict()
	old.erase("orders")
	check(GameSim.from_dict(old) != null, "a save without orders loads")
	check(sim.delivery.sign_for(sim) == "" and sim.inventory.size() == parts + 2 and sim.delivery.orders.is_empty(), "signing puts them on the shelf")


func _assembly() -> void:
	var sim := GameSim.new()
	sim.take("cpu_scrap_core")
	check(sim.install("cpu") != "", "CPU needs a motherboard")
	check(sim.install("ram0") != "", "CPU does not fit RAM slot")
	sim.shelve()
	build_starter(sim)
	check(sim.inventory.is_empty() and sim.held == "", "starter build uses every part")
	check(sim.remove("mobo") != "", "populated board cannot be removed")
	check(sim.remove("cpu") != "", "cooler blocks the CPU")
	check(sim.remove("cooler") == "" and sim.held == "cooler_stock", "cooler comes off into hand")
	check(sim.install("cooler") == "", "cooler goes back")
	sim.buy("psu_hearth_300")
	check(sim.money == GameSim.START_MONEY - 60.0, "buying charges the price")
	check(sim.buy("gpu_varro_apex40") != "", "cannot buy without money")
	sim.money = 1000.0
	sim.buy("gpu_varro_spark")
	sim.take("gpu_varro_spark")
	check(sim.install("gpu1") != "", "single-slot board rejects second GPU")
	sim.shelve()
	sim.buy("cpu_cinder_6")
	sim.take("cpu_cinder_6")
	check(sim.install("cpu") != "" and sim.rig.part_in("cpu") == "cpu_scrap_core", "a refused swap changes nothing")
	sim.shelve()
	sim.buy("ram_tally_8")
	sim.take("ram_tally_8")
	check(sim.install("ram0") == "" and sim.held == "ram_tally_4", "installing over a part swaps them")


func _power() -> void:
	var sim := GameSim.new()
	check(sim.toggle_power() != "", "empty rig does not boot")
	build_starter(sim)
	check(sim.toggle_power() != "", "unplugged rig does not boot")
	check(sim.toggle_cable() == "" and sim.toggle_power() == "" and sim.powered, "starter rig boots")
	check(sim.remove("gpu0") != "", "no removal while powered")
	check(sim.toggle_cable() != "", "no unplugging while powered")
	for i in 600:
		sim.tick(0.1)
	check(sim.temperature > 25.0 and sim.temperature < GameSim.THROTTLE_AT, "starter rig runs warm, not hot: %.1f" % sim.temperature)

	# Overloading the circuit trips the breaker until the load drops.
	sim.money = 500.0
	sim.rig.slots["mobo"] = "mobo_plinth_duo"
	sim.rig.slots["psu"] = "psu_hearth_1200"
	sim.rig.slots["gpu0"] = "gpu_varro_apex40"
	sim.rig.slots["gpu1"] = "gpu_varro_apex40"
	sim.buy_box_fan()
	sim.buy_box_fan()
	check(sim.tripped and not sim.powered, "circuit overload trips the breaker")
	check(sim.toggle_power() != "", "cannot boot while tripped")
	check(sim.reset_breaker() == "" and not sim.tripped, "breaker resets when load fits")


func _learning() -> void:
	for model: AIModel in [VisionModel.new(), MazeModel.new()]:
		var before := _score(model)
		var start := Time.get_ticks_msec()
		var taken := 0
		while taken < 3000 and _score(model) < AIModel.EXAM_SIZE:
			model.train(20, 0.0)
			taken += 20
		var after := _score(model)
		print("%s: exam %d -> %d after %d steps (loss %.3f, %d ms)" % [model.id, before, after, model.steps, model.loss, Time.get_ticks_msec() - start])
		check(before < AIModel.EXAM_SIZE, model.id + " does not start solved")
		check(after == AIModel.EXAM_SIZE, model.id + " can reach a perfect exam")
		check(model.preview() != "", model.id + " has a preview")


const PETS: Array[String] = [
	"my dog likes to eat fresh food", "the cat wants to chase the ball", "my bird is afraid of loud noises",
	"a fish likes to watch the garden", "the horse wants to eat small bugs", "my cat likes to watch the rain",
	"the dog is afraid of the door", "a bird wants to eat warm milk", "my horse likes to chase green grass",
	"the fish is looking at the moon",
]


func _own_ai() -> void:
	var sim := GameSim.new()
	check(sim.create_model("Early") != "", "no AI without a drive")
	build_starter(sim)
	sim.toggle_cable()
	sim.toggle_power()
	check(sim.model_slots() == 3 and sim.memory_limit().sentences == 30, "the starter rig holds 3 AIs and 30 sentences")
	check(sim.create_model("  ") != "", "an AI needs a name")
	check(sim.create_model("Uno") == "" and sim.set_training(true) != "", "no training without sentences")
	var many: Array[String] = []
	for i in 31:
		many.append("sentence number %d" % i)
	check(sim.set_data("\n".join(many)) != "" and sim.model().sentences.is_empty(), "too much data for the memory")
	check(sim.set_data("Mi PERRO corre, ¡mucho!\n\n  El niño está aquí.  ") == "", "data is accepted")
	var expected: Array[String] = ["mi perro corre mucho", "el niño está aquí"]
	check(sim.model().sentences == expected, "punctuation goes, accents stay: %s" % str(sim.model().sentences))
	check(sim.publish() != "", "two sentences are not enough to publish")
	sim.set_data("\n".join(PETS))
	check(sim.publish() != "", "an untrained AI draws nobody")
	sim.set_training(true)
	var start := Time.get_ticks_msec()
	var seconds := 0
	while seconds < 900 and Rating.rate(sim.model()).learned < 0.95:
		for i in 10:
			sim.tick(0.1)
		seconds += 1
	var rating := Rating.rate(sim.model())
	print("own AI: score %.1f, learned %.2f after %d game seconds (%d ms)" % [rating.score, rating.learned, seconds, Time.get_ticks_msec() - start])
	check(seconds >= 45 and seconds < 420, "the starter rig takes a few minutes, not seconds, on 10 sentences")
	check(sim.publish() == "" and sim.users() > 0.0 and sim.earning() > 0.0, "publishing brings paying users")
	var users := sim.users()
	check(sim.publish() != "" and sim.users() == users, "publishing the same again brings nobody")
	_data_sources()
	sim.create_model("Copy")
	sim.set_data("\n".join(PETS))
	sim.set_training(true)
	for i in 600:
		sim.tick(1.0)
	sim.powered = false # So no users write while their number is checked.
	check(sim.models[1].users == 0.0 and sim.publish() != "", "a copy of a sold AI brings nobody")
	var before := sim.models[0].users
	for i in 600:
		sim.tick(1.0)
	check(sim.models[0].users < before * 0.5, "users drift away")
	check(sim.create_model("Tres") == "" and sim.create_model("Cuatro") != "", "the drive fills up")
	check(sim.delete_model() == "" and sim.models.size() == 2, "an AI can be deleted")


func _data_sources() -> void:
	var sim := GameSim.new()
	build_starter(sim)
	sim.toggle_cable()
	sim.toggle_power()
	sim.create_model("Data")
	sim.inbox.review = false # Without the tray, what users write goes straight in.
	check(sim.buy_pack("pets", true) == "" and sim.model().sentences.size() == 20 and sim.money < GameSim.START_MONEY, "a data pack adds sentences")
	sim.buy_pack("cooking", false)
	check(sim.model().sentences.size() <= 30, "packs respect the memory")
	sim.money = 0.0
	sim.set_data("\n".join(PETS))
	check(sim.buy_pack("pets", false) != "" and sim.model().sentences.size() == 10, "no data without money")
	sim.model().users = 100.0
	for i in 120:
		sim.tick(1.0)
	check(sim.model().sentences.size() > 10 and sim.model().sentences.size() <= 30, "users add sentences: %d" % sim.model().sentences.size())


func _qualities() -> void:
	var item := TextModel.new("Memo")
	item.set_sentences(PETS)
	check(is_equal_approx(Rating.own_share(item), 1.0), "typed sentences are the player's own")
	item.bought.assign(PETS)
	check(Rating.total(item, 8.0, 1.0) == 4.0, "bought sentences count for half")
	item.has_memory = true
	check(Rating.total(item, 8.0, 1.0) == 6.0, "the memory quality adds its bonus")
	var sim := GameSim.new()
	sim.models.append(item)
	sim.chat("my dog is called toto")
	check(sim.chat("my dog is called") == "toto", "it recalls what it was told")
	item.train(5, 0.0)
	check(item.complete("my circle") == "" and item.next_words("my circle").is_empty(), "a word it never read leads nowhere")
	var copy := GameSim.from_dict(sim.to_dict())
	check(copy != null and copy.model().has_memory and copy.model().heard == item.heard and copy.model().bought == item.bought, "qualities and origins are saved")


func _trained(lines: Array[String]) -> Dictionary:
	var model := TextModel.new()
	model.set_sentences(lines)
	for i in 300:
		model.train(20, 0.0)
		if Rating.rate(model).learned >= 0.99:
			break
	return Rating.rate(model)


## Honest data must beat every cheap trick by a wide margin.
func _rating() -> void:
	var words := "cat dog sun car tree fish book door lamp road bird milk rain stone ship king".split(" ")
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var subjects := ["the cat", "my dog", "the bird", "a fish", "the horse"]
	var verbs := ["likes to eat", "wants to chase", "is afraid of", "likes to watch", "wants to eat", "is looking at"]
	var things := ["fresh food", "the ball", "loud noises", "the garden", "small bugs", "the rain", "warm milk", "the door", "green grass", "the moon"]
	var honest: Array[String] = []
	var same: Array[String] = []
	var template: Array[String] = []
	var random: Array[String] = []
	var long: Array[String] = []
	for i in 30:
		honest.append("%s %s %s" % [subjects[i % 5], verbs[i % 6], things[i % 10]])
		same.append("the cat is good")
		template.append("the %s%d is very good" % [words[i % 16], i])
		var line: Array[String] = []
		for j in 6:
			line.append(words[rng.randi_range(0, 15)])
		random.append(" ".join(line))
		long.append("the quick brown fox jumps over the lazy sleeping dog near the old river bank " + words[i % 16])
	var good := float(_trained(honest).score)
	print("honest data scores %.1f" % good)
	check(good >= 3.0, "honest data earns a real score")
	var glued: Array[String] = []
	for i in 30:
		glued.append("w%d v%d w%d v%d" % [i % 10, i % 10, (i + 1 + i / 10) % 10, (i + 1 + i / 10) % 10])
	var short: Array[String] = ["my dog likes to run", "my dog likes to eat", "my dog likes to sleep", "my cat likes to run", "my cat likes to sleep", "my dog likes to play", "my cat likes to eat", "my bird likes to sing"]
	check(float(Rating.assess(short).potential) > 0.0, "the example on screen is worth something")
	for attack: Array in [["glued pairs", glued], ["same line", same], ["one template", template], ["random words", random], ["long line", long]]:
		var score := float(_trained(attack[1]).score)
		print("%s scores %.1f" % [attack[0], score])
		check(score < good / 4.0, "%s does not pay" % attack[0])


func _score(model: AIModel) -> int:
	var score := 0
	for result in model.exam():
		score += 1 if result.passed else 0
	return score


func _persistence() -> void:
	var sim := GameSim.new()
	build_starter(sim)
	sim.toggle_cable()
	sim.toggle_power()
	sim.create_model("Perro")
	sim.set_data("\n".join(PETS))
	sim.set_training(true)
	for i in 400:
		sim.tick(0.1)
	check(sim.model().steps > 0, "training advances while powered")
	sim.publish()
	sim.buy("cooler_stock")
	sim.take("cooler_stock")
	var text := JSON.stringify(sim.to_dict())
	var copy := GameSim.from_dict(JSON.parse_string(text))
	check(copy != null, "save loads")
	if copy == null:
		return
	check(copy.rig.slots == sim.rig.slots and is_equal_approx(copy.money, sim.money), "build and money survive")
	check(copy.inventory.has("cooler_stock") and copy.held == "", "held part returns to the shelf")
	check(not copy.powered and copy.plugged, "loads powered off, still plugged")
	check(copy.model().steps == sim.model().steps and copy.model().complete("my dog") == sim.model().complete("my dog"), "learned weights survive")
	check(copy.model().title == "Perro" and copy.published == sim.published and absf(copy.users() - sim.users()) < 0.01, "the AI and its users survive")
	var broken: Dictionary = JSON.parse_string(text)
	broken.slots.mobo = ""
	check(GameSim.from_dict(broken) == null, "impossible build is rejected")
	broken = JSON.parse_string(text)
	broken.ais[0].weights = ["AAAA", "AAAA"]
	check(GameSim.from_dict(broken) == null, "wrong weight size is rejected")
	check(GameSim.from_dict("garbage") == null, "non-dictionary is rejected")
	var before: Dictionary = JSON.parse_string(text)
	before.erase("ais")
	before.erase("published")
	for key: String in ["mode", "upkeep", "crew", "mascot", "breaker_resets"]:
		before.erase(key)
	before.merge({"models": {}, "best": {"autocomplete": 5}})
	var migrated := GameSim.from_dict(before)
	check(migrated != null and migrated.models.is_empty() and migrated.mode == "normal" and migrated.upkeep.online and migrated.crew.hired.is_empty() and is_equal_approx(migrated.money, sim.money), "an older save keeps the PC and the money")


func _rack() -> void:
	var sim := GameSim.new()
	sim.money = 100000.0
	sim.buy("server_node_4u_gpu")
	sim.take("server_node_4u_gpu")
	check(sim.install("rack/0") != "", "servers need a rack")
	check(sim.buy_rack() == "" and sim.buy_rack() != "", "one rack can be bought")
	check(sim.install("rack/switch") != "", "a server does not fit the switch bay")
	check(sim.install("rack/0") == "", "server mounts")
	check(sim.connect_node(0) != "", "a server needs a switch to connect")
	for id: String in ["prop_net_switch", "accel_verdant_h80", "server_node_1u"]:
		sim.buy(id)
	sim.take("prop_net_switch")
	check(sim.install("rack/switch") == "", "switch mounts")
	sim.take("accel_verdant_h80")
	check(sim.install("rack/0/0") != "", "a closed chassis takes no cards")
	check(sim.toggle_node_open(0) == "" and sim.install("rack/0/0") == "", "an open one does")
	check(sim.connect_node(0) == "" and sim.toggle_node_power(0) != "", "it does not start while slid out")
	check(sim.remove("rack/0") != "", "a server with cards stays in the rack")
	check(sim.toggle_node_open(0) == "" and sim.toggle_node_power(0) == "", "it starts once closed")
	check(sim.compute("tf") == 92.0 and sim.earning() == 680.0, "cards add compute and rent")
	check(sim.toggle_node_open(0) != "" and sim.remove("rack/switch") != "", "a running server cannot be opened or cut off")
	sim.take("server_node_1u")
	check(sim.install("rack/1") == "" and sim.install("rack/2") != "", "second server mounts")
	check(sim.connect_node(1) == "" and sim.toggle_node_power(1) == "", "second server runs")
	var before := sim.money
	for i in 60:
		sim.tick(0.1)
	check(sim.money > before and sim.temperature > GameSim.AMBIENT, "servers earn and heat the room")
	var copy := GameSim.from_dict(JSON.parse_string(JSON.stringify(sim.to_dict())))
	check(copy != null, "a save with a rack loads")
	if copy != null:
		check(copy.rack.part_in("rack/0/0") == "accel_verdant_h80" and copy.rack.nodes[1].cabled and copy.rack.online() == 0, "the rack survives, switched off")
	var old: Dictionary = JSON.parse_string(JSON.stringify(sim.to_dict()))
	old.erase("rack")
	check(GameSim.from_dict(old) != null, "a save from before the rack loads")
	old = JSON.parse_string(JSON.stringify(sim.to_dict()))
	old.rack.parts.erase("rack/0")
	check(GameSim.from_dict(old) == null, "cards without a server are rejected")


## Doing only what the guide says must finish the starter build.
func _guided() -> void:
	for sim: GameSim in [GameSim.new()]:
		for step in 40:
			var target: String = sim.guide().target
			var id := target.get_slice(":", 1)
			var reason := ""
			match target.get_slice(":", 0):
				"part": reason = sim.take(id)
				"slot": reason = sim.install(id)
				"shelf": reason = sim.shelve()
				"outlet": reason = sim.toggle_cable()
				"power": reason = sim.toggle_power()
			check(reason == "", "the guide is right: %s -> %s" % [target, reason])
			if sim.powered:
				break
		check(sim.powered and sim.guide().target == "computer", "the guide leads to a running rig")


static func running(money: float = 180.0) -> GameSim:
	var sim := GameSim.new()
	build_starter(sim)
	sim.toggle_cable()
	sim.toggle_power()
	sim.money = money
	sim.mascot.quiet = true # Her pranks would disturb the numbers.
	return sim


func _case() -> void:
	var sim := GameSim.new()
	sim.money = 9000.0
	for id: String in ["case_corbel_mid", "fan_breeze_120", "fan_breeze_120", "gpu_varro_apex40"]:
		sim.buy(id)
	sim.take("fan_breeze_120")
	check(sim.install("fan1") != "", "front fans need a case")
	sim.shelve()
	sim.take("case_corbel_mid")
	check(sim.install("case") == "" and sim.rig.in_case(), "the case goes on the bench")
	sim.shelve()
	build_starter(sim)
	check(sim.rig.airflow() < 1.0, "a case without fans is hotter than the open bench")
	for slot: String in ["fan", "fan1"]:
		sim.take("fan_breeze_120")
		check(sim.install(slot) == "", "%s takes a fan" % slot)
	check(sim.remove("case") != "", "the case stays while its fans are in")
	check(sim.rig.airflow() > 0.9, "fans make the case breathe")
	sim.remove("gpu0")
	sim.shelve()
	sim.remove("cooler")
	sim.shelve()
	sim.rig.slots["mobo"] = "mobo_plinth_duo"
	sim.take("gpu_varro_apex40")
	check(sim.install("gpu1") != "" and sim.install("gpu0") == "", "a thick card only fits the first slot of a case")
	var copy := GameSim.from_dict(JSON.parse_string(JSON.stringify(sim.to_dict())))
	check(copy != null and copy.rig.slots == sim.rig.slots, "a build in a case survives saving")


func _driving() -> void:
	var sim := running()
	var bill := sim.bill()
	var speed := sim.speed()
	check(sim.set_mode("eco") == "" and sim.bill() < bill and sim.speed() < speed, "eco is cheaper and slower")
	check(sim.bill() / sim.speed() < bill / speed, "eco does more work per dollar")
	check(sim.set_mode("turbo") == "" and sim.speed() > speed and sim.bill() / sim.speed() > bill / speed, "turbo is faster and dearer")
	sim.set_mode("normal")
	check(sim.set_renting(true) == "" and sim.net() > 0.0, "renting the starter PC pays its bill: %.1f" % sim.net())
	var before := sim.money
	for i in 60:
		sim.tick(1.0)
	check(sim.money > before, "rent comes in")
	sim.create_model("A")
	sim.set_data("\n".join(PETS))
	check(sim.set_training(true) == "" and not sim.renting, "training stops the renting")
	sim.set_style("bold")
	var bold := sim.speed()
	sim.set_style("careful")
	check(sim.speed() < bold * 0.5, "careful study is slower")
	var kept: Array[float] = []
	for style: String in ["careful", "bold"]:
		sim.set_style(style)
		for i in 400:
			sim.model().train(2, 0.0)
		sim.model().users = 100.0
		sim.training = false
		for i in 200:
			sim.tick(1.0)
		kept.append(sim.model().users)
	check(kept[0] > kept[1] * 1.15, "careful AIs keep their users: %.0f against %.0f" % kept)
	sim.model().users = 0.0
	sim.money = 0.5
	for i in 60:
		sim.tick(1.0)
	check(sim.broke and sim.money == 0.0 and sim.powered and sim.speed() > 0.0, "without money it slows down, it never locks")
	sim.restart_router()
	sim.set_renting(true)
	for i in 400:
		sim.tick(1.0)
	check(not sim.broke and sim.money >= GameSim.SOLVENT * 0.9, "renting gets the player out of it")


func _upkeep() -> void:
	var sim := running(1000.0)
	for i in 1800:
		sim.tick(1.0)
	check(sim.upkeep.dust > 0.3 and sim.upkeep.wear > 0.2, "half an hour leaves dust %.2f and wear %.2f" % [sim.upkeep.dust, sim.upkeep.wear])
	var hot := sim.temperature
	var slow := sim.speed()
	check(sim.service() != "", "no service while it runs")
	while sim.upkeep.dust > 0.03:
		check(sim.wipe() == "", "wiping works")
	check(sim.wipe() != "", "a clean PC needs no wiping")
	for i in 120:
		sim.tick(1.0)
	check(sim.temperature < hot, "dust made it hotter: %.1f to %.1f" % [hot, sim.temperature])
	sim.toggle_power()
	check(sim.service() == "" and sim.upkeep.wear == 0.0, "a service undoes the wear")
	sim.toggle_power()
	check(sim.speed() > slow, "and gives the speed back")
	sim.create_model("Net")
	sim.model().users = 5000.0
	var dropped := false
	for i in 600:
		sim.tick(1.0)
		if not sim.upkeep.online:
			dropped = true
			break
	check(dropped and sim.earning() == 0.0, "the line drops and the users stop paying")
	check(sim.restart_router() == "" and sim.earning() > 0.0 and sim.restart_router() != "", "restarting the router brings them back")
	var spot := sim.upkeep.litter(RandomNumberGenerator.new())
	check(sim.pick_up(spot) == "" and sim.pick_up(spot) != "", "things on the floor can be picked up")


## Invites, waits for her to arrive and signs.
func _hire(sim: GameSim, role: String) -> String:
	var reason := sim.invite(role)
	if reason != "":
		return reason
	sim.hiring.wait = 0.0
	return sim.hire(role)


## Every résumé is whole, its numbers are those of the game, and nobody is outside the ages asked for.
func _resumes() -> void:
	check(Hiring.data().roles.size() == Crew.ORDER.size(), "one résumé for each role")
	var headings := {}
	for role in Crew.ORDER:
		var page := Hiring.resume(role)
		check(int(page.age) >= Hiring.MIN_AGE and int(page.age) <= Hiring.MAX_AGE, "%s is between 18 and 24" % role)
		check(ResumeSheet.LOOKS.has(page.look) and page.titles.size() == ResumeSheet.TITLES.size(), role + " has her own paper")
		headings[page.look] = true
		headings[page.heading] = true
		var wage := int(Crew.ROLES[role].wage)
		check("$%d" % wage in page.doubts.pay.line and "$%d" % (wage - int(Crew.DISCOUNT)) in page.doubts.pay.better, role + "'s résumé asks for her wage")
		check(", %d" % int(page.age) in Chatter.CREW[role].unlocked, role + " says the same age")
		check(int(page.doubts.skill.asked) != int(page.doubts.pay.asked), role + " answers one thing at a time")
		for i in Hiring.questions().size():
			check(Hiring.doubt_at(role, i) != "" or str(page.answers.get(str(i), "")) != "", "%s answers question %d" % [role, i])
	check(headings.size() == Crew.ORDER.size() * 2, "no two résumés look alike")


func _interview() -> void:
	var sim := running(2000.0)
	var heard: Array[String] = []
	sim.happened.connect(func(kind: String, _data: Dictionary) -> void: heard.append(kind))
	sim.crew.known.assign(Crew.ORDER)
	check(sim.ask_candidate(0) != "" and sim.hire("engineer") != "" and sim.postpone_candidate([]) != "" and sim.turn_down_candidate() != "", "nothing to decide with nobody here")
	check(sim.invite("engineer") == "" and sim.invite("cleaner") != "", "one at a time")
	check(sim.hire("engineer") != "", "no contract before she arrives")
	for i in int(Hiring.TRAVEL) + 1:
		sim.tick(1.0)
	check(sim.hiring.arrived() and "visit" in heard and sim.wages() == 0.0, "she arrives, and is not paid for it")
	check(sim.postpone_candidate(["pay"]) != "", "nothing to improve before asking")
	var page := Hiring.resume("engineer")
	check(sim.ask_candidate(int(page.doubts.skill.asked)) == "" and sim.ask_candidate(int(page.doubts.skill.asked)) != "", "a question is asked once")
	check(sim.ask_candidate(int(page.doubts.pay.asked)) == "" and sim.hiring.doubts("engineer", sim) == (["skill", "pay"] as Array[String]), "the answers bring out what is wrong")
	check(sim.ask_candidate(0) == "" and sim.ask_candidate(1) != "", "three questions and no more")
	var copy := GameSim.from_dict(JSON.parse_string(JSON.stringify(sim.to_dict())))
	check(copy.hiring.visitor == "engineer" and copy.hiring.asked == sim.hiring.asked and copy.hiring.doubts("engineer", copy).size() == 2, "an interview half done is saved")
	check(sim.postpone_candidate(["skill", "pay"]) == "" and sim.hiring.status("engineer", sim) == "away" and sim.invite("engineer") != "", "she goes home to work on it")
	copy = GameSim.from_dict(JSON.parse_string(JSON.stringify(sim.to_dict())))
	for one: GameSim in [sim, copy]:
		for i in int(Hiring.STUDY) * 2 + 2:
			one.tick(1.0)
		check(one.crew.has_better("engineer", "skill") and one.crew.has_better("engineer", "pay") and "engineer" in one.hiring.fresh, "she comes back better, also after loading")
	check("back" in heard and sim.crew.wage("engineer") == float(Crew.ROLES.engineer.wage) - Crew.DISCOUNT, "and asks for less")
	var plain := sim.speed()
	var money := sim.money
	check(_hire(sim, "engineer") == "" and is_equal_approx(sim.speed(), plain * (1.0 + (Crew.SPEED - 1.0) * Crew.BETTER)), "she does 25% more")
	check(is_equal_approx(money - sim.money, float(Crew.ROLES.engineer.fee)) and sim.wages() == sim.crew.wage("engineer") and sim.hiring.visitor == "", "she is paid from the moment she signs")
	check(sim.invite("cleaner") == "", "the next one")
	sim.hiring.wait = 0.0
	check(sim.turn_down_candidate() == "" and sim.hiring.status("cleaner", sim) == "declined" and sim.invite("cleaner") == "", "whoever was turned down can be asked again")
	var old := sim.to_dict()
	old.erase("hiring")
	old.erase("bounties")
	old.crew.erase("better")
	copy = GameSim.from_dict(JSON.parse_string(JSON.stringify(old)))
	check(copy != null and copy.crew.hired == sim.crew.hired and "cleaner" in copy.hiring.fresh, "a save from before keeps loading, and whoever waited has sent her résumé")


func _bounties() -> void:
	var sim := running(1000.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 40:
		sim.bounties.write(sim, rng)
	check(sim.bounties.offers.size() == Bounties.INBOX and sim.bounties.unread() == Bounties.INBOX, "the mailbox fills up and stops")
	for id: String in Bounties.clients():
		check(Bounties.price(id, sim) > Bounties.rented(id, sim.compute("tf")), "%s pays more than renting" % id)
	var ready: Array[String] = []
	for item in sim.bounties.offers:
		if Bounties.missing(item.id, sim) == "":
			ready.append(item.id)
	check(ready.size() >= Bounties.INBOX - 1, "at most one letter is out of reach")
	var speed := sim.speed()
	var id := ready[0]
	var pay := int(sim.bounties.offer(id).pay)
	check(sim.accept_bounty(id) == "" and sim.accept_bounty(id) != "" and is_equal_approx(sim.speed(), speed * (1.0 - float(Bounties.clients()[id].share))), "a job takes its share of the PC")
	check(sim.collect_bounty(id) != "", "it is not paid before it is done")
	var before := float(sim.bounties.job(id).left)
	sim.toggle_power()
	sim.tick(5.0)
	check(float(sim.bounties.job(id).left) == before, "with the PC off it waits")
	sim.toggle_power()
	var copy := GameSim.from_dict(JSON.parse_string(JSON.stringify(sim.to_dict())))
	check(copy.bounties.jobs.size() == 1 and copy.bounties.offers.size() == sim.bounties.offers.size(), "jobs and letters are saved")
	for i in 2000:
		if float(sim.bounties.job(id).left) <= 0.0:
			break
		sim.upkeep.online = true
		sim.tick(1.0)
	var money := sim.money
	check(sim.collect_bounty(id) == "" and is_equal_approx(sim.money - money, pay) and sim.bounties.finished == 1, "it is paid when it is collected")
	sim.bounties.offers.clear()
	sim.bounties.jobs.clear()
	for client: String in ["grandma", "bakery", "noodles"]:
		sim.bounties.offers.append({"id": client, "pay": 10, "read": false})
	check(sim.accept_bounty("grandma") == "" and sim.accept_bounty("bakery") == "" and sim.accept_bounty("noodles") != "", "two at a time")
	sim.money = Bounties.EXTRA_SLOT
	check(sim.buy_job_slot() == "" and sim.buy_job_slot() != "" and sim.accept_bounty("noodles") == "", "the third slot is bought once")
	check(sim.drop_bounty("noodles") == "" and sim.bounties.share() < 0.6, "a job can be left")


func _crew() -> void:
	var sim := running(2000.0)
	check(sim.invite("engineer") != "" and sim.hire("engineer") != "", "nobody comes before she is needed")
	sim.tick(0.1)
	check("engineer" in sim.crew.known and not "electrician" in sim.crew.known, "running the PC brings the engineer")
	var plain := sim.speed()
	check(_hire(sim, "engineer") == "" and sim.hire("engineer") != "" and sim.speed() > plain, "the engineer makes it faster")
	sim.upkeep.wear = 0.5
	sim.crew.known.assign(Crew.ORDER)
	var bill := sim.bill()
	var limit := sim.circuit_limit()
	_hire(sim, "electrician")
	check(sim.bill() < bill and sim.circuit_limit() > limit, "the electrician cuts the bill")
	_hire(sim, "cleaner")
	sim.upkeep.dust = 0.5
	sim.upkeep.litter(RandomNumberGenerator.new())
	_hire(sim, "network")
	sim.upkeep.online = false
	check(sim.crew.job("network", sim) == "router" and sim.crew.job("cleaner", sim).begins_with("mess:"), "each one goes to her own problem")
	for i in 60:
		sim.tick(1.0)
	check(sim.upkeep.wear < 0.5 and sim.upkeep.dust < 0.5 and sim.upkeep.mess.is_empty() and sim.upkeep.online, "each one solves her own problem")
	sim._trip()
	for i in 12:
		sim.tick(1.0)
	check(not sim.tripped, "the electrician resets the breaker")
	_hire(sim, "curator")
	sim.create_model("Data")
	sim.set_data("\n".join(PETS))
	sim.buy_pack("pets", false)
	check(not sim.model().sentences.any(func(line: String) -> bool: return " x" in line), "the curator keeps the junk out")
	var typed := sim.model().sentences.filter(func(line: String) -> bool: return line in PETS).size()
	for i in 600:
		sim.tick(1.0)
	check(sim.model().sentences.filter(func(line: String) -> bool: return line in PETS).size() == typed, "she never deletes what the player wrote")
	var with_all := sim.wages()
	check(with_all == 28.0 and sim.dismiss("curator") == "" and sim.wages() < with_all, "wages follow the crew: %.0f" % with_all)
	sim.money = 0.0
	sim.broke = true
	check(sim.speed() < plain and not sim.crew.working("engineer", sim) and sim.wages() == 0.0, "unpaid crew stops")
	var copy := GameSim.from_dict(JSON.parse_string(JSON.stringify(sim.to_dict())))
	check(copy != null and copy.crew.hired == sim.crew.hired and copy.crew.known == sim.crew.known, "the crew is saved")


## The three newer roles: each rule does what its card says.
func _specialists() -> void:
	var sim := running(5000.0)
	sim.crew.known.assign(Crew.ORDER)
	sim.create_model("Pal")
	sim.model().users = 60.0
	var income := sim.income_per_minute()
	check(_hire(sim, "support") == "" and is_equal_approx(sim.income_per_minute(), income * Crew.PAY), "support makes the users pay more")
	check(sim.crew.job("support", sim) == "desk", "she answers at her counter")
	sim.upkeep.online = false
	check(sim.crew.job("support", sim) == "", "without internet nobody asks her anything")
	sim.upkeep.online = true
	check(_hire(sim, "cooler") == "", "the cooling technician is hired")
	var seen: Array[float] = []
	sim.happened.connect(func(kind: String, data: Dictionary) -> void:
		if kind == "fixed" and data.role == "cooler":
			seen.append(sim.temperature))
	for i in 13:
		sim.temperature = 85.0 # A heat that does not go away by itself.
		sim.tick(1.0)
	check(seen.size() == 1 and seen[0] < 85.0 - Crew.COOL_DOWN + 2.0, "she brings the heat down: %s" % str(seen))

	var build := GameSim.new()
	build.money = 1000.0
	build.crew.known.assign(Crew.ORDER)
	check(_hire(build, "assembler") == "", "the assembler is hired")
	var parts := build.inventory.size()
	check(build.crew.job("assembler", build).begins_with("install:mobo:"), "she starts with the board: " + build.crew.job("assembler", build))
	for i in 100:
		build.tick(1.0)
	check(build.inventory.is_empty() and build.rig.missing_for_boot() == "", "she builds the starting PC from its %d parts" % parts)
	check(build.toggle_cable() == "" and build.toggle_power() == "", "and it boots")
	check(build.crew.job("assembler", build) == "", "she touches nothing while it is on")
	build.toggle_power()
	check(build.remove("gpu0") == "" and build.shelve() == "", "the player takes the card out")
	for i in 30:
		build.tick(1.0)
	check(build.rig.part_in("gpu0") == "", "she leaves alone what the player emptied")
	var copy := GameSim.from_dict(JSON.parse_string(JSON.stringify(build.to_dict())))
	check(copy != null and str(copy.crew.left_empty) == str(["gpu0"]), "that is saved")
	var older: Dictionary = JSON.parse_string(JSON.stringify(build.to_dict()))
	older.crew.erase("left_empty")
	check(GameSim.from_dict(older) != null, "saves from before still load")


func _mascot() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var sim := running(500.0)
	sim.mascot.quiet = false
	sim.create_model("Pal")
	sim.set_data("\n".join(PETS))
	sim.model().users = 50.0
	var seen := {}
	for i in 60:
		var before := [sim.money, sim.inventory.duplicate(), sim.rig.slots.duplicate(), sim.model().sentences.duplicate(), sim.model().steps]
		var idea := sim.mascot.prank(sim, rng)
		seen[idea] = true
		check(before == [sim.money, sim.inventory, sim.rig.slots, sim.model().sentences, sim.model().steps], "a prank costs nothing: " + idea)
		sim.upkeep.mess.clear()
		sim.upkeep.online = true
		sim.door_open = false
		sim.mode = "normal"
	check(seen.size() >= 4, "she knows several pranks: %s" % str(seen.keys()))
	check(not sim.tripped and sim.powered, "she never turns anything off")
	check(sim.mascot.learn(3.0) and sim.mascot.stage == 1 and not sim.mascot.learn(1.0) and sim.mascot.stage == 1, "she grows with the best AI and never goes back")
	sim.mascot.learn(16.0)
	check(sim.mascot.stage == 3, "a great AI makes her a genius")
	sim.upkeep.online = false
	sim.upkeep.litter(rng)
	for i in 80:
		sim.mascot.tick(sim, 1.0, rng)
	check(sim.upkeep.online and sim.upkeep.mess.is_empty(), "a genius fixes things herself")
	sim.set_quiet(true)
	sim.mascot.stage = 0
	for i in 600:
		sim.mascot.tick(sim, 1.0, rng)
	check(sim.upkeep.mess.is_empty() and not sim.door_open, "silenced, she does nothing")

	_jobs(rng)

	# Her advice must follow the state of the game, at every stage and in both languages.
	var cases := {
		"breaker": func(s: GameSim) -> void: s._trip(),
		"offline": func(s: GameSim) -> void: s.upkeep.online = false,
		"broke": func(s: GameSim) -> void: s.broke = true,
		"hot": func(s: GameSim) -> void: s.temperature = 85.0,
		"dust": func(s: GameSim) -> void: s.upkeep.dust = 0.6,
		"wear": func(s: GameSim) -> void: s.upkeep.wear = 0.6,
		"mess": func(s: GameSim) -> void: s.upkeep.mess.assign([0, 1, 2]),
		"build": func(s: GameSim) -> void: s.toggle_power(),
		"first_ai": func(s: GameSim) -> void: s.models.clear(),
		"few_data": func(s: GameSim) -> void: s.set_data("one\ntwo"),
		"no_pattern": func(s: GameSim) -> void: s.set_data("a b\nc d\ne f\ng h\ni j\nk l"),
		"train": func(_s: GameSim) -> void: pass,
		"hire": func(s: GameSim) -> void: s.crew.known.append("engineer"),
	}
	for key: String in cases:
		for stage in 4:
			for code: String in Lang.CODES:
				Lang.code = code
				var state := running(500.0)
				state.create_model("Pal")
				state.set_data("\n".join(PETS))
				state.model().users = 50.0
				cases[key].call(state)
				state._rating = {}
				state.mascot.stage = stage
				var advice := state.mascot.advice(state)
				check(advice.key == key and advice.text != "" and not "%d" in advice.text and not "%s" in advice.text, "%s at stage %d in %s: %s" % [key, stage, code, str(advice)])
	Lang.code = "en"
	var trained := running(20.0)
	trained.create_model("Pal")
	trained.set_data("\n".join(PETS))
	for i in 60:
		trained.model().train(20, 0.0)
	var found: Array[String] = []
	trained._rating = {}
	found.append(trained.mascot.advice(trained).key)
	trained.publish()
	found.append(trained.mascot.advice(trained).key)
	trained.set_mode("eco")
	found.append(trained.mascot.advice(trained).key)
	trained.money = 2000.0
	found.append(trained.mascot.advice(trained).key)
	check(found[0] == "publish" and found[1] == "eco" and found[2] in ["save", "more_data"] and found[3] in ["upgrade", "psu"], "advice moves on as things get done: %s" % str(found))


## Blubi's jobs: each one does its own thing, none of them plays pranks, and they are saved.
func _jobs(rng: RandomNumberGenerator) -> void:
	var sim := running(500.0)
	var mascot := sim.mascot
	var before := sim.net()
	check(mascot.task == "follow" and mascot.earning(true) == 0.0, "she starts by following the player")
	check(sim.set_task("nap") != "" and sim.set_task("watch") != "" and mascot.task == "follow", "unknown and difficult jobs are refused")
	sim.set_quiet(true)
	check(sim.set_task("tablet") == "" and not mascot.quiet, "a job wakes her up")
	check(is_equal_approx(sim.net(), before + Mascot.GIGS[0]), "the tablet pays $%.1f/min" % (sim.net() - before))
	sim.powered = false
	check(is_equal_approx(sim.earning(), Mascot.GIGS[0]), "the tablet does not need the PC")
	var money := sim.money
	var rate := sim.net()
	for i in 60:
		sim._tick_money(1.0)
	check(is_equal_approx(sim.money, money + rate), "a minute on the tablet is paid")
	sim.upkeep.online = false
	check(sim.earning() == 0.0, "without internet the tablet pays nothing")
	sim.upkeep.online = true
	sim.set_quiet(true)
	check(sim.earning() == 0.0 and mascot.task == "tablet", "asleep she earns nothing and keeps her job")
	sim.set_quiet(false)
	for i in 600:
		mascot.tick(sim, 1.0, rng)
	check(sim.upkeep.mess.is_empty() and not sim.door_open, "busy, she plays no pranks")

	sim.set_task("clean")
	sim.upkeep.dust = 0.5
	sim.upkeep.mess.assign([0, 1])
	sim.upkeep.online = false
	for i in 120:
		mascot.tick(sim, 1.0, rng)
	check(is_equal_approx(sim.upkeep.dust, 0.5 - 2.0 * Mascot.SWEEP[0]) and sim.upkeep.mess.is_empty(), "she cleans: dust %.2f" % sim.upkeep.dust)
	check(not sim.upkeep.online, "cleaning, she leaves the router alone")
	mascot.stage = 1
	check(sim.set_task("watch") == "", "an apprentice can watch")
	sim.upkeep.mess.assign([0])
	for i in 30:
		mascot.tick(sim, 1.0, rng)
	check(sim.upkeep.online and sim.upkeep.mess.size() == 1, "watching, she restarts the router and nothing else")
	sim.tripped = true
	for i in 30:
		mascot.tick(sim, 1.0, rng)
	check(not sim.tripped, "and she resets the breaker")

	var copy := GameSim.from_dict(JSON.parse_string(JSON.stringify(sim.to_dict())))
	check(copy != null and copy.mascot.task == "watch", "her job is saved")
	var old := sim.to_dict()
	old.mascot.erase("task")
	check(GameSim.from_dict(old).mascot.task == "follow", "older saves have her following")
	old.mascot.task = "watch"
	old.mascot.stage = 0
	check(GameSim.from_dict(old).mascot.task == "follow", "a job she is not ready for is dropped")


## Every text the rules can show has a Spanish version with the same holes.
func _language() -> void:
	var texts: Array[String] = []
	var finder := RegEx.create_from_string("Lang\\.t\\(\\s*\"((?:[^\"\\\\]|\\\\.)*)\"")
	for folder: String in ["res://sim/", "res://game/"]:
		for file in DirAccess.get_files_at(folder):
			if file.ends_with(".gd"):
				for found in finder.search_all(FileAccess.get_file_as_string(folder + file)):
					texts.append(found.get_string(1).c_unescape())
	for lines: Array in Chatter.LINES.values():
		texts.append_array(lines)
	for role: Dictionary in Chatter.CREW.values():
		texts.append_array(role.values())
	for window: Array in Terminal.WINDOWS.values():
		texts.append(window[0])
	for spec: Array in PartDB.SPECS:
		texts.append(spec[1])
	texts.append_array(Tasks.PAGES)
	for task in Tasks.LIST:
		texts.append_array([task.text, task.how])
	texts.append_array(Cheats.PAGES)
	for event: Dictionary in Events.LIST.values():
		texts.append_array([event.title, event.notice])
	for tab_entry: Array in Extras.TABS:
		texts.append(tab_entry[1])
	texts.append_array(Extras.GRAPHS.values())
	texts.append_array(PauseMenu.QUALITIES)
	for client: Dictionary in Bounties.clients().values():
		texts.append_array([client.from, client.subject, client.letter, client.contract, client.thanks])
		texts.append_array(client.get("teaches", []))
	for cheat in Cheats.LIST:
		texts.append(cheat[2])
	texts.append_array(["THE TEAM", "RÉSUMÉS", "WORKING ON IT", "LETTERS"])
	texts.append_array(Hiring.questions())
	for page: Dictionary in Hiring.data().roles.values():
		for key: String in ["heading", "about", "want", "hobby", "hello", "closing", "sign", "later", "no", "back", "good", "bad", "ps"]:
			texts.append(page[key])
		texts.append_array(page.titles + page.studies + page.jobs + page.quote + page.answers.values())
		for doubt: Dictionary in page.doubts.values():
			for key: String in ["line", "better", "answer", "after", "wish"]:
				texts.append(doubt[key])
	for client: Dictionary in Bounties.clients().values():
		for key: String in ["from", "subject", "letter", "contract", "thanks"]:
			texts.append(client[key])
	texts.append_array(Mascot.TITLES)
	texts.append_array(Mascot.THOUGHTS)
	texts.append_array(Mascot.TASK_NAMES.values())
	texts.append_array(["Blubi (E): cleaning", "Blubi (E): on watch", "Blubi (E): with you", "What should I do now?", "Go to sleep"])
	for lines: Array in Mascot.LINES.values():
		texts.append_array(lines)
	for role: Dictionary in Crew.ROLES.values():
		for key: String in ["title", "category", "problem", "effect", "without", "unlock"]:
			texts.append(role[key])
	texts.append_array(Rig.SLOT_NAMES.values())
	texts.append_array(GameSim.BUILD_ORDER.values())
	var holes := RegEx.create_from_string("%(?:\\.\\d)?[dsf%]")
	var missing: Array[String] = []
	for text in texts:
		if not Lang.spanish().has(text):
			if not text in missing and text != "%s":
				missing.append(text)
			continue
		var there := holes.search_all(text).map(func(hit: RegExMatch) -> String: return hit.get_string())
		var here := holes.search_all(Lang.spanish()[text]).map(func(hit: RegExMatch) -> String: return hit.get_string())
		check(there == here, "the Spanish text has other holes: " + text)
	check(missing.is_empty(), "%d texts have no Spanish version: %s" % [missing.size(), "\n".join(missing)])


## The garage can be finished from an empty bench with the starting money, without help.
func _playthrough() -> void:
	var sim := GameSim.new()
	build_starter(sim)
	sim.toggle_cable()
	sim.toggle_power()
	sim.create_model("Run")
	var subjects := ["the cat", "my dog", "the bird", "a fish", "the horse", "her rabbit"]
	var verbs := ["likes to eat", "wants to chase", "is afraid of", "likes to watch", "plays with"]
	var things := ["fresh food", "the ball", "loud noises", "the garden", "the rain", "warm milk", "the door", "green grass"]
	var lines: Array[String] = []
	var minutes := 0.0
	var lowest := sim.money
	var done_at := 0.0
	# Then on, with more memory and data, until Blubi has learned everything.
	while (not sim.garage_done or sim.mascot.stage < 3) and minutes < 120.0:
		var room := int(sim.memory_limit().sentences)
		if lines.size() < room:
			for i in 10: # What someone types in a couple of minutes.
				if lines.size() < room:
					var at := lines.size()
					lines.append("%s %s %s" % [subjects[at % 6], verbs[(at + at / 6) % 5], things[(at * 3 + at / 8) % 8]])
			sim.set_data("\n".join(lines))
		sim.set_training(true)
		for i in 180:
			sim.tick(1.0)
			lowest = minf(lowest, sim.money)
			if sim.tripped:
				sim.reset_breaker()
				sim.toggle_power()
			sim.restart_router()
		minutes += 3.0
		while sim.upkeep.dust > 0.2:
			sim.wipe()
		sim.publish()
		if sim.garage_done and done_at == 0.0:
			done_at = minutes
		for stick: String in ["ram_tally_8", "ram_tally_16"]:
			if sim.rig.total("ram") < PartDB.stat(stick, "ram") and sim.money > PartDB.price(stick) + 30.0:
				sim.toggle_power()
				sim.buy(stick)
				sim.take(stick)
				sim.install("ram0")
				sim.shelve()
				sim.toggle_power()
	print("playthrough: garage done after %.0f minutes, now %.0f, score %.1f, money %.0f (lowest %.0f), Blubi stage %d" % [done_at, minutes, sim.rated().score, sim.money, lowest, sim.mascot.stage])
	check(done_at >= 5.0 and done_at <= 75.0, "the garage can be finished in one sitting")
	check(sim.mascot.stage == 3, "Blubi can reach her last stage with the same PC and more memory")
