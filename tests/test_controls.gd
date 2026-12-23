extends "res://tests/scene_suite.gd"
## Aiming without mouse capture, and the automatic image quality.


func run_in_tree(p_tree: SceneTree) -> int:
	tree = p_tree
	_check_quality()
	_clear_saves()
	await _spawn()
	for part: Array in [["mobo_plinth_b1", "mobo"], ["cpu_scrap_core", "cpu"], ["cooler_stock", "cooler"]]:
		check(main.sim.take(part[0]) + main.sim.install(part[1]) == "", part[0] + " is installed")
	await _frames(4)
	await _check_free_look()
	main.queue_free()
	await _frames()
	_clear_saves()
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
	for expected: String in ["cooler_stock", ""]:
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
