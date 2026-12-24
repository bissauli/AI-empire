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
	return failures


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
	check(copy.rig.slots == sim.rig.slots and copy.money == sim.money, "build and money survive")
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
	before.merge({"models": {}, "best": {"autocomplete": 5}})
	var migrated := GameSim.from_dict(before)
	check(migrated != null and migrated.models.is_empty() and migrated.money == sim.money, "an older save keeps the PC and the money")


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
