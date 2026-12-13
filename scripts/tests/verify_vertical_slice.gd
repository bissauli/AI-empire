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
	var vs_packed := ResourceLoader.load("res://scenes/vertical_slice.tscn") as PackedScene
	_assert(vs_packed != null, "Load vertical_slice.tscn")
	if vs_packed == null:
		_finish()
		return

	var vs := vs_packed.instantiate() as VerticalSliceScene
	vs.save_path = "user://verify_vertical_slice_room.json"
	get_tree().root.add_child(vs)
	await get_tree().process_frame
	await get_tree().process_frame

	_assert(vs.rack_actor != null, "Rack actor spawned")
	_assert(vs.server_actor != null, "4U Server actor spawned")
	_assert(vs.gpu_actor != null, "GPU actor spawned")
	_assert(vs.cable_actors.size() == 2, "2 Power cable actors spawned")
	_assert(vs.wall_ports.size() == 2 and vs.wall_ports[0].is_energized(), "Wall 240V ports are energized")
	_assert(vs.controller != null and vs.hud != null, "VSBuildController and VSHUD wired")

	var ctrl := vs.controller
	var rack := vs.rack_actor
	var srv := vs.server_actor
	var gpu := vs.gpu_actor
	var cab0 := vs.cable_actors[0]

	# 0. Room Mode LMB click-to-pickup & click-to-place tests (device matching + collider layers)
	for dev_id in [0, 1, 2]:
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_LEFT
		mb.pressed = true
		mb.device = dev_id
		_assert(mb.is_action_pressed(&"build_primary"), "LMB InputEventMouseButton (device=%d) matches build_primary" % dev_id)

	# Aim from standing eye height at loose 4U Server, GPU, and Power Cable
	var bench_items := [
		{"actor": srv, "target_pos": srv.global_position + Vector3(0.0, 0.12, 0.0), "place_pos": srv.global_position, "name": "4U Server", "is_cable": false},
		{"actor": gpu, "target_pos": gpu.global_position, "place_pos": gpu.global_position, "name": "Apex 40 GPU", "is_cable": false},
		{"actor": cab0, "target_pos": cab0.global_position + Vector3(0.0, 0.03, 0.0), "place_pos": cab0.global_position, "name": "Power Cable", "is_cable": true}
	]
	for item in bench_items:
		var tpos := item["target_pos"] as Vector3
		var ppos := item["place_pos"] as Vector3
		var iname := str(item["name"])
		var is_cab := bool(item["is_cable"])
		ctrl.global_position = Vector3(tpos.x, 0.0, tpos.z + 1.15)
		ctrl.rotation = Vector3.ZERO
		ctrl.head.rotation = Vector3.ZERO
		ctrl.room_camera.look_at(tpos, Vector3.UP)
		await get_tree().physics_frame
		ctrl.raycast.force_raycast_update()
		ctrl._update_room_targeting()
		var hit_col := ctrl.raycast.get_collider()
		if is_cab:
			var c_act := item["actor"] as CLCableActor
			_assert(hit_col == c_act.body, "Room raycast hits %s body" % iname)
			ctrl._room_primary_action()
			_assert(ctrl.carried_cable == c_act, "LMB picked up %s into hand" % iname)
		else:
			var act := item["actor"] as VSPartActor
			_assert(hit_col == act.body, "Room raycast hits %s body (not lid/other)" % iname)
			ctrl._room_primary_action()
			_assert(ctrl.carried_actor == act, "LMB picked up %s into hand" % iname)

		# Aim down at workbench surface to place it back
		ctrl.room_camera.look_at(ppos, Vector3.UP)
		await get_tree().physics_frame
		ctrl.raycast.force_raycast_update()
		ctrl._update_room_targeting()
		ctrl._room_primary_action()
		if is_cab:
			var c_act := item["actor"] as CLCableActor
			_assert(ctrl.carried_cable == null and c_act.is_loose, "LMB placed %s back onto workbench" % iname)
		else:
			var act := item["actor"] as VSPartActor
			_assert(ctrl.carried_actor == null and act.is_loose, "LMB placed %s back onto workbench" % iname)

	for part in vs.showcase_actors:
		var surface := Vector3(1.0, 0.8, 0.0)
		var origin := PlacementGhostController.surface_position(part.part_data, surface)
		var bottom := origin.y + part.part_data.bounds_offset.y - part.part_data.bounds_size.y * 0.5
		_assert(is_equal_approx(bottom, surface.y), "Authored base rests on bench for " + part.part_data.id)

	# 1. Enter Inspect on Rack, verify 4U server appears in Bench Parts strip, & mount into U9
	ctrl.enter_inspect_actor(rack)
	_assert(ctrl.ism.is_inspecting() and ctrl.ism.get_active_inspect_container() == rack.model, "Entered Inspect Mode on Rack")
	_assert(ctrl._get_bench_loose_actors().has(srv), "4U Server appears in Inspect Bench Parts strip")
	var res_srv := ctrl.install_actor_into_slot(rack, "u_9", srv)
	_assert(res_srv.ok and not srv.is_loose and srv.parent_actor == rack, "Installed 4U Server into Rack U9")

	# 2. Nested Inspect on Server -> Open Lid -> Install GPU
	ctrl.enter_inspect_actor(srv)
	_assert(ctrl.ism.inspect_stack.size() == 2 and ctrl.ism.get_active_inspect_container() == srv.model, "Nested Inspect Mode on Server inside Rack")
	var gpu_closed := ctrl.install_actor_into_slot(srv, "gpu_0", gpu)
	_assert(not gpu_closed.ok, "GPU install blocked while server lid is closed")

	ctrl._toggle_actor_panel(srv)
	_assert(srv.model.panel_open == true, "Opened server access lid")
	var gpu_ok := ctrl.install_actor_into_slot(srv, "gpu_0", gpu)
	_assert(gpu_ok.ok and srv.model.is_slot_occupied("gpu_0"), "Installed Apex 40 GPU into gpu_0")

	_assert(not srv.model.install_part("gpu_1", gpu.model).ok, "Same GPU cannot occupy two bays")

	# 3. Connect Wall -> Rack -> Server power cables
	var rack_in := rack.ports.get("rack_ac_in") as CLPortNode
	var rack_out := rack.ports.get("rack_pdu_out_0") as CLPortNode
	var srv_in := srv.ports.get("psu_ac_in") as CLPortNode
	_assert(rack_in != null and rack_out != null and srv_in != null, "Rack & Server power ports exist")

	var c1_res := ctrl.connect_ports_with_cable(vs.wall_ports[0], rack_in, vs.cable_actors[0])
	_assert(c1_res.ok and rack.is_container_energized(), "Wall -> Rack cable connected & rack energized")
	var c2_res := ctrl.connect_ports_with_cable(rack_out, srv_in, vs.cable_actors[1])
	_assert(c2_res.ok and srv.is_container_energized(), "Rack PDU -> Server PSU connected & server energized")

	# 4. Power On Server
	ctrl._toggle_actor_power(srv)
	_assert(srv.model.is_powered == true, "Server powered ON cleanly")

	# 5. Wired container move drops recoverable loose cables + Undo cleans them up & restores real cables
	_assert(rack.has_connected_cables() == true, "Rack reports has_connected_cables() == true")
	ctrl.move_actor_to(rack, Vector3(-0.5, 0.0, -1.5), Vector3.ZERO)
	_assert(vs.connection_graph.edges.is_empty(), "Moving wired rack disconnected cables")
	_assert(ctrl._dropped_cable_actors.size() == 2, "Wired move dropped 2 recoverable loose coiled cables")
	ctrl.undo_last()
	_assert(vs.connection_graph.edges.size() == 2 and ctrl._dropped_cable_actors.is_empty(), "Undo move cleaned up dropped cables & restored 2 real cables")

	# 6. Remove GPU & Undo
	var rem_res := ctrl.remove_slot_to_hand(srv, "gpu_0")
	_assert(rem_res.ok and not srv.model.is_slot_occupied("gpu_0") and ctrl.carried_actor == gpu, "Removed GPU into hand")
	ctrl.undo_last()
	_assert(srv.model.is_slot_occupied("gpu_0") and ctrl.carried_actor == null, "Undo restored GPU into gpu_0")

	# 7. Unwind Inspect Mode cleanly back to IDLE
	ctrl._handle_cancel()
	ctrl._handle_cancel()
	_assert(not ctrl.ism.is_inspecting() and ctrl.ism.current_state == InteractionStateMachine.State.IDLE, "Unwound nested Inspect back to IDLE")

	# 8. Task 3.2: Debug Overlay (F3) & Real 3D Save / Reset / Reload (F5/F1/F9)
	_assert(vs.debug_overlay != null, "VSDebugOverlay exists")
	vs.debug_overlay.toggle_overlay()
	_assert(vs.debug_overlay.visible and ctrl.debug_overlay_open, "Debug overlay opens & pauses controller input")
	vs.debug_overlay.toggle_overlay()
	_assert(not vs.debug_overlay.visible and not ctrl.debug_overlay_open, "Debug overlay closes cleanly")

	_assert(vs.save_rack() == OK, "Saved 3D rack layout via BuildSerializer")
	vs.reset_room()
	await get_tree().process_frame
	_assert(vs.rack_actor.model.get_used_u_count() == 0 and vs.connection_graph.edges.is_empty(), "Reset room cleared rack & cables")
	_assert(vs.load_rack() == true, "Loaded saved 3D rack layout")
	await get_tree().process_frame
	_assert(vs.rack_actor.model.get_used_u_count() == 4, "Reloaded rack restored 4U occupancy")
	_assert(vs.server_actor.model.panel_open and vs.server_actor.model.is_slot_occupied("gpu_0"), "Reloaded server restored open lid & GPU")
	_assert(vs.connection_graph.edges.size() == 2 and vs.server_actor.is_container_energized(), "Reloaded rack restored 2 cables & energized server")

	# 9. A loose server can hold components and a partial build must keep the exact remaining coil.
	vs.reset_room()
	await get_tree().process_frame
	ctrl._toggle_actor_panel(vs.server_actor)
	_assert(ctrl.install_actor_into_slot(vs.server_actor, "gpu_0", vs.gpu_actor).ok, "Installed GPU in unmounted server")
	var inlet := vs.rack_actor.ports.get("rack_ac_in") as CLPortNode
	_assert(ctrl.connect_ports_with_cable(vs.wall_ports[0], inlet, vs.cable_actors[0]).ok, "Only wall-to-rack cable connected")
	var coil_position := Vector3(1.65, 0.80, -1.42)
	vs.cable_actors[1].global_position = coil_position
	await get_tree().process_frame
	_assert(vs.save_rack() == OK, "Saved partially wired room")
	vs.reset_room()
	await get_tree().process_frame
	_assert(vs.load_rack(), "Loaded partially wired room")
	await get_tree().process_frame
	_assert(vs.server_actor != null and vs.server_actor.is_loose and vs.server_actor.model.is_slot_occupied("gpu_0"), "Loose server retains its GPU")
	_assert(vs.gpu_actor != null and not vs.gpu_actor.is_loose and vs.gpu_actor.parent_actor == vs.server_actor, "GPU actor reattached to loose server")
	_assert(vs.connection_graph.edges.size() == 1 and vs.rack_actor.is_container_energized(), "Only wall-to-rack connection restored")
	_assert(vs.cable_actors.size() == 1, "Exactly one coil remains")
	if vs.cable_actors.size() == 1:
		var remaining := vs.cable_actors[0]
		_assert(remaining.cable_data.id == "cable_iec_c13_c14_1_5m", "Remaining coil is the IEC cable")
		_assert(remaining.global_position.is_equal_approx(coil_position), "Remaining coil retains its bench position")

	_assert(ctrl._checklist_flags[1] and not ctrl._checklist_flags[0] and not ctrl._checklist_flags[2], "Checklist reflects actual partial layout")
	var saved_room := BuildSerializer.load_build_dict_from_file(vs.save_path)
	var coil := vs.cable_actors[0]
	ctrl._pick_up_loose_cable(coil)
	_assert(vs.save_rack() == ERR_BUSY and BuildSerializer.load_build_dict_from_file(vs.save_path) == saved_room, "Transient grab cannot overwrite saved room")
	ctrl._handle_cancel()
	await get_tree().create_timer(0.2).timeout
	_assert(ctrl.carried_cable == null and coil.global_position.is_equal_approx(coil_position), "Quick cancel stops lift and returns coil")
	var active_rack := vs.rack_actor
	var broken := saved_room.duplicate(true)
	broken.bench.append(broken.bench[0])
	_assert(BuildSerializer.save_snapshot(broken, vs.save_path) == OK and not vs.load_rack(), "Duplicate instance rejected")
	_assert(vs.rack_actor == active_rack and vs.server_actor.model.is_slot_occupied("gpu_0"), "Failed load leaves live nodes intact")
	broken = saved_room.duplicate(true)
	broken.connection_graph.edges[0].to_port_id = "absent_port"
	_assert(BuildSerializer.save_snapshot(broken, vs.save_path) == OK and not vs.load_rack() and vs.rack_actor == active_rack, "Missing port cannot replace a live room")
	var legacy := BuildSerializer.serialize_build_state(vs.build_root, vs.connection_graph)
	_assert(BuildSerializer.save_snapshot(legacy, vs.save_path) == OK, "Wrote rack-only legacy layout")
	var full_path := ProjectSettings.globalize_path(vs.save_path)
	_assert(DirAccess.rename_absolute(full_path, full_path + ".previous") == OK, "Simulate interrupted replacement")
	_assert(vs.load_rack() and vs.cable_actors.size() == 1 and vs.cable_actors[0].cable_data.id == "cable_iec_c13_c14_1_5m", "Recover legacy inventory by type after interrupted write")
	_assert(vs.save_rack() == OK and not FileAccess.file_exists(vs.save_path + ".previous"), "Republish recovered room")
	if FileAccess.file_exists(vs.save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(vs.save_path))

	vs.queue_free()
	_finish()


func _finish() -> void:
	_lines.append("TOTAL FAILURES: %d" % _failures)
	print("\n".join(_lines))
	get_tree().quit(_failures)
