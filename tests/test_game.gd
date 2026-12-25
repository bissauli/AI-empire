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
	check(main.sitting.busy() and not main.terminal.visible and not main.player.enabled, "using the computer sits the player down first")
	for i in 200:
		if main.terminal.visible:
			break
		await _frames(1)
	check(main.terminal.visible and not main.player.enabled, "terminal opens")
	check(main.garage.chair.position.distance_to(Garage.CHAIR_AT) > 0.1 and main.player.camera.global_position.distance_to(main.garage.screen_at()) < 0.3, "the chair moved and the view is in the screen")
	main.terminal._name.text = "Perro"
	main.terminal._create()
	check(main.sim.models.size() == 1, "an AI is created from the terminal")
	main.terminal._data.text = "\n".join(load("res://tests/test_sim.gd").PETS)
	main.terminal._train.pressed.emit()
	check(main.sim.training and main.sim.model().sentences.size() == 10, "training starts from the terminal")
	for i in 2000:
		main.sim.tick(0.25)
	main.terminal._talk_view.prompt.text = "my dog"
	main.terminal._talk_view.send()
	check(main.terminal._talk_view.reply != "", "the AI answers: " + main.terminal._talk_view.reply)
	main.terminal._do_publish()
	check(main.sim.income_per_minute() > 0.0, "publishing pays")
	main.terminal.close()
	check(not main.terminal.visible and not main.player.enabled, "terminal closes and the player is getting up")
	for i in 200:
		if main.player.enabled:
			break
		await _frames(1)
	check(main.player.enabled and main.player.camera.position.is_equal_approx(Vector3(0, Player.EYE, 0)) and Vector2(main.player.position.x - DESK.x, main.player.position.z - DESK.z).length() < 0.05 and main.garage.chair.position.is_equal_approx(Garage.CHAIR_AT), "the player stands where they were and the chair is back")
	# Escape on the way turns around, and a click skips the film.
	main.garage.terminal_requested.emit()
	await _frames(20)
	await _press("ui_cancel")
	check(main.sitting.way < 0.0 and not main.pause.visible, "Escape gets up again")
	main.sitting.skip()
	check(main.player.enabled and not main.sitting.busy(), "getting up can be skipped")
	main.garage.terminal_requested.emit()
	main.sitting.skip()
	check(main.terminal.visible, "so can sitting down")
	main.terminal.close()
	main.sitting.skip()
	check(main.player.enabled and not main.terminal.visible, "and it closes again")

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
	check(main.sim.rig.part_in("cpu") == "cpu_scrap_core" and main.sim.models.size() == 1 and main.sim.model().title == "Perro", "build and AI persist")
	await _new_game()
	check(main.sim.rig.part_in("cpu") == "" and main.sim.money == GameSim.START_MONEY, "new game resets")
	await _boxes_and_bin()
	await _street()
	await _moving()
	await _courier_visit()
	await _shopping()
	await _menus()
	await _extras()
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


## Buys the workshop at the computer, walks back to the garage and moves in there again, with a reload in between.
func _moving() -> void:
	var sim: GameSim = main.sim
	sim.money = 100.0
	check(sim.buy_place("workshop") != "" and sim.home == "garage", "it cannot be bought without the money")
	sim.money = 7000.0
	sim.loose.items.clear()
	sim.loose.add("part", "gpu_varro_spark", Vector3(2.0, 0.0, 6.0), 0.0) # In the street.
	sim.loose.add("part", "cooler_stock", Vector3(0.5, 0.0, 0.5), 0.0) # In the room.
	var limit := sim.circuit_limit()
	main.garage.terminal_requested.emit()
	main.sitting.skip()
	main.terminal.go("homes")
	main.terminal._homes.buttons.workshop.pressed.emit()
	await _frames(20)
	check(sim.home == "workshop" and sim.money == 1000.0, "bought and moved, $%d left" % int(sim.money))
	check(not main.terminal.visible and main.player.enabled and absf(main.player.position.x) < 1.0, "one is inside the new place")
	check(sim.circuit_limit() > limit and not sim.plugged and not sim.powered, "more watts, and everything unplugged")
	check(sim.loose.items[0].pos.is_equal_approx(Vector3(13.0, 0.0, 6.0)), "what was in the street stays, at %v" % sim.loose.items[0].pos)
	check(sim.loose.items[1].pos.is_equal_approx(Places.arrival("workshop", 0)), "what was in the room comes along and is left in its row, at %v" % sim.loose.items[1].pos)
	await _walk_from(Vector3(11.0, 0.02, 4.6), 0.0, 90)
	check(main.player.position.z < 2.0 and main.player.position.x > 9.0, "one walks into the old garage, at %v" % main.player.position)
	sim.loose.carried = {"kind": "flat", "id": "", "uid": 999, "open": true, "pos": Vector3.ZERO, "yaw": 0.0, "h": 0.0}
	sim.put_down(Vector3(11.0, 0.0, 0.0), 0.0)
	check(sim.loose.items[-1].pos.x > 10.0, "a box put down in the old garage stays there")
	main.save()
	var back := GameSim.from_dict(SaveStore.read(save_path))
	check(back != null and back.home == "workshop" and back.owned_places.size() == 2 and back.loose.items[-1].pos.x > 10.0, "both places survive a reload")
	await _use(main.garage.place_spots.garage, Vector3(11.0 + 1.75, 0.02, 4.4), "the sign of the old garage")
	await _frames(20)
	check(sim.home == "garage" and main.sim.circuit_limit() == limit and sim.loose.items[-1].pos.x < 1.0, "back in the garage with what was left there")


