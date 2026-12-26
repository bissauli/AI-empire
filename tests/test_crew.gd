extends "res://tests/scene_suite.gd"
## Plays the parts of the garage that are not the rack: building in a case, upkeep by hand, hiring, Blubi and the language.

const TOOLS := Vector3(0.75, 0.0, -1.45)
const FLOOR := Vector3(-2.2, 0.0, 0.0) ## In front of what stands under the shelf.
const ROUTER := Vector3(2.2, 0.0, 0.1)
const CASE_STEPS := [
	["case_corbel_mid", "case"], ["mobo_plinth_b1", "mobo"], ["cpu_scrap_core", "cpu"], ["cooler_stock", "cooler"], ["ram_tally_4", "ram0"],
	["ssd_burrow_250", "ssd"], ["psu_hearth_300", "psu"], ["fan_breeze_120", "fan2"], ["gpu_varro_spark", "gpu0"],
]


func run_in_tree(p_tree: SceneTree) -> int:
	tree = p_tree
	_clear_saves()
	await _spawn()
	Lang.use("en")
	var sim: GameSim = main.sim
	sim.money = 9000.0
	for id: String in ["case_corbel_mid", "fan_breeze_120"]:
		check(sim.buy(id) == "", "buys " + id)
	await _frames()
	for step: Array in CASE_STEPS:
		await _use(main.garage.shelf_spots.get(step[0]), FLOOR if step[1] == "case" else SHELF, "shelf " + step[0])
		await _use(main.garage.bench.spots[step[1]], BENCH, "slot %s of the case" % step[1], step[1] == "fan2")
		check(sim.rig.part_in(step[1]) == step[0], "%s is in the case" % step[0])
	await _use(main.garage.outlet_spot, BENCH, "wall outlet")
	await _use(main.garage.bench.power_spot, BENCH, "power button of the case")
	check(sim.powered, "the PC in the case is on")

	# Upkeep by hand.
	sim.upkeep.dust = 0.6
	sim.upkeep.wear = 0.5
	sim.upkeep.online = false
	sim.upkeep.mess.assign([1, 3])
	sim.changed.emit()
	await _frames()
	await _use(main.garage.dust_spot, TOOLS, "duster")
	check(sim.upkeep.dust < 0.6, "the duster cleans")
	check(main.garage.service_spot.describe.call().begins_with("!") and sim.service() != "" and sim.upkeep.wear >= 0.5, "no service with the PC on")
	await _use(main.garage.router_spot, ROUTER, "router")
	check(sim.upkeep.online, "the router brings the line back")
	await _use(main.garage.mess_spots[1], Garage.MESS_AT[1] + Vector3(0, 0, 0.8), "can on the floor")
	check(not 1 in sim.upkeep.mess, "it is picked up")
	await _use(main.garage.bench.power_spot, BENCH, "power off")
	await _use(main.garage.service_spot, TOOLS, "service")
	check(sim.upkeep.wear < 0.1, "the paste undoes the wear")

	# Hiring in person.
	check(main.garage.crew.workers.is_empty() or not sim.crew.known.is_empty(), "nobody shows up before time")
	sim.crew.known.assign(Crew.ORDER)
	sim.upkeep.dust = 0.0
	sim.upkeep.mess.clear()
	sim.changed.emit()
	await _frames(4)
	check(main.garage.crew.workers.is_empty(), "whoever only sent her résumé is not in the garage")
	await _interviews()
	for role: String in Crew.ORDER:
		if not role in sim.crew.hired: # The first ones went through the whole interview.
			sim.hiring.visitor = role
			sim.hiring.wait = 0.0
			check(sim.hire(role) == "", role + " signs")
	await _frames(4)
	for role: String in Crew.ORDER:
		var worker: Worker = main.garage.crew.workers[role]
		worker.position = worker.home
		var from := worker.home + (Vector3(0, 0, 0) - worker.home).normalized() * 1.2
		var words: String = main.chatter.speech.line
		await _use(worker.spot, Vector3(from.x, 0, from.z), "talk to " + role)
		main.chatter.update(0.1, true, false)
		check(main.chatter.speech.line != words, "%s answers: %s" % [role, main.chatter.speech.line])
		words = main.chatter.speech.line
		check(worker.spot.other.call() == "", "%s can be scolded" % role)
		main.chatter.update(0.1, true, false)
		await _frames(2)
		check(main.chatter.speech.line == Lang.t(Chatter.CREW[role].scolded) and worker._figure.mood == "scolded", "%s says she is sorry" % role)
	sim.upkeep.mess.assign([0])
	sim.changed.emit()
	var sora: Worker = main.garage.crew.workers["cleaner"]
	await _frames(20)
	check(sora.position.distance_to(sora.home) > 0.05 or not 0 in sim.upkeep.mess, "the cleaner goes for the mess")
	await _check_hands()
	_check_walk()
	await _check_passing()
	await _check_circle()
	_check_tails()
	_check_seated_tails()
	_check_grasps()
	main.terminal.open()
	main.terminal.go("team")
	await _frames()
	main.terminal._team.open_tab("team")
	await _frames()
	main.terminal._team._cards[0].button.pressed.emit()
	check(not Crew.ORDER[0] in sim.crew.hired, "she can be let go from the computer")
	main.terminal.go("tune")
	await _frames()
	main.terminal._tuning.buttons["mode:eco"].pressed.emit()
	check(sim.mode == "eco", "eco mode from the computer")
	main.terminal.close()

	# Blubi and the language.
	var tests_line: String = main.chatter.speech.line
	main.blubi.asked.emit()
	main.chatter.update(0.1, true, false)
	check(main.chatter.speech.line != tests_line, "Blubi answers: " + main.chatter.speech.line)
	# Her menu: the key, a click on her, the numbers and the buttons.
	_key(KEY_E)
	await _frames()
	check(main.orders.visible and not main.player.enabled, "E opens her menu")
	sim.mascot.stage = 0
	main.orders.refresh()
	check(main.orders.buttons["watch"].disabled, "a difficult job is locked")
	_key(KEY_5)
	await _frames()
	check(main.orders.visible and sim.mascot.task == "follow", "a locked job cannot be chosen")
	_key(KEY_3)
	await _frames()
	check(not main.orders.visible and main.player.enabled and sim.mascot.task == "tablet", "3 sends her to the tablet")
	await _frames(200)
	check(main.blubi.global_position.distance_to(Blubi.BED) < Blubi.SEAT and main.blubi._tablet.visible, "she sits in her bed with the tablet")
	check(_blubi_grip(main.blubi) < 0.02, "her hands are on the tablet (%.1f cm off)" % (_blubi_grip(main.blubi) * 100.0))
	_check_blubi(main.blubi)
	await _use(main.blubi.spot, Vector3(1.75, 0, -1.3), "Blubi in her bed", true)
	check(main.orders.visible, "clicking her opens the menu")
	main.orders.buttons["clean"].pressed.emit()
	await _frames(4)
	check(sim.mascot.task == "clean" and main.blubi._duster.visible and not main.blubi._tablet.visible, "she cleans with her duster")
	_key(KEY_E)
	await _frames()
	_key(KEY_E)
	await _frames()
	check(not main.orders.visible and main.player.enabled, "E closes it again")
	main._toggle_quiet()
	await _frames()
	check(sim.mascot.quiet and main.pause.quiet.button_pressed, "she can be silenced")
	check(Lang.code == "en", "a new game starts in English")
	main.pause._language.pressed.emit()
	await _frames()
	check(Lang.code == "es" and main.pause._language.text == "Idioma: español", "the menu changes it to Spanish")
	check(Lang.t("Power on") == "Encender", "Spanish is on")
	main.save()
	main.queue_free()
	await _frames()
	await _spawn()
	check(Lang.code == "es" and main.sim.mascot.quiet and main.sim.mascot.task == "clean", "language, silence and her job persist")
	check(main.sim.crew.hired.size() == Crew.ORDER.size() - 1 and main.sim.rig.part_in("case") == "case_corbel_mid", "crew and case persist")
	main.pause._language.pressed.emit()
	check(Lang.code == "en" and main.pause._language.text == "Language: English", "and back to English")
	main.queue_free()
	await _frames()
	# Saves from before kept the language of the system, which nobody chose.
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(save_path))
	saved.erase("chosen_language")
	saved["language"] = "es"
	var file := FileAccess.open(save_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(saved))
	file.close()
	await _spawn()
	check(Lang.code == "en" and main.sim.mascot.quiet, "an older save opens in English with its progress")
	main.queue_free()
	await _frames()
	_clear_saves()
	return failures


