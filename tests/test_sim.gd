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
	for model: AIModel in [TextModel.new(), VisionModel.new(), MazeModel.new()]:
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
	sim.set_training(true)
	for i in 200:
		sim.tick(0.1)
	check(sim.model().steps > 0, "training advances while powered")
	sim.take_exam()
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
	check(copy.model().steps == sim.model().steps and copy.model().exam() == sim.model().exam(), "learned weights survive")
	var broken: Dictionary = JSON.parse_string(text)
	broken.slots.mobo = ""
	check(GameSim.from_dict(broken) == null, "impossible build is rejected")
	broken = JSON.parse_string(text)
	broken.models.maze.weights = ["AAAA"]
	check(GameSim.from_dict(broken) == null, "wrong weight size is rejected")
	check(GameSim.from_dict("garbage") == null, "non-dictionary is rejected")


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


## Doing only what the guide says must finish the demo build and the starter build.
func _guided() -> void:
	for sim: GameSim in [GameSim.new(), GameSim.new_demo()]:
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
