extends "res://tests/scene_suite.gd"
## The warehouse and the street in the real scene: walking in both, their limits, several racks, and what is bolted to the hall.

const AISLE := -10.0


func run_in_tree(p_tree: SceneTree) -> int:
	tree = p_tree
	_clear_saves()
	await _spawn()
	main.sim.events.enabled = false
	await _limits_of_the_street()
	await _the_hall()
	await _two_racks()
	await _fittings()
	await _power_and_cold()
	await _back_in_the_garage()
	await _moving_day()
	main.queue_free()
	await _frames()
	_clear_saves()
	return failures


## Walks straight ahead from `at` for some frames.
func _walk(at: Vector3, towards: Vector3, frames: int) -> Vector3:
	main.player.position = at + Vector3(0, 0.02, 0)
	main.player.velocity = Vector3.ZERO
	main.player.look_toward(Vector3(towards.x, Player.EYE, towards.z))
	return await _go_on(frames)


func _go_on(frames: int) -> Vector3:
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _frames(frames)
	Input.action_release("move_forward")
	Input.action_release("sprint")
	await _frames(15)
	return main.player.position


func _limits_of_the_street() -> void:
	var front := Loose.FRONT.grow(0.05)
	for walk: Array in [
		["the east end", Vector3(5, 0, 6.3), Vector3(20, 0, 6.3)], ["the east pavement", Vector3(5, 0, 8.6), Vector3(20, 0, 8.6)], ["the east door side", Vector3(6.5, 0, 4.2), Vector3(20, 0, 4.0)],
		["the west end", Vector3(-31, 0, 6.3), Vector3(-50, 0, 6.3)], ["the west pavement", Vector3(-31, 0, 4.3), Vector3(-50, 0, 3.9)],
		["the south side", Vector3(-9, 0, 7), Vector3(-9, 0, 20)], ["where the side street was", Vector3(3.2, 0, 7), Vector3(3.2, 0, 20)],
		["the alley by the garage", Vector3(-5.6, 0, 5), Vector3(-5.6, 0, -9)], ["the other alley", Vector3(-15.5, 0, 5), Vector3(-15.5, 0, -9)], ["past the garage", Vector3(5.5, 0, 5), Vector3(5.5, 0, -9)],
		["the workshop's shut door", Vector3(-11, 0, 5), Vector3(-11, 0, -9)], ["the warehouse's shut door", Vector3(-20, 0, 5), Vector3(-20, 0, -9)],
	]:
		var at: Vector3 = await _walk(walk[1], walk[2], 70)
		check(front.has_point(Vector3(at.x, 1.0, at.z)), "%s is shut, at %v" % [walk[0], at])


	var gates: Array[Node3D] = main.garage._gates
	var truck := Node3D.new()
	main.garage.add_child(truck)
	truck.position = Vector3(6.0, 0.0, 6.3)
	main.garage.traffic.append(truck)
	await _frames(60)
	check(gates.filter(func(gate: Node3D) -> bool: return gate.rotation.x < -1.2).size() == 2, "both arms of the near end go up for what drives by, and only those")
	check((gates[0].basis * Vector3.BACK).y > 0.9, "up, not into the road")
	truck.free()
	await _frames(60)
	check(gates.all(func(gate: Node3D) -> bool: return is_zero_approx(gate.rotation.x)), "and come down afterwards")


