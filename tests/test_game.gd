extends "res://tests/scene_suite.gd"
## Plays the full game from the starter kit: build, power, train, save and load.


func run_in_tree(p_tree: SceneTree) -> int:
	tree = p_tree
	_clear_saves()
	await _spawn()
	var steps := [
		["mobo_plinth_b1", "mobo"], ["cpu_scrap_core", "cpu"], ["cooler_stock", "cooler"], ["ram_tally_4", "ram0"],
		["ssd_burrow_250", "ssd"], ["gpu_varro_spark", "gpu0"], ["psu_hearth_300", "psu"],
	]
	for step: Array in steps:
		await _use(main.garage.shelf_spots[step[0]], SHELF, "shelf " + step[0])
		await _use(main.garage.bench.spots[step[1]], BENCH, "slot " + step[1])
		check(main.sim.rig.part_in(step[1]) == step[0], step[0] + " is installed")
	for i in 10: # New cables are built one per frame.
		await tree.process_frame
	# SATA data, cooler lead, 24-pin, CPU and SATA power. The starter GPU draws from its slot.
	check(main.garage.bench.cables.count == 5, "starter rig has 5 internal cables, got %d" % main.garage.bench.cables.count)
	await _use(main.garage.outlet_spot, BENCH, "wall outlet")
	check(main.garage.bench.cables.count == 6, "the mains cable appears when plugged")
	await _use(main.garage.bench.power_spot, BENCH, "power button")
	check(main.sim.powered, "rig is on")

	await _use(main.garage.terminal_spot, DESK, "computer")
	check(main.terminal.visible and not main.player.enabled, "terminal opens")
	main.terminal._train.pressed.emit()
	check(main.sim.training, "training starts from the terminal")
	var best := 0
	for i in 1200:
		main.sim.tick(0.25)
		if i % 40 == 39:
			best = main.sim.take_exam().score
			if best == AIModel.EXAM_SIZE:
				print("starter rig: Gen 1 perfect after %d game seconds" % ((i + 1) / 4))
				break
	check(best == AIModel.EXAM_SIZE, "starter rig can ace Gen 1")
	check(main.sim.income_per_minute() == 120.0, "an S grade pays")
	main.terminal._exam()
	main.terminal.close()
	check(not main.terminal.visible and main.player.enabled, "terminal closes")

	await _use(main.garage.door_spot, Vector3(1.75, 0.0, 1.9), "garage door")
	await _use(main.garage.bench.power_spot, BENCH, "power off")
	main.player.zoom(-10.0)
	await _frames(40)
	check(main.player.camera.fov < 40.0, "the wheel zooms in")
	main.player.zoom(10.0)
	await _use(main.garage.outlet_spot, BENCH, "unplug")
	main.sim.money = 5000.0
	main.sim.buy("gpu_verdant_v60")
	await _frames()
	await _use(main.garage.shelf_spots["gpu_verdant_v60"], SHELF, "new GPU")
	await _use(main.garage.bench.spots["gpu0"], BENCH, "swap the GPU")
	check(main.sim.rig.part_in("gpu0") == "gpu_verdant_v60" and main.sim.held == "gpu_varro_spark", "the old GPU ends up in hand")
	main.sim.money = 0.0
	await _use(main.garage.bench.spots["gpu0"], BENCH, "swap it back")
	await _use(main.garage.return_spot, SHELF, "shelve the new GPU")
	await _use(main.garage.bench.spots["gpu0"], BENCH, "remove GPU")
	await _use(main.garage.return_spot, SHELF, "shelve GPU")
	check("gpu_varro_spark" in main.sim.inventory, "GPU is back on the shelf")

	main.save()
	var money: float = main.sim.money
	main.queue_free()
	await _frames()
	await _spawn()
	check(absf(main.sim.money - money) < 1.0, "money persists")
	check(main.sim.rig.part_in("cpu") == "cpu_scrap_core" and main.sim.best.get("autocomplete", 0) == 5, "build and grade persist")
	main._new_game()
	await _frames()
	check(main.sim.rig.part_in("cpu") == "" and main.sim.money == GameSim.START_MONEY, "new game resets")
	main.queue_free()
	await _frames()

	var file := FileAccess.open(save_path, FileAccess.WRITE)
	file.store_string("{broken")
	file.close()
	await _spawn()
	check(FileAccess.file_exists(save_path + ".bad") and main.sim.money == GameSim.START_MONEY, "a corrupt save is set aside")
	main.queue_free()
	await _frames()
	return failures
