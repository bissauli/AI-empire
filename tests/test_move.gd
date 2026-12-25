extends "res://tests/scene_suite.gd"
## Plays a whole moving day: the truck, those who carry, the player's box, the ride and the new home in order.

const CREWED: Array[String] = ["engineer", "cleaner", "electrician"]

var view: MovingView
var _worst := {}


func run_in_tree(p_tree: SceneTree) -> int:
	tree = p_tree
	_clear_saves()
	await _spawn()
	Lang.use("en")
	var sim: GameSim = main.sim
	sim.delivery.enabled = true
	sim.moving.enabled = true
	sim.mascot.quiet = true
	Cheats.run("rack", sim)
	Cheats.run("build", sim)
	sim.cooling_unit = true
	for role in CREWED:
		sim.crew.known.append(role)
		sim.crew.hired.append(role)
	for id: String in ["gpu_varro_spark", "cooler_stock", "fan_breeze_120", "ram_tally_4", "ssd_burrow_250", "case_corbel_mid", "psu_hearth_300", "gpu_verdant_v60"]:
		sim.inventory.append(id)
	for i in 5:
		sim.loose.add("box", "cooler_stock", Vector3(-1.0 + 0.5 * i, 0.0, 0.9), 0.0)
	sim.owned_places.append("warehouse")
	sim.changed.emit()
	await _frames(4)
	await _day()
	await _alone()
	_check_carrying()
	main.queue_free()
	await _frames()
	_clear_saves()
	return failures


func _until(done: Callable, seconds: float) -> bool:
	for i in int(seconds * 60.0):
		if done.call():
			return true
		await _frames(1)
	return done.call()


## Runs the simulation faster, a small step at a time so that the view keeps up.
func _skip(done: Callable, seconds: float, times: int = 4) -> bool:
	for i in int(seconds * 60.0 / times):
		if done.call():
			return true
		for k in times:
			main.sim.tick(1.0 / 60.0)
		await _frames(1)
	return done.call()


