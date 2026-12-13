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
	# 1. PartRegistry auto-discovers Block C starter catalog
	var ports := PartRegistry.get_all_ports()
	var conns := PartRegistry.get_all_connectors()
	var cables := PartRegistry.get_all_cables()
	_assert(ports.size() == 21, "PartRegistry discovered 21 PortData resources (got %d)" % ports.size())
	_assert(conns.size() == 18, "PartRegistry discovered 18 ConnectorData resources (got %d)" % conns.size())
	_assert(cables.size() == 16, "PartRegistry discovered 16 CableData resources (got %d)" % cables.size())

	# 2. Zero-code extensibility: add a temporary CableData .tres and reload
	var temp_cab_path := "res://resources/cables_v2/cables/_temp_cat6_purple_2m.tres"
	var temp_cab := CableData.new()
	temp_cab.id = "_temp_cat6_purple_2m"
	temp_cab.display_name = "Cat6 Purple Patch (2.0m)"
	temp_cab.family = PortData.Family.NETWORK_COPPER
	temp_cab.connector_a = PartRegistry.get_connector_data("conn_rj45")
	temp_cab.connector_b = PartRegistry.get_connector_data("conn_rj45")
	temp_cab.length_m = 2.0
	temp_cab.max_speed_gbps = 10.0
	_assert(ResourceSaver.save(temp_cab, temp_cab_path) == OK, "Saved temporary .tres CableData")
	PartRegistry.reload_cable_catalog()
	var reloaded_cab := PartRegistry.get_cable_data("_temp_cat6_purple_2m")
	_assert(reloaded_cab != null and is_equal_approx(reloaded_cab.length_m, 2.0), "PartRegistry discovered new CableData .tres with zero code changes")
	if FileAccess.file_exists(temp_cab_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temp_cab_path))
	PartRegistry.reload_cable_catalog()

	# 3. Build a ConnectionGraph with Wall, Rack PDU, Server, and 10G Switch
	var g := ConnectionGraph.new()
	g.register_port("wall", "out_1", PartRegistry.get_port_data("port_wall_nema_5_15"))
	g.register_port("rack", "pdu_in", PartRegistry.get_port_data("port_iec_c14_inlet"))
	g.register_port("rack", "pdu_out_1", PartRegistry.get_port_data("port_iec_c13_outlet"))
	g.register_port("rack", "pdu_c19", PartRegistry.get_port_data("port_iec_c19_outlet"))
	g.register_port("srv", "psu_in", PartRegistry.get_port_data("port_iec_c14_inlet"))
	g.register_port("srv", "nic_10g", PartRegistry.get_port_data("port_rj45_10g"))
	g.register_port("srv", "sfp_0", PartRegistry.get_port_data("port_sfp_plus_cage"))
	g.register_port("srv", "fiber_0", PartRegistry.get_port_data("port_lc_duplex_om4"))
	g.register_port("sw", "eth_1", PartRegistry.get_port_data("port_rj45_10g"))
	g.register_port("sw", "eth_1g", PartRegistry.get_port_data("port_rj45_1g"))
	g.register_port("sw", "sfp_1", PartRegistry.get_port_data("port_sfp_plus_cage"))
	g.register_port("sw", "fiber_1", PartRegistry.get_port_data("port_lc_duplex_om4"))

	_assert(g.get_port("srv", "fiber_0").dust_cap_on == true, "LC fiber port starts with dust cap ON")

	# 4. Negative rejections with clear English reasons
	var cat5e := PartRegistry.get_cable_data("cable_cat5e_gray_0_5m")
	var cat6 := PartRegistry.get_cable_data("cable_cat6_blue_1_0m")
	var wall_cord := PartRegistry.get_cable_data("cable_wall_nema_c13_2_0m")
	var pwr_cord := PartRegistry.get_cable_data("cable_iec_c13_c14_1_5m")
	var fiber_om4 := PartRegistry.get_cable_data("cable_fiber_lc_om4_1_0m")
	var dac_sfp := PartRegistry.get_cable_data("cable_dac_sfp_plus_1_0m")

	var bad_fiber: Dictionary = g.validate_connection(cat5e, "srv", "fiber_0", "sw", "fiber_1", 0.4)
	_assert(not (bad_fiber["result"] as CompatibilityResult).ok and (bad_fiber["result"] as CompatibilityResult).reason.contains("Optical Fiber"), "Cat5e rejected from LC fiber port with clear reason")

	var bad_c19: Dictionary = g.validate_connection(pwr_cord, "rack", "pdu_c19", "srv", "psu_in", 0.8)
	_assert(not (bad_c19["result"] as CompatibilityResult).ok, "IEC C13-C14 rejected from C19 outlet")

	var bad_short: Dictionary = g.validate_connection(cat5e, "srv", "nic_10g", "sw", "eth_1", 1.4)
	_assert(not (bad_short["result"] as CompatibilityResult).ok and (bad_short["result"] as CompatibilityResult).reason.contains("too short"), "0.5m Cat5e rejected over 1.4m distance")

	var bad_sink: Dictionary = g.validate_connection(pwr_cord, "rack", "pdu_in", "srv", "psu_in", 0.8)
	_assert(not (bad_sink["result"] as CompatibilityResult).ok, "Two power SINK ports rejected")

	# 5. Positive connections: flipped auto-match, power propagation, speed negotiation, dust-cap removal
	var e_wall := ConnectionGraph.CableEdge.create("c_wall", wall_cord.id, "wall", "out_1", "rack", "pdu_in")
	_assert(g.connect_cable(e_wall, wall_cord, 1.5).ok, "Wall -> Rack NEMA-C13 connected")

	# Test flipped orientation (passing rack->pdu_out_1 [C13] first and srv->psu_in [C14] second)
	var e_srv_pwr := ConnectionGraph.CableEdge.create("c_srv_pwr", pwr_cord.id, "rack", "pdu_out_1", "srv", "psu_in")
	var srv_pwr_res := g.connect_cable(e_srv_pwr, pwr_cord, 0.9)
	_assert(srv_pwr_res.ok and e_srv_pwr.flipped == true, "Flipped cable orientation auto-matched cleanly")
	_assert(g.get_port("srv", "psu_in").is_energized == true, "Power propagated Wall -> Rack PDU -> Server")

	# Cat5e caps 10G ports to 1.0 Gbps
	var e_cat5 := ConnectionGraph.CableEdge.create("c_cat5", cat5e.id, "srv", "nic_10g", "sw", "eth_1")
	_assert(g.connect_cable(e_cat5, cat5e, 0.4).ok, "Cat5e connected between 10G ports")
	_assert(is_equal_approx(g.get_port("srv", "nic_10g").negotiated_speed_gbps, 1.0) and g.get_port("srv", "nic_10g").link_state == "up", "Cat5e caps negotiated speed to 1.0 Gbps")

	# Upgrade to Cat6 -> 10.0 Gbps
	g.disconnect_cable("c_cat5")
	var e_cat6 := ConnectionGraph.CableEdge.create("c_cat6", cat6.id, "srv", "nic_10g", "sw", "eth_1")
	_assert(g.connect_cable(e_cat6, cat6, 0.4).ok, "Cat6 connected between 10G ports")
	_assert(is_equal_approx(g.get_port("srv", "nic_10g").negotiated_speed_gbps, 10.0), "Cat6 negotiates 10.0 Gbps")

	# Fiber OM4 (auto-pops dust cap + 25G) & DAC SFP+ (10G)
	var e_fib := ConnectionGraph.CableEdge.create("c_fib", fiber_om4.id, "srv", "fiber_0", "sw", "fiber_1")
	_assert(g.connect_cable(e_fib, fiber_om4, 0.7).ok, "OM4 LC-LC fiber connected")
	_assert(g.get_port("srv", "fiber_0").dust_cap_on == false and is_equal_approx(g.get_port("srv", "fiber_0").negotiated_speed_gbps, 25.0), "Fiber popped dust cap and negotiated 25.0 Gbps")

	var e_dac := ConnectionGraph.CableEdge.create("c_dac", dac_sfp.id, "srv", "sfp_0", "sw", "sfp_1")
	_assert(g.connect_cable(e_dac, dac_sfp, 0.6).ok and is_equal_approx(g.get_port("srv", "sfp_0").negotiated_speed_gbps, 10.0), "SFP+ DAC connected and negotiated 10.0 Gbps")

	# 6. Fiber polarity mismatch test
	var bad_pol_cab := fiber_om4.duplicate() as CableData
	bad_pol_cab.id = "_temp_ba_fiber"
	bad_pol_cab.fiber_polarity = "BA"
	PartRegistry._cables_by_id["_temp_ba_fiber"] = bad_pol_cab
	g.disconnect_cable("c_fib")
	var e_bad_pol := ConnectionGraph.CableEdge.create("c_fib_ba", "_temp_ba_fiber", "srv", "fiber_0", "sw", "fiber_1")
	_assert(g.connect_cable(e_bad_pol, bad_pol_cab, 0.7).ok and g.get_port("srv", "fiber_0").link_state == "polarity_err", "Mismatched fiber polarity sets link_state == 'polarity_err'")
	PartRegistry._cables_by_id.erase("_temp_ba_fiber")
	g.disconnect_cable("c_fib_ba")
	g.connect_cable(e_fib, fiber_om4, 0.7)

	# 7. CommandHistory Undo / Redo for Graph Cables
	var hist := CommandHistory.new()
	var cmd_unplug := BuildCommands.UnplugContainerGraphCablesCommand.new(g, "srv")
	_assert(hist.execute_command(cmd_unplug).ok, "Executed UnplugContainerGraphCablesCommand on srv")
	_assert(g.get_edges_for_container("srv").is_empty() and g.get_port("srv", "psu_in").is_energized == false, "All srv cables unplugged and srv de-energized")
	_assert(hist.undo(), "Undo UnplugContainerGraphCablesCommand")
	_assert(g.get_edges_for_container("srv").size() == 4 and g.get_port("srv", "psu_in").is_energized == true, "Undo restored all 4 srv cables and re-energized srv")
	_assert(hist.redo(), "Redo UnplugContainerGraphCablesCommand")
	_assert(hist.undo(), "Undo again to restore full graph for serialization test")

	# 8. BuildSerializer Save/Load Round-Trip
	e_cat6.label_text = "UPLINK-A"
	e_cat6.waypoints.append(Vector3(0.1, 0.5, -0.4))
	var save_path := "user://verify_phase5b_graph.json"
	_assert(BuildSerializer.save_graph_to_file(g, save_path) == OK, "Saved ConnectionGraph to JSON")

	var g2 := ConnectionGraph.new()
	g2.register_port("wall", "out_1", PartRegistry.get_port_data("port_wall_nema_5_15"))
	g2.register_port("rack", "pdu_in", PartRegistry.get_port_data("port_iec_c14_inlet"))
	g2.register_port("rack", "pdu_out_1", PartRegistry.get_port_data("port_iec_c13_outlet"))
	g2.register_port("srv", "psu_in", PartRegistry.get_port_data("port_iec_c14_inlet"))
	g2.register_port("srv", "nic_10g", PartRegistry.get_port_data("port_rj45_10g"))
	g2.register_port("srv", "sfp_0", PartRegistry.get_port_data("port_sfp_plus_cage"))
	g2.register_port("srv", "fiber_0", PartRegistry.get_port_data("port_lc_duplex_om4"))
	g2.register_port("sw", "eth_1", PartRegistry.get_port_data("port_rj45_10g"))
	g2.register_port("sw", "sfp_1", PartRegistry.get_port_data("port_sfp_plus_cage"))
	g2.register_port("sw", "fiber_1", PartRegistry.get_port_data("port_lc_duplex_om4"))
	_assert(BuildSerializer.load_graph_from_file(save_path, g2), "Loaded ConnectionGraph from JSON")
	_assert(g.equals_edges(g2), "Reloaded ConnectionGraph edges equal original identically")
	_assert(g2.get_port("srv", "psu_in").is_energized == true and is_equal_approx(g2.get_port("srv", "fiber_0").negotiated_speed_gbps, 25.0), "Reloaded ConnectionGraph recomputes power & speeds")

	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))

	_finish()


func _finish() -> void:
	_lines.append("TOTAL FAILURES: %d" % _failures)
	print("\n".join(_lines))
	get_tree().quit(_failures)
