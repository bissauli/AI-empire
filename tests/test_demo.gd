extends "res://tests/scene_suite.gd"
## Plays the web demo doing only what the on-screen marker says, then swaps the graphics card.

const STANDS := {"computer": DESK}


func run_in_tree(p_tree: SceneTree) -> int:
	tree = p_tree
	_check_quality()
	Edition.forced = true
	_clear_saves()
	await _spawn()
	check(main.sim.demo and main.garage.rack == null and main.garage.breaker_spot == null, "the demo leaves out the rack and the breaker")
	var clicks := 0
	while not main.terminal.visible and clicks < 30:
		var target: String = main.sim.guide().target
		await _use(main.garage.marker.target, STANDS.get(target.get_slice(":", 0), BENCH), target)
		clicks += 1
	check(main.terminal.visible, "the marker leads to the computer")
	print("demo: %d clicks from start to the computer" % clicks)
	main.terminal._train.pressed.emit()
	var seconds := 0.0
	while main.sim.training and seconds < 120.0:
		main.sim.tick(0.05)
		seconds += 0.05
	main.terminal._refresh_live()
	print("demo: first AI ready after %.1f seconds of training" % seconds)
	main.terminal._test.pressed.emit()
	check(int(main.sim.best.get("autocomplete", 0)) == AIModel.EXAM_SIZE, "the first AI passes")
	main.terminal._test.pressed.emit()
	check(not main.terminal.visible, "the last button closes the computer")
	check(main.card.visible, "the closing card appears")
	main.card.visible = false
	main.card.resumed.emit()
	await _use(main.garage.bench.power_spot, BENCH, "power off")
	await _check_free_look()
	var other := "gpu_cinder_c900" if main.sim.rig.part_in("gpu0") == "gpu_verdant_v60" else "gpu_verdant_v60"
	await _use(main.garage.shelf_spots[other], BENCH, "other card")
	await _use(main.garage.bench.spots["gpu0"], BENCH, "swap cards")
	await _use(main.garage.return_spot, BENCH, "shelve the first card")
	await _use(main.garage.bench.power_spot, BENCH, "power on again")
	check(main.sim.powered and main.sim.rig.part_in("gpu0") == other, "the demo runs with either card")
	main.save()
	check(not FileAccess.file_exists(save_path), "the demo writes no save")
	main.queue_free()
	await _frames()
	return failures


## A capped browser must keep full quality; a slow graphics card must settle where it is smooth.
func _check_quality() -> void:
	for machine: Array in [["capped at 30", [30.0, 30.0, 30.0], 0], ["fast", [60.0, 60.0, 60.0], 0], ["slow", [28.0, 41.0, 58.0], 2], ["middling", [40.0, 56.0, 60.0], 1]]:
		var quality := Quality.new()
		for i in 8:
			quality.observe(machine[1][quality.level])
		check(quality.level == machine[2], "%s: quality level %d" % [machine[0], quality.level])
		quality.free()
	# Another program slows the computer for a while: the full image must come back afterwards.
	var recovering := Quality.new()
	for fps: float in [20.0, 30.0, 40.0]:
		recovering.observe(fps)
	check(recovering.level > 0, "a slow stretch lowers the quality")
	for i in 20:
		recovering.observe(144.0)
	check(recovering.level == 0, "quality returns once the computer is free, is level %d" % recovering.level)
	recovering.free()


## Without mouse capture the cursor aims, so a part away from the centre of the view is reachable.
func _check_free_look() -> void:
	var player: Player = main.player
	player.position = BENCH
	player.velocity = Vector3.ZERO
	player.look_toward(Vector3(0.0, 0.8, -2.3))
	player.enabled = true
	player.free_look = true
	await _frames()
	var spot: Hotspot = main.garage.bench.spots["cooler"]
	var move := InputEventMouseMotion.new()
	move.position = player.camera.unproject_position(spot.target())
	move.global_position = move.position
	tree.root.push_input(move, true)
	await _frames()
	var hit := player.aimed()
	check(hit == spot, "the cursor aims in free look (hit: %s, cursor %s of %s)" % [hit.describe.call() if hit != null else "nothing", player.aim_point(), tree.root.get_visible_rect().size])
	var yaw := player.rotation.y
	move.relative = Vector2(50, 0)
	move.button_mask = MOUSE_BUTTON_MASK_LEFT
	tree.root.push_input(move, true)
	check(player.rotation.y > yaw, "dragging turns the view")
	yaw = player.rotation.y
	move.button_mask = 0
	move.position = Vector2(tree.root.get_visible_rect().size.x - 2.0, 300.0)
	tree.root.push_input(move, true)
	await _frames(10)
	check(player.rotation.y < yaw, "the right edge turns the view right")
	player.look_toward(Vector3(0.0, 0.8, -2.3))
	# A click that lands before the next frame must act on what is under it, not on the last target.
	for expected: String in ["cooler_cinder_halo", ""]:
		move.position = Vector2(640, 4)
		move.button_mask = 0
		tree.root.push_input(move, true)
		await _frames()
		for pressed: bool in [true, false]:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.pressed = pressed
			click.position = player.camera.unproject_position(spot.target())
			tree.root.push_input(click, true)
		check(main.sim.held == expected, "a quick click acts on what is under it (holding '%s')" % main.sim.held)
	player.free_look = false
	await _frames()