## The computer, the door, the stool, the questions, the pen and the contract, as a player would go through them.
func _interviews() -> void:
	var sim: GameSim = main.sim
	var view: Interview = main.interview
	var money := sim.money
	# Yuki is asked to come back, and does so with a better résumé.
	await _invite("curator")
	await _sit_down("curator")
	check(view.buttons.hire.disabled and view.buttons.later.disabled, "no decision before the first question")
	view.ask(int(Hiring.resume("curator").doubts.pay.asked))
	view.buttons.later.pressed.emit()
	check(view.ticks.keys() == ["pay"], "only what came out can be asked of her: %s" % [view.ticks.keys()])
	view.buttons.send.pressed.emit()
	check(sim.hiring.status("curator", sim) == "away" and not "curator" in sim.crew.hired, "she goes to work on it")
	view.skip()
	await _gone("curator")
	check(not view.visible and main.player.enabled, "the player is standing again")
	var before := sim.crew.wage("curator")
	sim.hiring.away["curator"] = 0.01
	await _frames(4)
	check(sim.crew.has_better("curator", "pay") and sim.crew.wage("curator") < before, "she comes back asking for less")
	# This time she signs, after the player does it with the mouse.
	await _invite("curator")
	await _sit_down("curator")
	view.ask(0)
	view.buttons.hire.pressed.emit()
	await _frames(4)
	check(view.buttons.sign.disabled, "an empty line signs nothing")
	view.sign_contract()
	check(view.signed < 0.0, "nor does the key")
	_draw_line(view._names, [Vector2(30, 90), Vector2(34, 92)])
	check(view.buttons.sign.disabled, "a dot is not a signature")
	view.buttons.clear.pressed.emit()
	check(view.strokes.is_empty(), "the line can be cleared")
	_draw_line(view._names, [Vector2(30, 90), Vector2(80, 30), Vector2(130, 110), Vector2(600, 40)])
	check(view.strokes.size() == 1 and view.ink() > Interview.ENOUGH and not view.buttons.sign.disabled, "the mouse signs: %d px" % view.ink())
	check(Array(view.strokes[0]).all(func(p: Vector2) -> bool: return Interview.PEN_BOX.grow(0.1).has_point(p)), "the ink stays in its box")
	money = sim.money
	view.buttons.sign.pressed.emit()
	await _frames(10)
	check(not "curator" in sim.crew.hired, "she does not work until she has signed too")
	for i in 600:
		if not view.visible:
			break
		await _frames(1)
	check("curator" in sim.crew.hired and sim.money < money and not view.visible, "both signed: she works here")
	for role: String in Crew.ORDER:
		var made := Signature.of(role)
		var box := Rect2(made.strokes[0][0][0], Vector2.ZERO)
		for entry: Array in made.strokes:
			for p: Vector2 in entry[0]:
				box = box.expand(p)
		check(box.position.x > -8 and box.end.x < 232 and box.position.y > -92 and box.end.y < 34, "%s signs on her line: %s" % [role, box])
	# And one is turned down.
	await _invite("network")
	await _sit_down("network")
	view.turn_down()
	view.skip()
	check(not "network" in sim.crew.hired and sim.hiring.visitor == "", "no is no")
	await _gone("network")
	# The mail: a job is taken, done and paid from the computer.
	main.terminal.open()
	Cheats.run("mail", sim)
	main.terminal.go("mail")
	await _frames()
	var mail: Mailbox = main.terminal._mail
	check(mail.letters.size() >= 1, "there are letters")
	mail.letters[mail.letters.keys()[0]].pressed.emit()
	mail.refresh()
	check(sim.powered or mail.main_button.disabled, "no job with the PC off")
	if not sim.powered:
		check(sim.toggle_power() == "", "the PC goes on")
	mail.refresh()
	money = sim.money
	mail.main_button.pressed.emit()
	check(sim.bounties.jobs.size() == 1, "a job is taken")
	Cheats.run("jobs", sim)
	mail.refresh()
	mail.main_button.pressed.emit()
	check(sim.money > money and sim.bounties.jobs.is_empty(), "and paid when it is done")
	sim.toggle_power()
	main.terminal.close()


