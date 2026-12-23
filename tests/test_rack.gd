extends "res://tests/scene_suite.gd"
## Builds and runs a server rack in the real scene.

const FRONT := Vector3(-1.5, 0.0, 1.9)
const BESIDE := Vector3(-2.0, 0.0, 1.2)


func run_in_tree(p_tree: SceneTree) -> int:
	tree = p_tree
	_clear_saves()
	await _spawn()
	var sim: GameSim = main.sim
	var rack: RackView = main.garage.rack
	sim.money = 100000.0
	sim.circuit_upgraded = true
	sim.buy_rack()
	for id: String in ["prop_net_switch", "server_node_4u_gpu", "accel_verdant_h80", "accel_cinder_m60", "server_node_2u"]:
		sim.buy(id)
	await _frames()
	check(rack.visible, "the rack appears when bought")
	await _use(main.garage.shelf_spots["prop_net_switch"], SHELF, "switch on the shelf")
	await _use(rack.switch_spot, FRONT, "switch bay")
	await _use(main.garage.shelf_spots["server_node_4u_gpu"], SHELF, "4U on the floor")
	await _use(rack.bay_spots[0], FRONT, "server bay 1")
	await _use(rack.bay_spots[0], FRONT, "slide out")
	await _frames(30)
	for card in 2:
		await _use(main.garage.shelf_spots[["accel_verdant_h80", "accel_cinder_m60"][card]], SHELF, "server card %d" % card)
		await _use(rack.card_spots["rack/0/%d" % card], BESIDE, "card slot %d" % card)
	await _use(rack.bay_spots[0], FRONT, "slide in")
	await _use(rack.panel_spots[0], FRONT, "connect")
	await _use(rack.panel_spots[0], FRONT, "turn on")
	await _use(main.garage.shelf_spots["server_node_2u"], SHELF, "2U on the floor")
	await _use(rack.bay_spots[1], FRONT, "server bay 2")
	await _use(rack.panel_spots[1], FRONT, "connect the second")
	await _use(rack.panel_spots[1], FRONT, "turn the second on")
	check(sim.rack.online() == 2, "two servers run, %d do" % sim.rack.online())
	check(sim.earning() == 60.0 + 620.0 + 380.0 + 220.0, "they earn their rent, $%.0f" % sim.earning())
	main.queue_free()
	await _frames()
	_clear_saves()
	return failures
