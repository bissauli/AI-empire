extends Node

var _failures: int = 0
var _lines: Array[String] = []


func _ready() -> void:
	call_deferred("_run")


func _assert(cond: bool, label: String) -> void:
	if cond:
		_lines.append("PASS: " + label)
	else:
		_lines.append("FAIL: " + label)
		_failures += 1


func _run() -> void:
	# 1. Load CableLabScene
	var packed := ResourceLoader.load("res://scenes/cable_lab.tscn") as PackedScene
	_assert(packed != null, "Load cable_lab.tscn")
	if packed == null:
		_finish()
		return

	var lab := packed.instantiate() as CableLabScene
	get_tree().root.add_child(lab)
	await get_tree().process_frame
	await get_tree().process_frame

	_assert(lab.controller != null and lab.dispenser != null and lab.graph != null, "CableLabScene wired controller, dispenser, and ConnectionGraph")
	_assert(get_tree().get_nodes_in_group("cl_port_nodes").size() >= 20, "All Cable Lab station CLPortNodes spawned")
	_assert(get_tree().get_nodes_in_group("cl_cable_actors").size() == 4, "4 starter loose cables spawned on workbench")

	var ctrl := lab.controller
	ctrl.save_path = "user://verify_lab_physics.json"

	# 2. True physical length (1u = 1m): 3.0m cable across < 1.0m ports keeps real slack
	var sim_3m := CablePhysicsSim.new()
	sim_3m.initialize(Vector3(0.0, 1.0, 0.0), Vector3(0.6, 1.0, 0.0), 3.0, 0.4)
	for _i in range(30):
		sim_3m.step(0.016, null)
	var path_len := sim_3m.get_current_path_length()
	_assert(path_len >= 2.2, "3.0m CablePhysicsSim preserves real physical slack (path=%.2fm >= 2.2m)" % path_len)

	# 3. Bend radius violation detection
	var sim_bend := CablePhysicsSim.new()
	sim_bend.initialize(Vector3(0.0, 0.5, 0.0), Vector3(0.5, 0.5, 0.0), 0.6, 0.2)
	# Inject a sharp V-kink at index 5
	sim_bend.positions[4] = Vector3(0.10, 0.50, 0.0)
	sim_bend.positions[5] = Vector3(0.11, 0.55, 0.0)
	sim_bend.positions[6] = Vector3(0.12, 0.50, 0.0)
	_assert(sim_bend.is_bend_violated(0.030) == true, "Sharp kink triggers min_bend_radius_m violation")

	var sim_smooth := CablePhysicsSim.new()
	sim_smooth.initialize(Vector3(0.0, 0.5, 0.0), Vector3(0.5, 0.5, 0.0), 0.55, 0.2)
	_assert(sim_smooth.is_bend_violated(0.030) == false, "Smooth arc passes min_bend_radius_m check")

	# 4. Physical Cable Dispenser charges money & spawns CLCableActor
	var start_money := GameState.money
	_assert(lab.dispenser.select_cable_by_id("cable_cat5e_gray_0_5m"), "Dispenser selected 0.5m Cat5e ($5)")
	var spawned_cat5 := lab.dispenser.dispense_selected(lab)
	_assert(spawned_cat5 != null and is_equal_approx(GameState.money, start_money - 5.0), "Dispenser charged $5 and spawned 0.5m Cat5e")

	# 5. Over-stretch automatic unplug when walking past cable length + margin
	var p_sw_eth := ctrl._port_nodes.get("tor_switch:eth_10g") as CLPortNode
	_assert(p_sw_eth != null, "Found tor_switch:eth_10g port")
	ctrl.pick_up_cable(spawned_cat5)
	ctrl.start_cable_routing(p_sw_eth)
	ctrl.cancel_cable_routing()
	_assert(ctrl.ism.current_state == InteractionStateMachine.State.CARRYING and ctrl.carried_cable == spawned_cat5, "Manual cancel leaves cable in hand")
	ctrl.start_cable_routing(p_sw_eth)
	_assert(ctrl.routing_start_port == p_sw_eth, "Started routing 0.5m Cat5e from tor_switch:eth_10g")
	ctrl.global_position = p_sw_eth.global_position + Vector3(0.0, 0.0, 2.2)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_assert(ctrl.routing_start_port == null and ctrl.carried_cable == spawned_cat5, "Over-stretching 0.5m cable (>0.65m) auto-unplugged back to hand")

	# Place carried cable back on bench cleanly
	ctrl.place_cable_on_surface(spawned_cat5, Vector3(1.5, 0.80, -1.3), Vector3.ZERO)
	ctrl.carried_cable = null
	ctrl.ism.force_reset_to_idle()

	# 6. Connect Wall -> Rack PDU -> Server + Switch <-> Server Fiber & Undo/Redo + Save/Load
	var p_wall := ctrl._port_nodes.get("wall:out_1") as CLPortNode
	var p_pdu_in := ctrl._port_nodes.get("rack_pdu:pdu_in") as CLPortNode
	var p_pdu_out := ctrl._port_nodes.get("rack_pdu:pdu_c13_1") as CLPortNode
	var p_srv_c14 := ctrl._port_nodes.get("rack_server:psu_c14") as CLPortNode
	var p_sw_fib := ctrl._port_nodes.get("tor_switch:fiber_0") as CLPortNode
	var p_srv_fib := ctrl._port_nodes.get("rack_server:fiber_0") as CLPortNode

	var cab_wall := CLCableActor.new()
	cab_wall.setup(PartRegistry.get_cable_data("cable_wall_nema_c13_2_0m"))
	lab.add_child(cab_wall)
	_assert(ctrl.connect_ports(p_wall, p_pdu_in, cab_wall).ok, "Connected Wall -> Rack PDU")

	var cab_srv := CLCableActor.new()
	cab_srv.setup(PartRegistry.get_cable_data("cable_iec_c13_c14_1_5m"))
	lab.add_child(cab_srv)
	_assert(ctrl.connect_ports(p_pdu_out, p_srv_c14, cab_srv).ok, "Connected Rack PDU -> 4U Server")
	_assert(lab.graph.get_port("rack_server", "psu_c14").is_energized, "4U Server energized via Rack PDU")

	var cab_fib := CLCableActor.new()
	cab_fib.setup(PartRegistry.get_cable_data("cable_fiber_lc_om4_1_0m"))
	lab.add_child(cab_fib)
	_assert(ctrl.connect_ports(p_sw_fib, p_srv_fib, cab_fib).ok, "Connected 25G OM4 Fiber Switch <-> Server")
	_assert(is_equal_approx(lab.graph.get_port("rack_server", "fiber_0").negotiated_speed_gbps, 25.0), "Fiber link negotiated 25 Gbps and popped dust caps")

	ctrl.undo_last()
	_assert(lab.graph.edges.size() == 2 and not p_srv_fib.is_occupied(), "Undo disconnected Fiber cable & synced visual")
	ctrl.redo_last()
	_assert(lab.graph.edges.size() == 3 and p_srv_fib.is_occupied(), "Redo restored Fiber cable & synced visual")

	_assert(ctrl.save_lab() == OK, "Saved Cable Lab graph")
	lab.graph.disconnect_cable(lab.graph.edges[0].cable_id)
	ctrl._sync_visuals_from_graph()
	_assert(lab.graph.edges.size() == 2, "Disconnected 1 cable before reload")
	_assert(ctrl.load_lab() == true and lab.graph.edges.size() == 3, "Loaded Cable Lab graph restored all 3 cables")

	_assert(not ctrl.history.can_undo(), "Load discards commands for the previous lab state")
	var malformed := lab.graph.to_dict()
	malformed.edges.append(malformed.edges[0])
	_assert(BuildSerializer.save_snapshot(malformed, ctrl.save_path) == OK, "Create conflicting test connections")
	_assert(not ctrl.load_lab() and lab.graph.edges.size() == 3 and p_srv_fib.is_occupied(), "Invalid lab topology leaves graph and visuals intact")
	if FileAccess.file_exists(ctrl.save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ctrl.save_path))

	lab.queue_free()
	_finish()


func _finish() -> void:
	_lines.append("TOTAL FAILURES: %d" % _failures)
	print("\n".join(_lines))
	get_tree().quit(_failures)