func _gone(role: String) -> void:
	for i in 900:
		if not main.garage.crew.workers.has(role):
			break
		await _frames(1)
	check(not main.garage.crew.workers.has(role), role + " leaves through the door")


func _invite(role: String) -> void:
	main.terminal.open()
	main.terminal.go("team")
	main.terminal._team.open_tab("resumes")
	await _frames()
	main.terminal._team.names[role].pressed.emit()
	main.terminal._team.invite.pressed.emit()
	check(main.sim.hiring.visitor == role, role + " is invited from the computer")
	main.terminal.close()
	main.player.position = Vector3(1.6, 0, -0.4)
	main.sim.hiring.wait = 0.01
	for i in 900:
		await _frames(1)
		var worker: Worker = main.garage.crew.workers.get(role)
		if worker != null and worker.seated():
			return
	check(false, role + " sits down for her interview")


func _sit_down(role: String) -> void:
	await _use(main.garage.crew.workers[role].spot, Vector3(0.0, 0, 0.4), "interview with " + role)
	check(main.interview.visible and not main.player.enabled, "the player sits down")
	main.interview.skip()
	await _frames(4)
	check(main.interview.page == "talk", "they talk")


func _draw_line(on: Control, points: Array) -> void:
	for i in points.size():
		var event: InputEventMouse = InputEventMouseMotion.new() if i > 0 else InputEventMouseButton.new()
		if i == 0:
			event.button_index = MOUSE_BUTTON_LEFT
			event.pressed = true
		event.position = on.global_position + points[i]
		tree.root.push_input(event, true)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.position = on.global_position + points[-1]
	tree.root.push_input(up, true)