## Out of the door on foot, back through its button, and what is left or saved outside.
func _street() -> void:
	var sim: GameSim = main.sim
	if sim.door_open:
		sim.toggle_door()
	await _frames(90)
	await _walk_from(Vector3(0.0, 0.02, 1.8), PI, 60)
	check(main.player.position.z < 3.0, "a closed door stops the player, z=%.2f" % main.player.position.z)
	sim.toggle_door()
	await _frames(90)
	await _walk_from(Vector3(0.0, 0.02, 1.8), PI, 90)
	check(main.player.position.z > 4.0 and absf(main.player.position.y) < 0.05, "one walks out, at %v" % main.player.position)
	await _frames(90)
	check(main.blubi.global_position.z > Garage.DOORWAY, "Blubi follows outside, at %v" % main.blubi.global_position)
	await _walk_from(main.player.position, PI, 180)
	check(main.player.position.z < Loose.FRONT.end.z, "the fence stops the player, z=%.2f" % main.player.position.z)
	await _walk_from(Vector3(-33.5, 0.02, 6.0), PI * 0.5, 90)
	check(main.player.position.x > Loose.FRONT.position.x, "the street ends, x=%.2f" % main.player.position.x)
	await _walk_from(Vector3(8.0, 0.02, 6.0), -PI * 0.5, 90)
	check(main.player.position.x < Loose.FRONT.end.x, "and so it does at the other end, x=%.2f" % main.player.position.x)
	await _walk_from(Vector3(3.2, 0.02, 7.0), PI, 180)
	check(main.player.position.z < Loose.FRONT.end.z, "no street goes up between the houses, z=%.2f" % main.player.position.z)
	sim.toggle_door()
	await _frames(90)
	await _use(main.garage.outside_door_spot, Vector3(1.75, 0.02, 4.4), "outside door button")
	check(sim.door_open, "the door opens from the street")
	await _frames(90)
	await _walk_from(Vector3(0.0, 0.02, 4.4), 0.0, 90)
	check(main.player.position.z < 2.5, "and one walks back in, z=%.2f" % main.player.position.z)
	var out := Vector3(2.0, 0.0, 5.0)
	check(sim.loose.keep(out) == out and sim.loose.keep(Vector3(9.0, 0.0, 0.0)).x <= Loose.ROOM.end.x, "what is left outside stays there")


func _walk_from(at: Vector3, yaw: float, frames: int) -> void:
	main.player.position = at
	main.player.rotation.y = yaw
	main.player.velocity = Vector3.ZERO
	Input.action_press("move_forward")
	await _frames(frames)
	Input.action_release("move_forward")
	await _frames(2)