func _day() -> void:
	var sim: GameSim = main.sim
	check(sim.move_to("warehouse") == "", "the move starts")
	view = main.garage.moving
	main.player.position = Vector3(-1.2, 0.02, 0.3)
	check(await _until(func() -> bool: return view._truck.visible, 6.0), "the truck comes down the street")
	check(view._truck.position.x > MovingView.PARKED.x + 5.0, "from the arch")
	check(await _until(func() -> bool: return sim.moving.stage == "loading", 8.0), "and gets here")
	await _frames(2)
	check(view._truck.position.is_equal_approx(MovingView.PARKED) and view.hiyori != null, "it is parked and Hiyori is out, at %v" % view._truck.position)
	await _frames(60)
	check(view._solid and view._ramp_down >= 1.0, "it is solid, with the ramp down")
	check(main.garage.doorway_open() or main.garage._door_open > 0.5, "the garage door opens")
	check(view._things.size() == sim.moving.loads.size() and view._things.filter(func(thing: Dictionary) -> bool: return not thing.load.cart).all(func(thing: Dictionary) -> bool: return thing.node.visible), "every box is packed beside its thing")
	var tops := {}
	for i in view._things.size():
		var load: Dictionary = view._things[i].load
		if load.kind == "loose":
			var at_pile: Vector3 = view._things[i].node.global_position
			check(view.spots[i].global_position.distance_to(at_pile) < 0.01, "%s is where its box is seen" % load.id)
			check(at_pile.z > 1.8 and at_pile.x < -1.4 and not tops.has(at_pile.snappedf(0.05)), "%s waits in a pile beside the door, at %v" % [load.id, at_pile])
			tops[at_pile.snappedf(0.05)] = true
			for uid: int in load.uids:
				check(not main.garage.loose._shown[uid].node.visible, "what %s holds is not on the floor any more" % load.id)
	check(tops.size() > 0, "there are boxes in the piles")

	# The player's box, with the real aim.
	var index := -1
	for i in range(sim.moving.loads.size() - 1, -1, -1):
		if sim.moving.loads[i].kind == "loose":
			index = i
	var rack := view.spots[0]
	check(rack.describe.call().begins_with("!") or sim.moving.loads[0].gone, "the rack is not for the player")
	var at := view._place(index).origin
	await _use(view.spots[index], Vector3(at.x + 0.2, 0.02, at.z - 1.2), "a packed box")
	await _frames(3)
	check(sim.loose.carried.get("kind", "") == "moving" and main.player.hand.get_child_count() == 1, "it is in the hands")
	check(main._landing.is_empty(), "the floor does not take it")
	main.player.look_toward(Vector3(0.4, 0.0, 0.4))
	await _frames(2)
	main.use_aimed()
	check(sim.loose.carried.get("kind", "") == "moving", "a click on the floor does not lose it")
	check(main.garage.guide_spot("move") == view.truck_spot, "the marker is on the truck")
	await _use(view.truck_spot, Vector3(0.45, 0.02, 3.75), "the opening of the truck")
	check(sim.loose.carried.is_empty() and sim.moving.loads[index].done, "it is in the truck")
	main.player.position = Vector3(2.4, 0.02, 1.2)

	await _watch(14.0, "loading")
	_reload("loading")
	await _skip(func() -> bool: return sim.moving.stage == "ready", 240.0)
	check(sim.moving.stage == "ready", "all of it is loaded")
	await _frames(40)
	check(view._boxes.size() + view._racks.size() + 1 == sim.moving.loads.size(), "the pile has every load: %d and %d of %d" % [view._boxes.size(), view._racks.size(), sim.moving.loads.size()])
	_check_pile()
	_reload("ready")
	await _use(view.truck_spot, Vector3(0.45, 0.02, 3.75), "getting in")
	check(main.card.busy() and not main.player.enabled, "the card covers the ride")
	check(await _until(func() -> bool: return not main.card.busy(), 6.0), "and goes away")
	check(sim.home == "warehouse" and sim.moving.stage == "unloading" and main.garage.moving != view, "in the new home")
	view = main.garage.moving
	check(main.player.enabled and main.player.position.z > 3.3 and view._truck.visible and view._truck.position.is_equal_approx(MovingView.PARKED), "in the street, beside the truck")
	check(not main.garage.bench.visible and view._boxes.size() > 4, "the rooms are empty and the truck is full")

	# One box to its place.
	await _use(view.truck_spot, Vector3(0.45, 0.02, 3.75), "taking a box out")
	index = view._held()
	check(index >= 0, "the player has a box")
	await _frames(3)
	check(view._ghost.visible and main.garage.guide_spot("move") == view.spots[index], "its place is marked")
	at = view._place(index).origin
	var beside := Vector3(clampf(at.x, -1.9, 1.7), 0.02, -0.75 if at.z < -1.0 else at.z + 1.2)
	await _use(view.spots[index], beside, "its place")
	check(sim.moving.loads[index].done and not sim.moving.away(sim.moving.loads[index].id), "it is left there")
	main.player.position = Vector3(2.4, 0.02, 1.2)
	await _watch(12.0, "unloading")
	_reload("unloading")
	await _skip(func() -> bool: return not sim.moving.busy(), 300.0)
	check(not sim.moving.busy(), "the move ends")
	await _frames(70)
	check(main.garage.bench.visible and main.garage.racks[0].visible and main.garage._bed.visible, "everything is seen in its place")
	for i in sim.loose.items.size():
		check(sim.loose.items[i].pos.is_equal_approx(Places.arrival("warehouse", i)) and main.garage.loose._shown[sim.loose.items[i].uid].node.visible, "box %d is in its row" % i)
	check(main.garage.shelf_spots.size() > 4, "the shelf is full again")
	check(view._things.is_empty(), "no moving box is left behind")
	check(await _until(func() -> bool: return not view.in_street(), 30.0), "the truck leaves")
	check(view.hiyori == null and not view._truck.visible and view._carts.is_empty(), "with Hiyori and the trolley")
	for role in CREWED:
		var worker: Worker = main.garage.crew.workers[role]
		check(worker.position.distance_to(worker.home) < 1.0 or not worker.led, "%s goes back to her place" % role)
	print("moving, worst: ", _worst)
	await _hall_ways()


