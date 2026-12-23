extends RefCounted
## Plays the real scene: aims the player's ray at each station and uses whatever it hits.

const SAVE := "user://test_save.json"

var failures := 0
var tree: SceneTree
var main: Node


func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		print("FAIL: ", label)


func _frames(count: int = 2) -> void:
	for _i in count:
		await tree.physics_frame
		await tree.process_frame


func _spawn() -> void:
	main = (load("res://game/main.tscn") as PackedScene).instantiate()
	main.save_path = SAVE
	tree.root.add_child(main)
	await _frames(3)


## Stands at `from`, looks at the hotspot, and uses it only if the ray really hits it.
func _use(spot: Hotspot, from: Vector3, label: String) -> void:
	await _frames(1)
	main.player.position = from
	main.player.velocity = Vector3.ZERO
	main.player.look_toward(spot.global_position)
	await _frames(2)
	var hit: Hotspot = main.player.aimed()
	check(hit == spot, "%s is reachable (hit: %s)" % [label, hit.describe.call() if hit != null else "nothing"])
	if hit == spot:
		var reason: String = spot.use.call()
		check(reason == "", "%s: %s" % [label, reason])
	await _frames(1)


func run_in_tree(p_tree: SceneTree) -> int:
	tree = p_tree
	for suffix: String in ["", ".tmp", ".bad"]:
		if FileAccess.file_exists(SAVE + suffix):
			DirAccess.remove_absolute(SAVE + suffix)
	await _spawn()
	var bench_stand := Vector3(0.05, 0.02, -1.45)
	var shelf_stand := Vector3(-2.2, 0.02, -0.6)
	var steps := [
		["mobo_plinth_b1", "mobo"], ["cpu_scrap_core", "cpu"], ["cooler_stock", "cooler"], ["ram_tally_4", "ram0"],
		["ssd_burrow_250", "ssd"], ["gpu_varro_spark", "gpu0"], ["psu_hearth_300", "psu"],
	]
	for step: Array in steps:
		await _use(main.garage.shelf_spots[step[0]], shelf_stand, "shelf " + step[0])
		await _use(main.garage.bench.spots[step[1]], bench_stand, "slot " + step[1])
		check(main.sim.rig.part_in(step[1]) == step[0], step[0] + " is installed")
	await _use(main.garage.outlet_spot, bench_stand, "wall outlet")
	await _use(main.garage.bench.power_spot, bench_stand, "power button")
	check(main.sim.powered, "rig is on")

	await _use(main.garage.terminal_spot, Vector3(1.9, 0.02, -0.6), "computer")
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

	await _use(main.garage.door_spot, Vector3(1.75, 0.02, 1.9), "garage door")
	await _use(main.garage.bench.power_spot, bench_stand, "power off")
	await _use(main.garage.outlet_spot, bench_stand, "unplug")
	await _use(main.garage.bench.spots["gpu0"], bench_stand, "remove GPU")
	await _use(main.garage.return_spot, shelf_stand, "shelve GPU")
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

	var file := FileAccess.open(SAVE, FileAccess.WRITE)
	file.store_string("{broken")
	file.close()
	await _spawn()
	check(FileAccess.file_exists(SAVE + ".bad") and main.sim.money == GameSim.START_MONEY, "a corrupt save is set aside")
	main.queue_free()
	await _frames()
	return failures