func _the_hall() -> void:
	var sim: GameSim = main.sim
	sim.money = 200000.0
	check(sim.buy_place("warehouse") == "", "the warehouse is bought")
	await _frames(20)
	check(sim.home == "warehouse" and main.garage.halls.size() == 1, "and one lives in it")
	var at: Vector3 = await _walk(Vector3(-2.0, 0, 1.7), Vector3(-9.3, 0, 1.7), 100)
	check(at.x < -5.0, "one walks out of the work zone, at %v" % at)
	at = await _walk(Vector3(-9.3, 0, 1.5), Vector3(-9.3, 0, -10), 160)
	check(at.z < -8.0 and Places.is_inside("warehouse", at), "and down to the racks, at %v" % at)
	at = await _walk(Vector3(-9.0, 0, AISLE), Vector3(0, 0, AISLE), 140)
	check(at.x > -2.0, "and along the cold aisle, at %v" % at)
	for walk: Array in [
		[Vector3(-9.4, 0, -14), Vector3(-9.4, 0, -40)], [Vector3(-9.3, 0, -9), Vector3(-40, 0, -9)], [Vector3(0, 0, -9), Vector3(40, 0, -9)], [Vector3(-9, 0, 1), Vector3(-9, 0, 20)],
		[Vector3(-1.5, 0, -5), Vector3(-1.5, 0, 9)], [Vector3(-5, 0, -1), Vector3(9, 0, -1)], [Vector3(0, 0, 1.5), Vector3(0, 0, 20)], [Vector3(-2, 0, -1), Vector3(-9, 0, -1)],
	]:
		at = await _walk(walk[0], walk[1], 100)
		check(Places.is_inside("warehouse", Vector3(at.x, 0.1, at.z)), "the walls hold from %v, at %v" % [walk[0], at])
		check(not (at.z < 3.1 and walk[0] == Vector3(-1.5, 0, -5) and at.z > -3.1), "no way through the back partition")
	# Blubi comes along without ending in a wall.
	sim.set_task("follow")
	main.player.position = Vector3(-6, 0.02, -8)
	main.player.position.z = -6.5
	var clipped := 0
	for i in 200:
		await _frames(1)
		var her: Vector3 = main.blubi.global_position
		if her.y < 2.6 and (absf(her.x + 3.6) < 0.1 and her.z < 0.45 and her.z > -3.2 or absf(her.z + 3.1) < 0.1 and her.x > -3.6):
			clipped += 1
	check(clipped == 0, "Blubi goes over the partitions, not through them (%d frames in one)" % clipped)
	check(main.blubi.global_position.distance_to(main.player.camera.global_position) < 2.5, "and catches up, at %v" % main.blubi.global_position)


func _two_racks() -> void:
	var sim: GameSim = main.sim
	check(sim.buy_rack() == "" and sim.buy_rack() == "", "two racks are bought")
	for id: String in ["prop_net_switch", "server_node_2u", "server_node_4u_gpu", "accel_cinder_m60"]:
		sim.buy(id)
	await _frames(3)
	check(main.garage.racks.size() == 2 and main.garage.racks[1].visible, "both are shown")
	var rack: RackView = main.garage.rack_node(1)
	check(rack.transform.origin.is_equal_approx(Places.rack_at("warehouse", 1).origin), "the second one beside the first")
	check(main.garage.guide_spot("bay:5") == rack.bay_spots[1] and main.garage.guide_spot("panel:4") == rack.panel_spots[0] and main.garage.guide_spot("slot:rack/switch1") == rack.switch_spot, "the marker finds them")
	var front := Vector3(rack.position.x, 0.0, AISLE + 0.2)
	await _use(main.garage.shelf_spots["prop_net_switch"], SHELF, "switch on the shelf")
	await _use(rack.switch_spot, front, "switch bay of rack 2")
	await _use(main.garage.shelf_spots["server_node_4u_gpu"], SHELF, "4U on the floor")
	await _use(rack.bay_spots[0], front, "server bay 1 of rack 2")
	await _use(rack.bay_spots[0], front, "slide out")
	await _frames(30)
	await _use(main.garage.shelf_spots["accel_cinder_m60"], SHELF, "server card")
	await _use(rack.card_spots["rack/4/0"], front + Vector3(-0.4, 0, 0.3), "card slot 1 of rack 2")
	await _use(rack.bay_spots[0], front, "slide in")
	await _use(rack.panel_spots[0], front, "connect")
	await _use(rack.panel_spots[0], front, "turn on")
	check(sim.rack.online_in(1) == 1 and sim.rack.online_in(0) == 0, "a server of the second rack runs")