func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	main._unhandled_input(event)


## Everyone at work really holds what she works with.
func _check_hands() -> void:
	var sim: GameSim = main.sim
	var before := sim.to_dict()
	sim.create_model("Hands")
	sim.model().users = 50.0
	sim.upkeep.online = true
	sim.upkeep.wear = 0.5
	sim.upkeep.mess.assign([0])
	if not sim.powered:
		check(sim.toggle_power() == "", "the PC is on for the crew")
	sim.training = true
	sim.temperature = 66.0
	for round: Array in [["engineer", "cleaner", "curator", "cooler", "support"], ["network"], ["electrician"], ["assembler"]]:
		match round[0]:
			"network": sim.upkeep.online = false
			"electrician": sim._trip()
			"assembler":
				sim.tripped = false
				sim.inventory.append("ram_tally_4")
				sim.crew.left_empty.clear()
				sim.rig.slots["ram0"] = ""
				sim.changed.emit()
		# By her own clock and not by frames, or a fast machine sees only a piece of each movement.
		var held := {}
		var began := {}
		var done := {}
		for i in 1500:
			# The reason for each job stays there until she has been seen.
			sim.training = sim.powered
			sim.temperature = 66.0
			sim.upkeep.wear = 0.5
			sim.model().users = 50.0
			for role: String in round:
				if done.has(role):
					continue
				sim.crew._wait[role] = 0.0
				var worker: Worker = main.garage.crew.workers[role]
				if i == 1:
					worker.position = worker._goal
				if not worker.at_work():
					began.erase(role) # The last job ended: the next one starts with her arms on the way.
					continue
				var now: float = worker._figure._time
				if not began.has(role):
					began[role] = now
				elif now - float(began[role]) > 1.0:
					held[role] = maxf(held.get(role, 0.0), worker.grip_error())
					done[role] = now - float(began[role]) > (2.0 if role == "assembler" else 5.0)
					if not done[role]:
						done.erase(role)
			await _frames(1)
			if done.size() == round.size():
				break
		for role: String in round:
			check(done.has(role), "%s gets to work: %s, %.1f m away" % [role, sim.crew.job(role, sim), main.garage.crew.workers[role].position.distance_to(main.garage.crew.workers[role]._goal)])
			check(float(held.get(role, 1.0)) < 0.02, "%s holds her work through a whole movement, %.0f mm off" % [role, float(held.get(role, 9.0)) * 1000.0])
	sim.rig.slots["ram0"] = "ram_tally_4"
	sim.inventory.erase("ram_tally_4")
	sim.models.pop_back()
	sim.active_model = 0
	sim.training = false
	sim.upkeep.online = bool(before.upkeep.get("online", true))
	sim.changed.emit()
	await _frames(2)