## Those who mind the machines wait in the hall, and walk there and back round the walls.
func _hall_ways() -> void:
	var sim: GameSim = main.sim
	sim.crew.known.assign(["network", "cooler"])
	sim.crew.hired.assign(["network", "cooler"])
	sim.changed.emit()
	await _frames(3)
	sim.fittings.counts["warehouse"] = {"crac": 1}
	sim.fittings.unit("crac", 0, "warehouse").dirt = 0.9
	await _frames(2)
	var ameko: Worker = main.garage.crew.workers["cooler"]
	var stood := ameko.position
	await _frames(30)
	check(sim.crew.job("cooler", sim) == "filter:crac:0", "a filter waits for Ameko: %s" % sim.crew.job("cooler", sim))
	check(ameko.position.distance_to(stood) < 0.02, "she stays where she is with a job that is not shown yet")
	var chatter: Chatter = main.chatter
	for job: String in ["filter:crac:0", "fan"]:
		chatter._queue.clear()
		chatter.speech.hush()
		chatter.speech.line = ""
		sim.happened.emit("fixed", {"role": "cooler", "job": job})
		await _frames(2)
		var said := chatter.speech.line == Lang.t("Ten degrees less. Breathe.") or str(chatter._queue).contains("Ten degrees")
		check(said == (job == "fan"), "ten degrees less only with the fan, not with %s" % job)
	for role: String in ["network", "cooler"]:
		var worker: Worker = main.garage.crew.workers[role]
		check(worker.home == CrewView.HALL_HOMES[role][0], "%s waits in the hall" % role)
		for ends: Array in [[Vector3(0.0, 0, 1.0), worker.home], [worker.home, Vector3(0.0, 0, 1.0)]]:
			var points: Array[Vector3] = [ends[0]]
			points.append_array(CrewView.way(ends[0], ends[1], true))
			points.append(ends[1])
			for i in range(1, points.size()):
				for k in 21:
					var at := points[i - 1].lerp(points[i], k / 20.0)
					check(view._is_free(at), "%s has a free way at %v" % [role, at])


## Looks at everybody for a while, at real speed.
func _watch(seconds: float, label: String) -> void:
	var sim: GameSim = main.sim
	var before := {}
	var aside := {}
	var solids := main.get_world_3d().direct_space_state as PhysicsDirectSpaceState3D
	var shape := PhysicsShapeQueryParameters3D.new()
	var body := CylinderShape3D.new()
	body.radius = 0.12
	body.height = 0.8
	shape.shape = body
	shape.collision_mask = 1
	for i in int(seconds * 60.0):
		await _frames(1)
		for who: String in sim.moving.helpers:
			var worker: Worker = view._host(who)
			if worker == null or not worker.led:
				before.erase(who)
				continue
			var helper: Dictionary = sim.moving.helpers[who]
			_note(label + " off", Worker._flat(worker.position - helper.at).length())
			if before.has(who):
				var step: Vector3 = worker.position - before[who]
				if step.length() > 0.008:
					var ahead := (-worker.global_basis.z).dot(step.normalized())
					aside[who] = int(aside.get(who, 0)) + 1 if ahead < 0.5 else 0
					_note(label + " sideways", aside[who]) # Frames in a row: she turns as she starts.
			before[who] = worker.position
			if worker.figure()._since > 0.6 and (helper.loaded or worker.pushing):
				_note(label + " hands", worker.grip_error())
			shape.transform = Transform3D(Basis.IDENTITY, worker.position + Vector3(0, 0.9, 0))
			for hit in solids.intersect_shape(shape, 4):
				if not hit.collider is CharacterBody3D and hit.collider != main.garage._door_block.get_parent():
					check(false, "%s, %s walks through something at %v (%v)" % [label, who, worker.position, hit.collider.global_position])
			for other: String in sim.moving.helpers:
				var next: Worker = view._host(other)
				if other != who and next != null and next.led:
					if worker.position.distance_to(next.position) < 0.38 and who < other and i % 6 == 0:
						print("NEAR ", label, " ", i, " ", who, other, " ", worker.position, next.position, helper.at, sim.moving.helpers[other].at, " ", helper.busy, sim.moving.helpers[other].busy)
					_note(label + " near", 1.0 / maxf(0.01, worker.position.distance_to(next.position)))
	check(_worst.get(label + " off", 9.0) < 0.65, "%s: they are where the simulation says: %s" % [label, _worst])
	check(_worst.get(label + " sideways", 9.0) < 4.0, "%s: they walk ahead: %s" % [label, _worst])
	check(_worst.get(label + " hands", 9.0) < 0.02, "%s: they hold what they carry: %s" % [label, _worst])


func _note(key: String, value: float) -> void:
	_worst[key] = maxf(_worst.get(key, 0.0), value)


## Nothing of the pile goes through the truck, nor two boxes through each other.
func _check_pile() -> void:
	var room := AABB(Vector3(-1.09, 0.54, -0.985), Vector3(3.72, 2.25, 1.97))
	var seen: Array[AABB] = []
	for i in view._things.size():
		var node: Node3D = view._things[i].node
		if not node.visible:
			continue
		var box := Transform3D(Basis.IDENTITY, -view._truck.position) * (node.global_transform * Build3D.bounds(node))
		check(room.encloses(box), "%s is inside the truck: %s" % [view._things[i].load.id, box])
		for other in seen:
			check(not box.grow(-0.02).intersects(other), "%s has a place of its own" % view._things[i].load.id)
		seen.append(box)


