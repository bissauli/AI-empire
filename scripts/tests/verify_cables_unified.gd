extends Node

const PlacementCommands = preload("res://scripts/interaction/placement_commands.gd")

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
	# 1. Retired VS cable scripts must be gone
	_assert(not FileAccess.file_exists("res://scripts/vertical_slice/vs_cable_port.gd"), "Retired vs_cable_port.gd removed")
	_assert(not FileAccess.file_exists("res://scripts/vertical_slice/vs_cable_visual.gd"), "Retired vs_cable_visual.gd removed")

	# 2. Load VerticalSliceScene and verify unified cable types
	var vs_packed := ResourceLoader.load("res://scenes/vertical_slice.tscn") as PackedScene
	_assert(vs_packed != null, "Load vertical_slice.tscn")
	if vs_packed == null:
		_finish()
		return

	var vs := vs_packed.instantiate() as VerticalSliceScene
	get_tree().root.add_child(vs)
	await get_tree().process_frame
	await get_tree().process_frame

	vs.save_path = "user://verify_cables_room.json"
	var ctrl := vs.controller
	var rack := vs.rack_actor
	var srv := vs.server_actor
	var gpu := vs.gpu_actor

	_assert(vs.connection_graph != null and ctrl.connection_graph == vs.connection_graph, "VerticalSliceScene and VSBuildController share one ConnectionGraph")
	_assert(vs.wall_ports.size() == 2 and vs.wall_ports[0] is CLPortNode and vs.wall_ports[0].is_energized(), "Wall outlets are energized CLPortNodes")
	_assert(vs.cable_actors.size() == 2 and vs.cable_actors[0] is CLCableActor, "Workbench spawns unified CLCableActors")

	# 3. Build Rack -> 4U Server -> GPU
	_assert(ctrl.install_actor_into_slot(rack, "u_9", srv).ok, "Installed 4U Server into Rack U9")
	ctrl._toggle_actor_panel(srv)
	_assert(ctrl.install_actor_into_slot(srv, "gpu_0", gpu).ok, "Installed Apex 40 GPU into gpu_0")

	# 4. Connect Wall -> Rack -> Server with unified CLCableVisual + CablePhysicsSim
	var rack_in := rack.ports.get("rack_ac_in") as CLPortNode
	var rack_out := rack.ports.get("rack_pdu_out_0") as CLPortNode
	var srv_in := srv.ports.get("psu_ac_in") as CLPortNode
	_assert(rack_in != null and rack_out != null and srv_in != null, "Rack & Server expose CLPortNodes")

	ctrl.enter_inspect_actor(rack)
	vs.hud.set_tray_filter("", "cable", false)
	_assert(vs.hud.get_visible_bench_part_ids().size() == 2, "Inspect exposes both loose coils")
	ctrl._on_hud_select_bench_part(vs.cable_actors[0])
	await get_tree().physics_frame
	await get_tree().physics_frame
	_assert(rack_in._beacon_mode in ["available", "targeted"], "Inspect highlights compatible rack inlet")
	ctrl._start_cable_routing(vs.wall_ports[0])
	var start := vs.wall_ports[0].get_plug_global_position()
	var end := rack_in.get_plug_global_position()
	var key := InputEventAction.new()
	key.pressed = true
	key.action = &"route_rack"
	ctrl._unhandled_input(key)
	_assert(not ctrl.cables.route_points(start, end).is_empty(), "Rack routing creates guides")
	ctrl._unhandled_input(key)
	ctrl.cables.cursor_point = start.lerp(end, 0.5) + Vector3.UP * 0.02
	key.action = &"route_pin"
	ctrl._unhandled_input(key)
	key.action = &"route_clear"
	ctrl._unhandled_input(key)
	_assert(ctrl.cables.guides.is_empty(), "Remove last guide")
	key.action = &"route_pin"
	ctrl._unhandled_input(key)
	var needed := ctrl.cables.required_length(end)
	_assert(needed > start.distance_to(end), "Guide changes required length")
	_assert(CableRoutingController.Planner.recommend(vs.wall_ports[0], rack_in, needed) != null, "Compatible catalog fit")
	_assert(CableRoutingController.Planner.recommend(vs.wall_ports[0], rack_in, 999.0) == null, "No impossible recommendation")
	ctrl.cables.update_preview_and_tension(ctrl.carried_cable, rack_in, ctrl.hold_point, vs.hud, ctrl.ism)
	_assert(ctrl.routing_start_port != null and ctrl.cables.routing_preview.route_points.size() == 1, "Inspect preview ignores room hand distance")
	_assert(ctrl.connect_ports_with_cable(vs.wall_ports[0], rack_in, vs.cable_actors[0]).ok, "Connected Wall -> Rack via ConnectionGraph")
	_assert(vs.connection_graph.edges[0].waypoints.size() == 1, "Stored guide on graph edge")
	ctrl._handle_cancel()
	_assert(ctrl.connect_ports_with_cable(rack_out, srv_in, vs.cable_actors[1]).ok, "Connected Rack PDU -> Server via ConnectionGraph")
	_assert(vs.connection_graph.edges.size() == 2, "ConnectionGraph holds 2 active CableEdges")
	_assert(ctrl._cable_visuals.size() == 2, "2 CLCableVisuals spawned")

	var first_vis := ctrl._cable_visuals.values()[0] as CLCableVisual
	_assert(first_vis != null and first_vis.sim is CablePhysicsSim, "Unified cable uses CablePhysicsSim")
	_assert(rack.is_container_energized() and srv.is_container_energized(), "Power propagated through ConnectionGraph to Rack and Server")

	ctrl._toggle_actor_power(srv)
	_assert(srv.model.is_powered == true, "Server powered ON through unified cable graph")

	# 5. Pull-to-unplug overstretch safety in vertical_slice
	var short_cab := CLCableActor.new()
	short_cab.setup(PartRegistry.get_cable_data("cable_iec_c13_c14_0_5m"), "uc_short_test")
	vs.add_child(short_cab)
	ctrl._pick_up_loose_cable(short_cab)
	ctrl._start_cable_routing(vs.wall_ports[1])
	_assert(ctrl.routing_start_port == vs.wall_ports[1], "Started routing 0.5m cable from wall_ac_1")
	ctrl.global_position = vs.wall_ports[1].global_position + Vector3(0.0, 0.0, 2.2)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_assert(ctrl.routing_start_port == null and ctrl.carried_cable == short_cab, "Overstretching 0.5m cable auto-unplugged back to hand")
	ctrl._place_cable_on_surface_immediate(short_cab, Vector3(1.85, 0.80, -1.5), Vector3.ZERO)
	ctrl.carried_cable = null
	ctrl.ism.force_reset_to_idle()

	# 6. Wired rack move -> drops recoverable coils -> Undo restores -> Redo unplugs -> Undo restores
	_assert(rack.has_connected_cables(), "Rack reports has_connected_cables() == true")
	ctrl.move_actor_to(rack, Vector3(-0.35, 0.0, -1.5), Vector3.ZERO)
	_assert(vs.connection_graph.edges.is_empty() and not srv.model.is_powered, "Moving wired rack unplugged edges and shut down server")
	_assert(ctrl._dropped_cable_actors.size() == 2, "Moving wired rack dropped 2 recoverable CLCableActors")

	ctrl.undo_last()
	_assert(vs.connection_graph.edges.size() == 2 and ctrl._dropped_cable_actors.is_empty() and srv.is_container_energized(), "Undo move cleaned up dropped coils & restored 2 edges + power")

	ctrl.redo_last()
	_assert(vs.connection_graph.edges.is_empty() and ctrl._dropped_cable_actors.size() == 2, "Redo move unplugged edges & dropped coils again")

	ctrl.undo_last()
	_assert(vs.connection_graph.edges.size() == 2 and ctrl._dropped_cable_actors.is_empty(), "Second Undo restored identical connected state")

	# 7. Save -> Reset -> Load round-trip identity
	var pre_save_edges: Array[ConnectionGraph.CableEdge] = []
	for e in vs.connection_graph.edges:
		pre_save_edges.append(ConnectionGraph.CableEdge.from_dict(e.to_dict()))

	_assert(vs.save_rack() == OK, "Saved unified build + ConnectionGraph")
	vs.reset_room()
	await get_tree().process_frame
	_assert(vs.rack_actor.model.get_used_u_count() == 0 and vs.connection_graph.edges.is_empty(), "Reset cleared rack & ConnectionGraph")

	_assert(vs.load_rack() == true, "Loaded unified build + ConnectionGraph")
	await get_tree().process_frame
	_assert(vs.rack_actor.model.get_used_u_count() == 4, "Reloaded rack restored 4U occupancy")
	_assert(vs.server_actor.model.is_slot_occupied("gpu_0"), "Reloaded server restored GPU")
	_assert(vs.connection_graph.edges.size() == pre_save_edges.size(), "Reloaded ConnectionGraph edge count matches")
	var all_match := vs.connection_graph.edges.size() == pre_save_edges.size()
	if all_match:
		for i in range(pre_save_edges.size()):
			var a := pre_save_edges[i]
			var b := vs.connection_graph.edges[i]
			# Free cable curvature is recomputed every physics tick.
			var snapshot := ConnectionGraph.CableEdge.from_dict(b.to_dict())
			snapshot.min_bend_violated = a.min_bend_violated
			if not a.equals_data(snapshot):
				all_match = false
				_lines.append("DIFF[%d]: pre=%s post=%s" % [i, JSON.stringify(a.to_dict()), JSON.stringify(b.to_dict())])
	var restored := vs.controller._cable_visuals.get(pre_save_edges[0].cable_id) as CLCableVisual
	_assert(restored != null and restored.route_points.size() == 1, "Guide restored after undo and reload")
	_assert(all_match, "Reloaded edges preserve endpoints, cable data and all route guides")
	_assert(vs.controller._cable_visuals.size() == 2 and vs.server_actor.is_container_energized(), "Reloaded scene spawned 2 CLCableVisuals & energized server")

	# The same physical cable must survive an actor -> edge -> actor round trip.
	vs.reset_room()
	await get_tree().process_frame
	var original := vs.cable_actors[0]
	var initial := original.global_position
	var moved := initial + Vector3.RIGHT * 0.12
	var original_id := original.instance_id
	ctrl._pick_up_loose_cable(original)
	var placement := PlacementCommands.PlaceLooseCableCommand.new(ctrl.held, vs, original, moved, Vector3.ZERO)
	_assert(ctrl.history.execute_command(placement).ok, "Place coil at a new bench position")
	ctrl.carried_cable = null
	_assert(ctrl.connect_ports_with_cable(vs.wall_ports[0], vs.rack_actor.ports["rack_ac_in"], original).ok, "Convert moved coil to an edge")
	await get_tree().process_frame
	ctrl.undo_last()
	ctrl.undo_last()
	var returned := ctrl._dropped_cable_actors.get(original_id) as CLCableActor
	_assert(returned != null and returned.global_position.is_equal_approx(initial), "Undo restores exact coil and pre-grab position")
	ctrl.redo_last()
	_assert(returned != null and returned.global_position.is_equal_approx(moved), "Redo moves replacement coil")
	ctrl.redo_last()
	await get_tree().process_frame
	_assert(vs.connection_graph.edges.size() == 1 and ctrl.loose_coils().size() == 1, "Redo consumes exactly one coil")

	if FileAccess.file_exists(vs.save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(vs.save_path))

	vs.queue_free()
	_finish()


func _finish() -> void:
	_lines.append("TOTAL FAILURES: %d" % _failures)
	print("\n".join(_lines))
	get_tree().quit(_failures)