## She walks forwards: the foot on the floor goes back at her speed, and the knee folds while the leg comes forward.
func _check_walk() -> void:
	for role: String in Crew.ORDER + ["courier"]:
		var figure := Figure.new()
		main.add_child(figure)
		figure.setup(role)
		figure.set_process(false)
		figure.pace = Worker.SPEED
		var bones: Skeleton3D = figure._skeleton
		var before := Vector3.ZERO
		var slip := 0.0
		var fold_ahead := 0.0
		var fold_back := 0.0
		var steps := 0
		for i in 180:
			figure._process(1.0 / 60.0)
			var foot := bones.get_bone_global_pose(figure._rest["Foot_R"][0]).origin * float(Figure.HEIGHT[role])
			var knee := bones.get_bone_global_pose(figure._rest["LowerLeg_R"][0]).origin * float(Figure.HEIGHT[role])
			var hip := bones.get_bone_global_pose(figure._rest["UpperLeg_R"][0]).origin * float(Figure.HEIGHT[role])
			var part := fposmod(figure._stride / TAU, 1.0)
			if i > 60:
				var going := (foot.z - before.z) * 60.0 # Positive is backwards: she faces -Z.
				var fold := (knee - hip).angle_to(foot - knee)
				if part > 0.15 and part < 0.36:
					slip = maxf(slip, absf(going - Worker.SPEED))
				if going < 0.0:
					fold_ahead = maxf(fold_ahead, fold)
					steps += 1
				elif part < 0.36:
					fold_back = maxf(fold_back, fold)
				check(knee.z < lerpf(hip.z, foot.z, 0.5) + 0.01, "%s bends her knee forwards" % role)
			before = foot
		check(slip < 0.02 and steps > 20 and fold_ahead > fold_back + 0.15, "%s walks forwards: slips %.3f m/s, folds %.2f coming and %.2f standing" % [role, slip, fold_ahead, fold_back])
		figure.free()


## Two of them on the same line go round each other, and nobody spins on the spot.
func _check_passing() -> void:
	var walker: Worker = main.garage.crew.workers["network"]
	var other: Worker = main.garage.crew.workers["curator"]
	main.garage.crew.set_process(false)
	for girl: Worker in main.garage.crew.workers.values():
		girl.set_process(false)
	var places := [walker.position, other.position]
	walker.position = Vector3(-1.5, 0, 0.5)
	other.position = Vector3(0, 0, 0.5)
	walker.send(Vector3(1.5, 0, 0.5), Vector3(3, 0, 0.5))
	var nearest := 9.0
	var turned := 0.0
	for i in 420:
		var before := walker.rotation.y
		walker._process(1.0 / 60.0)
		turned = maxf(turned, absf(angle_difference(before, walker.rotation.y)) * 60.0)
		nearest = minf(nearest, walker.position.distance_to(other.position))
	check(nearest > 0.4 and walker.at_work(), "she goes round the other: %.2f m, %.2f m from her place" % [nearest, walker.position.distance_to(walker._goal)])
	check(turned < Worker.TURN + 0.1, "she turns smoothly: %.1f rad/s" % turned)
	walker.position = places[0]
	other.position = places[1]
	for girl: Worker in main.garage.crew.workers.values():
		girl.set_process(true)
	main.garage.crew.set_process(true)
	await _frames(1)


## Whoever walks round her sees all of her: only her head and eyes follow.
func _check_circle() -> void:
	var worker: Worker = main.garage.crew.workers["network"]
	main.garage.crew.set_process(false)
	worker.send(Vector3.INF, Vector3.INF)
	worker.position = worker.home
	worker._face(worker.facing - worker.home)
	await _frames(30)
	var stood := worker.rotation.y
	var turned := 0.0
	var looks := Vector2.ZERO # The farthest to each side.
	for i in 120:
		var angle := i / 120.0 * TAU
		main.player.position = worker.home + Vector3(sin(angle), 0, cos(angle)) * 1.3
		main.player.velocity = Vector3.ZERO
		await _frames(1)
		turned = maxf(turned, absf(angle_difference(stood, worker.rotation.y)))
		looks = Vector2(minf(looks.x, worker._figure.look.x), maxf(looks.y, worker._figure.look.x))
	check(turned < 0.01, "her body stays put while the player walks round her: %.2f rad" % turned)
	check(looks.x < -0.6 and looks.y > 0.6, "her head follows: %s" % looks)
	main.garage.crew.set_process(true)


