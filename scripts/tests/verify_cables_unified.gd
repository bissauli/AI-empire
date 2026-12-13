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

	_assert(ctrl.connect_ports_with_cable(vs.wall_ports[0], rack_in, vs.cable_actors[0]).ok, "Connected Wall -> Rack via ConnectionGraph")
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
			if a.cable_id != b.cable_id or a.cable_data_id != b.cable_data_id or a.from_key() != b.from_key() or a.to_key() != b.to_key() or a.flipped != b.flipped or not is_equal_approx(a.actual_length_m, b.actual_length_m):
				all_match = false
				_lines.append("DIFF[%d]: pre=%s post=%s" % [i, JSON.stringify(a.to_dict()), JSON.stringify(b.to_dict())])
	_assert(all_match, "Reloaded ConnectionGraph edges equal pre-save edges identically")
	_assert(vs.controller._cable_visuals.size() == 2 and vs.server_actor.is_container_energized(), "Reloaded scene spawned 2 CLCableVisuals & energized server")

	if FileAccess.file_exists(VerticalSliceScene.SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(VerticalSliceScene.SAVE_PATH))

	vs.queue_free()
	_finish()


func _finish() -> void:
	_lines.append("TOTAL FAILURES: %d" % _failures)
	print("\n".join(_lines))
	get_tree().quit(_failures)