## The same game loaded from its save in this stage shows the same.
func _reload(label: String) -> void:
	var sim: GameSim = main.sim
	var copy := GameSim.from_dict(JSON.parse_string(JSON.stringify(sim.to_dict())))
	check(copy != null and copy.moving.stage == sim.moving.stage, label + ": it is saved")
	if copy == null:
		return
	copy.moving.enabled = true
	var garage := Garage.new()
	garage.visible = false
	garage.process_mode = Node.PROCESS_MODE_DISABLED
	garage.position.y = 60.0
	main.add_child(garage)
	garage.setup(copy)
	garage.refresh()
	var other := MovingView.new()
	garage.moving = other
	garage.add_child(other)
	other.setup(garage)
	var inside := copy.moving.loads.filter(func(load: Dictionary) -> bool: return load.done == (copy.moving.stage != "unloading")).size()
	var seen := other._things.filter(func(thing: Dictionary) -> bool: return thing.where == "truck").size()
	check(seen == inside and other._state == MovingView.HERE and other.hiyori != null, "%s: loaded again, %d of %d are in the truck" % [label, seen, inside])
	garage.queue_free()


## Back to the garage with Hiyori alone, in a hurry.
func _alone() -> void:
	var sim: GameSim = main.sim
	sim.crew.hired.clear()
	sim.changed.emit()
	check(sim.move_to("garage") == "", "the way back starts")
	await _frames(3)
	check(sim.moving.hurry(sim) == "" and sim.moving.stage == "loading", "the truck can be hurried")
	await _frames(6)
	check(view._truck.position.is_equal_approx(MovingView.PARKED) and view.hiyori != null, "it is there at once")
	await _use(view.hiyori.spot, view.hiyori.position + Vector3(-1.3, 0.02, 0.0), "Hiyori")
	check(sim.moving.stage == "ready", "asked to hurry, she loads everything")
	await _frames(40)
	check(sim.moving.hurry(sim) == "", "and leaves")
	await _frames(2)
	check(main.card.busy() and sim.home == "garage", "the card covers it")
	check(await _until(func() -> bool: return not main.card.busy(), 6.0), "the ride ends")
	view = main.garage.moving
	check(sim.moving.hurry(sim) == "" and not sim.moving.busy(), "all in its place at once")
	await _frames(60)
	check(main.garage.bench.visible and main.garage.racks[0].visible and view._things.is_empty(), "back in the garage in order")
	check(not sim.plugged, "alone, the cable is the player's")


## The same rules as in the crew suite, with something in the hands.
func _check_carrying() -> void:
	for entry: Array in [["courier", "push"], ["courier", "carry"], ["engineer", "carry"], ["cleaner", "carry"]]:
		var role: String = entry[0]
		var figure := Figure.new()
		main.add_child(figure)
		figure.setup(role)
		figure.set_process(false)
		figure.task = entry[1]
		figure.cargo = MovingView.BOX
		figure.pace = Moving.SPEED
		var size := float(Figure.HEIGHT[role])
		var before := Vector3.ZERO
		var slip := 0.0
		var ahead := 0.0
		var standing := 0.0
		for i in 180:
			figure._process(1.0 / 60.0)
			var foot := figure._skeleton.get_bone_global_pose(figure._rest["Foot_R"][0]).origin * size
			var knee := figure._skeleton.get_bone_global_pose(figure._rest["LowerLeg_R"][0]).origin * size
			var hip := figure._skeleton.get_bone_global_pose(figure._rest["UpperLeg_R"][0]).origin * size
			var part := fposmod(figure._stride / TAU, 1.0)
			if i > 60:
				var going := (foot.z - before.z) * 60.0
				var fold := (knee - hip).angle_to(foot - knee)
				if part > 0.15 and part < 0.36:
					slip = maxf(slip, absf(going - Moving.SPEED))
				if going < 0.0:
					ahead = maxf(ahead, fold)
				elif part < 0.36:
					standing = maxf(standing, fold)
				check(knee.z < lerpf(hip.z, foot.z, 0.5) + 0.01, "%s bends her knee forwards (%s)" % entry)
			before = foot
		check(slip < 0.05 and ahead > standing + 0.15, "%s walks forwards with her load (%s): slips %.3f m/s, folds %.2f and %.2f" % [role, entry[1], slip, ahead, standing])
		figure.free()