func _fittings() -> void:
	var sim: GameSim = main.sim
	var hall: HallView = main.garage.halls[0]
	for id: String in Fittings.LIST:
		check(sim.buy_fitting(id) == "", "%s is bought" % id)
		check(sim.fittings.count(id, sim) == 1, "%s is there" % id)
	await _frames(60)
	# fitting -> where one stands to look at it.
	var stands := {"wall_ac": Vector3(1.6, 0, -9.0), "crac": Vector3(-7.4, 0, -16.6), "battery": Vector3(-10.0, 0, -15.6), "generator": Vector3(1.0, 0, -14.8), "aisle": Vector3(-5.4, 0, AISLE)}
	for id: String in stands:
		check(hall.shown[id].size() == 1 and hall.shown[id][0].is_visible_in_tree(), "%s is shown" % id)
		var spot: Hotspot = hall.spots[id][0]
		main.player.position = stands[id] + Vector3(0, 0.02, 0)
		main.player.velocity = Vector3.ZERO
		main.player.look_toward((spot.get_child(0) as Node3D).global_position + (Vector3(0.7, 0, 0) if id == "aisle" else Vector3.ZERO))
		await _frames(3)
		check(main.player.aimed() == spot, "%s says what it does" % id)
		check(str(spot.describe.call()).begins_with("!"), "%s only informs" % id)
	var at: Vector3 = await _walk(Vector3(-7.4, 0, -15.5), Vector3(-7.4, 0, -30), 70)
	check(at.z > -18.1, "the cooler is solid, at %v" % at)
	at = await _walk(Vector3(-9.0, 0, AISLE), Vector3(0, 0, AISLE), 140)
	check(at.x > -2.0, "one walks through the strips of the aisle, at %v" % at)
	sim._trip()
	await _frames(3)
	await _use(main.garage.breaker_spot, Vector3(1.75, 0, -1.4), "breaker of the warehouse")
	check(not sim.tripped, "the power is back")