## A delivered box from the door to the bin, a part left on the floor, a moved tool and a reload.
func _boxes_and_bin() -> void:
	var sim: GameSim = main.sim
	var view: LooseView = main.garage.loose
	sim.loose.items.clear()
	sim.loose.deliver(["gpu_varro_spark"] as Array[String])
	sim.changed.emit()
	await _frames(3)
	var uid: int = sim.loose.items[0].uid
	var stand: Vector3 = sim.loose.items[0].pos + Vector3(0, 0, -1.1)
	stand.y = 0.02
	await _use(view.spots[uid], stand, "closed box")
	check(sim.loose.items[0].open, "the box opens")
	await _frames(40)
	await _use(view.spots[uid], stand, "open box")
	check(sim.held == "gpu_varro_spark" and sim.loose.items[0].id == "", "the part comes out")
	main.player.look_toward(Vector3(0.4, 0.0, 0.9))
	await _frames(3)
	check(not main._landing.is_empty(), "the floor takes it")
	main.put_down()
	await _frames(3)
	check(sim.held == "" and sim.loose.items.size() == 2, "the part is left on the floor")
	await _use(view.spots[uid], stand, "empty box")
	check(sim.loose.items[0].kind == "flat", "the box is flattened")
	await _frames(30)
	await _use(view.spots[uid], stand, "flat box")
	check(sim.loose.carried.get("kind", "") == "flat" and main.player.hand.get_child_count() > 0, "it is in the hands")
	await _use(view.bin_spot, LooseView.BIN_AT + Vector3(0, 0.02, -1.0), "bin")
	check(sim.loose.carried.is_empty() and sim.loose.items.size() == 1, "it is in the bin")
	check("unpack" in sim.tasks.done and "recycle" in sim.tasks.done, "the notebook saw it")
	check(sim.move_prop("duster") == "", "the duster is picked up")
	await _frames(3)
	var duster: Node = main.garage.dust_spot.get_parent()
	check(main.player.hand.find_children("*", "MeshInstance3D", true, false).size() == duster.find_children("*", "MeshInstance3D", true, false).size(), "all of the duster is in the hands")
	main.player.position = Vector3(0.4, 0.02, -0.2)
	main.player.look_toward(Vector3(0.4, 0.0, 0.9))
	await _frames(3)
	main.put_down()
	await _frames(3)
	check(sim.loose.moved.has("duster") and sim.loose.carried.is_empty(), "the duster stays where it was put")
	var loaded := GameSim.from_dict(JSON.parse_string(JSON.stringify(sim.to_dict())))
	check(loaded != null and loaded.loose.items.size() == 1 and loaded.loose.items[0].id == "gpu_varro_spark", "the loose part is saved")
	check(loaded != null and loaded.loose.moved.has("duster"), "so is the moved duster")


## The whole visit: order, truck, signature at the door and the truck leaving.
func _courier_visit() -> void:
	var view: DeliveryView = main.garage.delivery
	check(main.sim.delivery.enabled, "a new game has the courier")
	var parts: int = main.sim.inventory.size()
	main.sim.buy("cooler_stock")
	main.sim.tick(Delivery.SECONDS + 0.1)
	for i in 1200:
		if view.state == DeliveryView.WAITING:
			break
		await _frames(1)
	check(view.state == DeliveryView.WAITING and view.door_needed(), "she reaches the door and waits")
	await _use(view.spot, Vector3(0.35, 0.0, 0.8), "signature")
	check(main.sim.inventory.size() == parts and main.sim.loose.items.any(func(item: Dictionary) -> bool: return item.kind == "box" and item.id == "cooler_stock") and main.sim.delivery.orders.is_empty(), "the parcel is left at the door")
	for i in 1800:
		if view.state == DeliveryView.AWAY:
			break
		await _frames(1)
	check(view.state == DeliveryView.AWAY and not view.door_needed(), "she leaves and the door closes")


func _wait_for(view: DeliveryView, state: int) -> bool:
	for i in 1800:
		if view.state == state:
			return true
		await _frames(1)
	return false


## Three things bought with the buttons of the shop come in one parcel, and she can be called again.
func _shopping() -> void:
	var sim: GameSim = main.sim
	var view: DeliveryView = main.garage.delivery
	sim.money = 5000.0
	for amount: int in [3, 1]:
		var parts := sim.inventory.size()
		main.terminal.open()
		main.terminal.go("shop")
		await _frames()
		for i in amount:
			(main.terminal._shop._cards[0].buy as Button).pressed.emit()
			await _frames()
		check(sim.delivery.orders.size() == amount and sim.inventory.size() == parts, "%d bought in the shop, on their way" % amount)
		main.terminal.close()
		await _frames()
		check(await _wait_for(view, DeliveryView.WAITING), "she brings the order of %d" % amount)
		await _use(view.spot, Vector3(0.35, 0.0, 0.8), "signature")
		check(sim.inventory.size() == parts and sim.loose.items.size() >= amount and sim.delivery.orders.is_empty(), "the %d boxes are left at the door" % amount)
		check(await _wait_for(view, DeliveryView.AWAY), "she leaves again")
	check("bulk" in sim.tasks.done and "sign" in sim.tasks.done, "the notebook saw both deliveries")