## Tails hang from the clothes, swing when she is happy, are stiff only in a fright and go down when she is sorry.
## The fingers close on what she holds: they touch it and do not go into it.
func _check_grasps() -> void:
	for step: Array in [["cleaner", "sweep", 3, 3], ["cleaner", "dust", 3, 0], ["engineer", "service", 3, 0], ["electrician", "breaker", 0, 3],
			["curator", "write", 2, 3], ["support", "tablet", 0, 3], ["cooler", "measure", 2, 3], ["network", "plug", 2, 0],
			["courier", "carry", 2, 2, Vector3(0.42, 0.26, 0.28)], ["assembler", "carry", 3, 3, Vector3(0.45, 0.05, 0.38)], ["assembler", "carry", 0, 0, Vector3(0.09, 0.012, 0.09)]] + _moving_grasps():
		var figure := Figure.new()
		main.add_child(figure)
		figure.setup(step[0])
		figure.set_process(false)
		figure._habit_left = 900.0
		figure.task = step[1]
		if step.size() > 4:
			figure.cargo = step[4]
		for i in 150:
			figure._process(1.0 / 60.0)
		for side: String in ["R", "L"]:
			var needed: int = step[2 if side == "R" else 3]
			var air := figure.finger_air(side)
			var on := air.filter(func(gap: float) -> bool: return gap < 0.006).size()
			check(needed == 0 or on >= needed, "%s holds with %d fingers of her %s hand (%s), needs %d: %s" % [step[0], on, side, step[1], needed, air])
			check(air.is_empty() or float(air.min()) > -0.005, "%s keeps the fingers of her %s hand out of it (%s): %s" % [step[0], side, step[1], air])
		if step.size() > 5: # The same while she walks.
			figure.pace = Moving.SPEED
			var worst := 0.0
			for i in 90:
				figure._process(1.0 / 60.0)
				worst = maxf(worst, figure.held_error)
			check(worst < 0.02, "%s keeps hold of it as she walks (%s): %.0f mm off" % [step[0], step[1], worst * 1000.0])
		figure.free()


## Moving day: every girl with the trolley and with one of its boxes.
func _moving_grasps() -> Array:
	var list := []
	for role: String in Crew.ORDER + ["courier"]:
		list.append([role, "push", 4, 4, Vector3.ONE * 0.1, true])
		list.append([role, "carry", 2, 2, MovingView.BOX, true])
	return list


## Sitting down, seated and getting up: the tail stays over the floor and out of the stool, and its locks go together.
func _check_seated_tails() -> void:
	for role: String in Crew.ORDER + ["courier"]:
		var figure := Figure.new()
		main.add_child(figure)
		figure.setup(role)
		figure.set_process(false)
		figure._habit_left = 900.0
		figure.tail._flick = 999.0 # Without the flicks it does by itself, which are quick on purpose.
		var lowest := INF
		var part := 0.0
		var fastest := 0.0
		var restless := 0.0
		var settled := 0 ## Frames since she last smiled: then she wags.
		var inside := 0
		var last := PackedVector3Array()
		for i in 420:
			figure.sitting = i > 60 and i < 300
			figure._process(1.0 / 60.0)
			if i < 30:
				continue
			var chains: Array[Dictionary] = figure.tail._chains
			var middle: PackedVector3Array = chains[0].at
			for c in chains.size():
				var at: PackedVector3Array = chains[c].at
				for k in range(1, at.size()):
					lowest = minf(lowest, at[k].y)
					if c > 0:
						var by := mini(Tail.SPLIT + k - 1, middle.size() - 2)
						part = maxf(part, (at[k] - at[k - 1]).angle_to(middle[by + 1] - middle[by]))
			if figure.sat >= 1.0:
				for k in range(3, middle.size()):
					if middle[k].y < Figure.SEAT - 0.03 and Vector2(middle[k].x, middle[k].z - Figure.SIT_BACK).length() < Tail.SEAT_EDGE - 0.01:
						inside += 1
			if not last.is_empty():
				var pace := last[-1].distance_to(middle[-1]) * 60.0
				fastest = maxf(fastest, pace)
				settled = settled + 1 if figure.tail.pose == "calm" else 0
				if i > 210 and i < 300 and settled > 90: # Long seated: nothing moves it but its own sway.
					restless = maxf(restless, pace)
			last = middle.duplicate()
		check(lowest > 0.0, "%s keeps her tail over the floor: %.0f mm" % [role, lowest * 1000.0])
		check(part < 0.9, "%s keeps the locks of her tail together: %.2f rad" % [role, part])
		check(fastest < 6.0, "%s's tail does not jump as she sits: %.1f m/s" % [role, fastest])
		check(restless < 1.5, "%s's tail is quiet while she sits: %.1f m/s" % [role, restless])
		check(inside == 0, "%s's tail is not in the stool: %d" % [role, inside])
		figure.free()