## Connecting, switching, cleaning and losing the current, with the hotspots a player uses.
func _power_and_cold() -> void:
	var sim: GameSim = main.sim
	var garage: Garage = main.garage
	var hall: HallView = garage.halls[0]
	# fitting -> where one stands to reach its box.
	var stands := {"wall_ac": Vector3(1.6, 0, -9.2), "crac": Vector3(-5.9, 0, -16.8), "battery": Vector3(-10.4, 0, -14.4), "generator": Vector3(-0.6, 0, -14.8)}
	sim.power.suit("warehouse", sim)
	for id: String in stands:
		var view: FittingView = hall.units[id][0]
		var spot := hall.box_spot(id, 0)
		check(not view.unit().plugged and not view.running and view.plug.global_position.y < 0.1, "%s arrives with its plug on the floor, at %v" % [id, view.plug.global_position])
		check(garage.guide_spot("fitting:%s:0" % id) == spot, "the marker finds the box of %s" % id)
		check(absf(spot.global_position.y - 1.3) < 0.1, "which is within reach")
		await _use(spot, stands[id], "connect " + id)
		await _frames(50)
		check(view.unit().plugged and view.plug.position.is_equal_approx(view.box.position + FittingView.MOUTH), "%s is in its socket" % id)
		for point in view._cable.path:
			check(view.to_global(point).y > 0.0, "the cable of %s does not go into the floor" % id)
		if id in Fittings.COOLERS:
			check(not view.running and not view._air[0].emitting, "%s waits for its switch" % id)
			await _use(spot, stands[id], "switch on " + id)
			await _frames(30)
			check(view.running and view._air[0].emitting and view._handle.rotation.z < -1.5, "%s runs" % id)
			await _use(spot, stands[id], "switch off " + id)
			check(not view.unit().on and not view.running, "%s stops" % id)
			await _use(spot, stands[id], "and on again")
		else:
			check(str(spot.describe.call()).begins_with("!"), "%s has no switch" % id)
	var cooler: FittingView = hall.units.crac[0]
	var turned := cooler._rotors[0].rotation
	main.player.position = Vector3(-7.4, 0.02, -16.2)
	await _frames(5)
	check(not cooler._rotors[0].rotation.is_equal_approx(turned), "its fans turn")

	for at: Array in [["crac", Vector3(-7.4, 0, -16.6)], ["wall_ac", Vector3(1.6, 0, -9.0)]]:
		var view: FittingView = hall.units[at[0]][0]
		view.unit().dirt = 0.8
		view.refresh()
		check(view._patches[0].visible and view._grime.albedo_color.a > 0.5, "the dust of %s shows" % at[0])
		await _use(view.spot, at[1], "clean the filter of " + at[0], true)
		check(view.unit().dirt < 0.01 and str(view.spot.describe.call()).begins_with("!"), "and it is clean")
		view.refresh()
		check(not view._patches[0].visible, "and looks clean")

	# The cooling's own breaker.
	check(not garage.lamps.alarm, "no beacon turns")
	sim.power.out.append("cooling")
	sim.changed.emit()
	await _frames(30)
	turned = cooler._rotors[0].rotation
	await _frames(5)
	check(not cooler.running and cooler._rotors[0].rotation.is_equal_approx(turned), "without its circuit the fans stop")
	check(_glows(cooler.box, "LampOff") and not _glows(cooler.box, "LampOn"), "the red lamp of its box is on")
	check(garage.lamps.alarm and garage.lamps._beams.all(func(beam: SpotLight3D) -> bool: return beam.visible) and garage.lamps.beacons.size() == 2, "both beacons turn")
	check(garage.lamps.groups.hall.level == 1.0 and garage.lamps.groups.zone.level == 1.0, "and there is light")
	var asked := [0]
	var count := func() -> void: asked[0] += 1
	garage.panel_asked.connect(count)
	await _use(garage.switchboard_spot, Vector3(1.0, 0, -5.4), "grey switchboard", true)
	await _use(garage.breaker_spot, Vector3(1.75, 0, -1.4), "breaker with nothing to reset")
	garage.panel_asked.disconnect(count)
	check(asked[0] == 2, "both open the panel")
	if main.get("panel") != null and main.panel.visible:
		main.panel.close()
	sim.power.out = ["room"] as Array[String]
	await _frames(60)
	check(garage.lamps.groups.zone.level == 0.0 and garage.lamps.groups.hall.level == 1.0, "without the room's circuit only the work zone is dark")
	sim.power.out.clear()
	await _frames(60)
	check(garage.lamps.groups.zone.level == 1.0 and not garage.lamps.alarm, "and the light comes back")

	# Blackouts.
	var generator: FittingView = hall.units.generator[0]
	generator.unit().plugged = false
	_blackout(sim)
	await _frames(60)
	check(garage.lamps.groups.zone.level == 0.0 and garage.lamps.groups.hall.level == 0.0 and not cooler.running, "a blackout leaves it all dark")
	check(not _glows(cooler.box, "LampOff"), "even the lamps of the boxes")
	sim.fittings.blackout_ends(sim)
	generator.unit().plugged = true
	_blackout(sim)
	await _frames(60)
	check(garage.lamps.groups.hall.level == 0.0 and not generator._smoke.emitting, "with a generator too, at first")
	sim.fittings._started = Fittings.GENERATOR_STARTS
	await _frames(60)
	check(garage.lamps.groups.hall.level == 1.0 and generator._smoke.emitting and cooler.running, "until it starts")
	sim.events.id = ""
	sim.events.active = false
	sim.fittings.blackout_ends(sim)
	await _frames(30)
	check(not generator._smoke.emitting and generator.model.position == Vector3.ZERO, "and it rests afterwards")

	# A whole rack.
	var rack: RackView = garage.rack_node(1)
	var front := Vector3(rack.position.x, 0.0, AISLE + 0.2)
	if sim.rack.online_in(1) == 0:
		await _use(rack.whole_spot, front, "whole rack on", true)
	check(sim.rack.online_in(1) == 1, "the whole rack is on")
	await _use(rack.whole_spot, front, "whole rack off", true)
	check(sim.rack.online_in(1) == 0, "and off")
	await _use(rack.whole_spot, front, "whole rack on again", true)
	check(sim.rack.online_in(1) == 1, "and on")
	hall._write()
	check(hall.board.visible and hall._lines.servers.text == Lang.t("Servers on: %d of %d", [1, 1]), "the board counts it: %s" % hall._lines.servers.text)