## The MORE sheet: every tab opens, and the two labs answer to clicks.
func _extras() -> void:
	var sim: GameSim = main.sim
	var terminal: Terminal = main.terminal
	terminal.open()
	terminal.go("more")
	var extras: Extras = terminal._extras
	for entry: Array in Extras.TABS:
		(extras.buttons[entry[0]] as Button).pressed.emit()
		await _frames()
		check(extras.visible and extras.tab == entry[0], "the %s tab opens" % entry[1])
	extras.open_tab("vision")
	var view: LabView = extras.labs.vision
	for drawing: Array in [["ring", [1, 2, 3]], ["stick", [2, 7, 12]]]:
		for i: int in drawing[1]:
			view.pad[i].button_pressed = true
		view.name_box.text = drawing[0]
		view.add_drawing()
	check(sim.lab.vision.examples.size() == 2 and not "1" in view.drawing(), "two drawings are added and the pad is wiped")
	extras.open_tab("maze")
	(extras.labs.maze as LabView).cells[1].pressed.emit()
	await _frames()
	check(sim.lab.maze.cell(Vector2i(1, 0)) == "#", "a click on the maze builds a wall")
	sim.events.announce("hike", sim)
	terminal.go("mail")
	await _frames()
	check(Lang.t(Events.LIST.hike.notice) in terminal._mail._use.text, "the mail announces the event")
	terminal.close()
	await _frames()
	main.pause.open()
	main.pause.volume.value = 0.5
	main.pause.zoom.value = 2.0
	main.pause._graphics.pressed.emit()
	check(Sfx.volume == 0.5 and main.player.zoom_speed == 2.0 and main.quality.level == 0 and main.pause.quality == 0, "the options take effect")
	main.save()
	var saved: Dictionary = SaveStore.read(save_path)
	check(float(saved.volume) == 0.5 and float(saved.zoom_speed) == 2.0 and int(saved.quality) == 0, "and are saved")
	main.pause.volume.value = 1.0
	main.pause.close()


func _press(action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	main._unhandled_input(event)
	await _frames()


## The notebook on T, its prizes, and the shortcuts on F2.
func _menus() -> void:
	var sim: GameSim = main.sim
	main.player.enabled = true
	await _press("tasks")
	check(main.notebook.visible and not main.player.enabled, "T opens the notebook")
	main.notebook._page = Notebook.GARAGE
	main.notebook.refresh()
	check(main.notebook._shown.contains(Hud.report(sim)[0]) and main.notebook._shown.contains(sim.guide().text), "the folder tells how the garage is doing")
	var hud: Hud = main.hud
	hud.toast("test")
	hud._process(0.01)
	check(hud._toast_box.visible and not hud._objective_box.visible, "a message and the hint do not pile up")
	hud._process(60.0)
	hud._process(60.0)
	check(not hud._toast_box.visible and hud._objective_box.visible == hud._urgent, "hints leave by themselves")
	var money := sim.money
	main.notebook.claimed.emit("sign")
	await _frames()
	check(sim.money >= money + 24.0 and "sign" in sim.tasks.claimed, "a prize is collected")
	await _press("debug")
	check(main.debug.visible and not main.notebook.visible, "F2 opens the shortcuts instead")
	await _frames(2)
	for id: String in main.debug.buttons:
		var button: Button = main.debug.buttons[id]
		check(button.get_global_rect().end.y < 720.0, "F2: %s is on the screen, ends at %d" % [id, button.get_global_rect().end.y])
	money = sim.money
	(main.debug.buttons["money_1"] as Button).pressed.emit()
	check(sim.money >= money + 999.0, "F2 gives money")
	for id: String in ["hire", "build", "train", "users", "mess", "outage", "trip", "fix", "rack", "surprise", "deliver"]:
		(main.debug.buttons[id] as Button).pressed.emit()
		await _frames()
	check(sim.crew.hired.size() == Crew.ORDER.size() and main.garage.crew.workers.size() == Crew.ORDER.size(), "everyone hired is in the garage")
	check(sim.rack.owned and sim.users() >= 49.0 and sim.delivery.orders.size() == 3, "the other shortcuts work in the garage")
	await _press("debug")
	check(not main.debug.visible and main.player.enabled, "F2 closes them")