func _check_tails() -> void:
	for role: String in Crew.ORDER + ["courier"]:
		var figure := Figure.new()
		main.add_child(figure)
		figure.setup(role)
		figure.set_process(false)
		var seen := {}
		var apart := 0.0
		figure.tail._flick = 999.0 # Without the flicks it does by itself now and then.
		for mood: String in ["", "happy", "wow", "scolded"]:
			figure.mood = mood
			var tip := Vector2.ZERO
			var least := INF
			var most := -INF
			var settled := 0
			for i in 260:
				figure._process(1.0 / 60.0)
				settled = settled + 1 if mood != "" or figure.tail.pose == "calm" else 0 # At ease she smiles now and then, and wags.
				apart = maxf(apart, figure.tail.root_error())
				if i > 120 and settled > 90:
					tip += figure.tail.tip() / 139.0
					least = minf(least, figure.tail.tip().x)
					most = maxf(most, figure.tail.tip().x)
			seen[mood] = [tip, most - least, figure.tail.stiffness]
		check(apart < 0.001, "%s keeps her tail on: %.1f mm off" % [role, apart * 1000.0])
		check(seen["happy"][1] > 0.25 and seen["happy"][1] > float(seen[""][1]) * 1.5, "%s wags when happy: %.2f m, %.2f at rest" % [role, seen["happy"][1], seen[""][1]])
		check(seen["wow"][2] > 0.9 and seen["wow"][1] < 0.06 and (seen["wow"][0] as Vector2).y > 0.15, "%s is stiff in a fright: %s" % [role, seen["wow"]])
		check(seen[""][2] < 0.1 and seen["happy"][2] < 0.1 and seen["scolded"][2] < 0.1, "%s is loose the rest of the time" % role)
		check((seen["scolded"][0] as Vector2).y < -0.25, "%s hides her tail: %s" % [role, seen["scolded"]])
		for side: String in ["L", "R"]:
			check(figure._skeleton.find_bone("Gaze_" + side) >= 0 or figure._skeleton.find_bone("Gaze." + side) >= 0, "%s has an eye to move, %s" % [role, side])
		figure.free()


## How far the palm of the hand that holds the tablet is from its edge.
func _blubi_grip(blubi: Blubi) -> float:
	var palm := blubi._bones.global_transform * blubi._bones.get_bone_global_pose(blubi._rest["MiddleProximal_L"].id).origin
	return palm.distance_to(blubi._tablet.global_transform * Vector3(-0.078, -0.012, 0.0))


## Every bone and expression that her code names is in her model, and she wears one thing per stage.
func _check_blubi(blubi: Blubi) -> void:
	var missing: Array[String] = []
	for bone: String in Blubi.BONES.values():
		if not blubi._rest.has(bone):
			missing.append(bone)
	for chain: String in Blubi.LOOSE:
		for i: int in Blubi.LOOSE[chain][0]:
			if not blubi._rest.has("%s_%d" % [chain, i]):
				missing.append("%s_%d" % [chain, i])
	var shapes: Array = ["blink_L", "blink_R", "blink_smile_L", "blink_smile_R"]
	for table: Dictionary in [Blubi.EYES, Blubi.BROWS, Blubi.MOUTHS]:
		for mood: Dictionary in table.values():
			shapes.append_array(mood.keys())
	for mouth in Blubi.SYLLABLES:
		shapes.append_array(mouth.keys())
	for shape: String in shapes:
		if not blubi._shapes.has(shape):
			missing.append(shape)
	check(missing.is_empty(), "her model has all the bones and expressions: %s" % [missing])
	check(blubi._wear.filter(func(thing: Node3D) -> bool: return thing.visible).size() == 1, "she wears what goes with her stage")