func _blackout(sim: GameSim) -> void:
	sim.events.id = "blackout"
	sim.events.active = true
	sim.events.left = 1000.0
	sim.fittings.blackout_begins(sim)


func _glows(box: Node3D, lamp: String) -> bool:
	return (box.find_child(lamp, true, false) as MeshInstance3D).get_surface_override_material(0) == Garage._surface("glow")


func _back_in_the_garage() -> void:
	var sim: GameSim = main.sim
	check(sim.move_to("garage") == "", "back to the garage")
	await _frames(20)
	check(main.garage.racks.size() == 2 and main.garage.rack.transform.origin.is_equal_approx(Places.RACK_AT), "one rack stands in the garage")
	var far: RackView = main.garage.rack_node(1)
	check(far.position.x < -20.0 and far.bay_spots[0].describe.call() == "", "the other one stayed in the warehouse, at %v" % far.position)
	main.sim.door_open = true
	var at: Vector3 = await _walk(Vector3(-20, 0, 5.2), Vector3(-20, 0, 0), 60)
	check(at.z < 2.0, "one walks into the warehouse from the street, at %v" % at)
	at = await _walk(Vector3(-22, 0, 1.7), Vector3(-29.3, 0, 1.7), 100)
	check(at.x < -25.0, "and into its hall, at %v" % at)
	await _frames(400)
	check(main.blubi.global_position.distance_to(main.player.camera.global_position) < 3.0, "Blubi finds the way there, at %v" % main.blubi.global_position)
	check(sim.move_to("warehouse") == "", "and moving in again")
	await _frames(20)
	check(main.garage.racks[1].position.is_equal_approx(Places.rack_at("warehouse", 1).origin) and main.garage.racks[1].visible, "both racks are there")
	check(main.garage.halls[0].shown.generator.size() == 1, "and what was bolted to it")


## What is in the truck is not in its place, and comes back to it.
func _moving_day() -> void:
	var sim: GameSim = main.sim
	sim.moving.enabled = true
	check(sim.move_to("garage") == "", "the truck is called")
	sim.moving.hurry(sim)
	sim.moving.hurry(sim)
	await _frames(5)
	var garage: Garage = main.garage
	check(sim.moving.stage == "ready", "everything is in the truck")
	check(not garage.rack.visible and garage.racks[1].visible, "the rack that goes is gone, and the one that has no room there stays")
	check(not garage._bed.visible and garage.halls[0].shown.crac[0].visible, "the bed is gone, and what is bolted stays")
	check(garage.shelf_spots.is_empty(), "the shelf is empty")
	check(garage._door_goal() == 1.0, "the door is open")
	sim.moving.hurry(sim)
	await _frames(20)
	check(sim.home == "garage" and not main.garage.rack.visible, "in the garage it is still to be unloaded")
	sim.moving.hurry(sim)
	for i in 600: # What was in somebody's arms still has to be put down.
		await _frames(1)
		if main.garage.rack.visible and main.garage._bed.visible:
			break
	check(main.garage.rack.visible and main.garage._bed.visible and not main.garage.shelf_spots.is_empty(), "and then all of it is in its place")
	sim.moving.enabled = false
