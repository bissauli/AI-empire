class_name VSBuildController
extends CharacterBody3D

signal build_progress_changed(mounted: bool, gpu: bool, wired: bool, powered: bool)

var tutorial_server: VSPartActor
const PlacementCommands = preload("res://scripts/interaction/placement_commands.gd")
const RAY_LENGTH := 4.0

var feel: FeelConfig = null
var root_model: ContainerModel = null
var connection_graph: ConnectionGraph = null
var world_node: Node3D = null
var hud: VSHUD = null
var debug_overlay_open: bool = false

var ism: InteractionStateMachine = InteractionStateMachine.new()
var history: CommandHistory = CommandHistory.new()

var rig: CameraRig = CameraRig.new()
var movement: RoomMovement = RoomMovement.new()
var targeting: TargetingService = TargetingService.new()
var ghost: PlacementGhostController = PlacementGhostController.new()
var inspect_ctrl: InspectModeController = InspectModeController.new()
var held: HeldItemController = HeldItemController.new()
var cables: CableRoutingController = CableRoutingController.new()

var head: Node3D:
	get: return rig.head
var room_camera: Camera3D:
	get: return rig.room_camera
var inspect_camera: Camera3D:
	get: return rig.inspect_camera
var raycast: RayCast3D:
	get: return rig.raycast
var hold_point: Marker3D:
	get: return rig.hold_point
var _cam_kick_offset: Vector3:
	get: return rig.cam_kick_offset
var carried_actor: VSPartActor:
	get: return held.carried_actor
	set(v): held.carried_actor = v
var carried_cable: CLCableActor:
	get: return held.carried_cable
	set(v): held.carried_cable = v
var moving_actor: VSPartActor:
	get: return held.moving_actor
	set(v): held.moving_actor = v
var routing_start_port: CLPortNode:
	get: return cables.routing_start_port
var _cable_visuals: Dictionary:
	get: return cables.cable_visuals
var _dropped_cable_actors: Dictionary:
	get: return cables.dropped_cable_actors

var _actor_registry: Dictionary = {}
var _hovered_port: CLPortNode = null
var _snapped_slot: BuildSlot = null
var _snapped_slot_result: CompatibilityResult = null
var _checklist_flags: Array[bool] = [false, false, false, false, false]


func _ready() -> void:
	if feel == null:
		feel = ResourceLoader.load("res://resources/config/default_feel_config.tres") as FeelConfig
	if feel == null:
		feel = FeelConfig.new()
	history.configure(feel)
	rig.build(self, feel, RAY_LENGTH, Vector3(0.32, -0.24, -0.82))
	rig.sync_mouse_mode(false, false)
	inspect_ctrl.cancel_requested.connect(_handle_cancel)
	inspect_ctrl.primary_requested.connect(_inspect_primary_action)
	inspect_ctrl.remove_requested.connect(_inspect_remove_shortcut)
	inspect_ctrl.rotate_requested.connect(_handle_rotate)
	inspect_ctrl.focus_or_exit_requested.connect(_inspect_focus_or_exit)
	inspect_ctrl.preset_requested.connect(set_inspect_view_preset)
	cables.overstretch_unplugged.connect(func(max_len_m: float) -> void:
		_update_held_hud()
		_emit_error(Loc.t("NOTIF_OVERSTRETCH", [max_len_m]))
	)
	cables.visuals_synced.connect(_refresh_all_actors_power)


func setup(p_world: Node3D, p_root_model: ContainerModel, p_hud: VSHUD, p_feel: FeelConfig = null, p_graph: ConnectionGraph = null) -> void:
	world_node = p_world
	root_model = p_root_model
	hud = p_hud
	connection_graph = p_graph if p_graph != null else ConnectionGraph.new()
	if p_feel != null:
		feel = p_feel
		history.configure(feel)
	cables.configure(world_node, connection_graph, history, feel, true)
	if hud != null:
		hud.bind_callbacks(
			func(preset: String) -> void: set_inspect_view_preset(preset),
			func() -> void: undo_last(),
			func() -> void: redo_last(),
			func() -> void: _handle_cancel(),
			func(act: Node3D) -> void: _on_hud_select_bench_part(act)
		)
		hud.bind_inspect_actions(
			func() -> void: _toggle_active_inspect_panel(),
			func() -> void: _toggle_active_inspect_power()
		)


func set_debug_overlay_open(open: bool) -> void:
	debug_overlay_open = open
	rig.sync_mouse_mode(ism.is_inspecting(), open)


func clear_transient_state() -> void:
	cables.clear()
	if hud != null: hud.set_cable_meter(false)
	ghost.clear()
	held.clear()
	_hovered_port = null
	_snapped_slot = null
	_snapped_slot_result = null
	tutorial_server = null
	_actor_registry.clear()
	history.clear()
	ism.force_reset_to_idle()
	_exit_inspect_to_room()
	_checklist_flags = [false, false, false, false, false]
	_sync_checklist()
	_update_held_hud()


func register_actor(actor: VSPartActor) -> void:
	if actor == null or actor.model == null:
		return
	if connection_graph != null and actor.connection_graph != connection_graph:
		actor.bind_connection_graph(connection_graph)
	_actor_registry[actor.model.instance_id] = actor
	for cid_v in actor.ports.keys():
		cables.register_port(actor.model.instance_id, str(cid_v), actor.ports[cid_v] as CLPortNode)


func register_root_port(container_id: String, connector_id: String, port: CLPortNode) -> void:
	cables.register_port(container_id, connector_id, port)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_help") and hud != null:
		hud.toggle_checklist(); get_viewport().set_input_as_handled(); return
	if event.is_action_pressed(&"build_undo", false, true):
		undo_last(); get_viewport().set_input_as_handled(); return
	if event.is_action_pressed(&"build_redo", false, true):
		redo_last(); get_viewport().set_input_as_handled(); return
	if debug_overlay_open:
		return
	if ism.is_inspecting():
		if cables.edit_route(event, _inspect_rack()):
			_update_held_hud()
			get_viewport().set_input_as_handled()
			return
		if inspect_ctrl.handle_input(event, feel, true, true):
			get_viewport().set_input_as_handled()
	else:
		_handle_room_input(event)


func _handle_room_input(event: InputEvent) -> void:
	if rig.handle_room_mouse_look(event, self, feel):
		if event is InputEventMouseButton:
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed(&"build_primary"):
		_room_primary_action(); get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"build_inspect"):
		_try_enter_inspect_from_room(); get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"build_remove"):
		_room_remove_or_pickup_container(); get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"build_rotate"):
		_handle_rotate(); get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"build_cancel"):
		_handle_cancel(); get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	movement.step(self, delta, debug_overlay_open or ism.is_inspecting())
	if debug_overlay_open:
		return
	if ism.is_inspecting():
		_update_inspect_mode(delta)
		var data := held.carried_cable.cable_data if held.carried_cable != null else null
		targeting.update_port_beacons(get_tree(), connection_graph, data, cables.routing_start_port, _hovered_port, true, cables.required_length)
	else:
		_update_room_targeting()
	rig.update_feedback(delta, held.is_holding_visible(), ism.is_inspecting(), velocity.length())
	HudPresenter.update_capture_hint(hud, ism.is_inspecting(), debug_overlay_open)
	cables.update_preview_and_tension(held.carried_cable, _hovered_port, rig.hold_point, hud, ism)


func _update_room_targeting() -> void:
	var hit := targeting.sample_room_hit(rig.raycast)
	held.update_hover(hit.actor, hit.cable, true)
	_hovered_port = hit.port
	var ghost_actor := held.moving_actor if held.moving_actor != null else held.carried_actor
	var space := get_world_3d().direct_space_state if is_inside_tree() else null
	if ghost_actor != null and cables.routing_start_port == null and hit.is_colliding and hit.normal.y > 0.55 and hit.port == null:
		ghost.update_part_surface_ghost(world_node, space, ghost_actor, hit.point)
	elif held.carried_cable != null and cables.routing_start_port == null and hit.is_colliding and hit.normal.y > 0.55 and hit.port == null:
		ghost.update_cable_surface_ghost(world_node, held.carried_cable, hit.point)
	else:
		ghost.clear()
	var cdata := held.carried_cable.cable_data if held.carried_cable != null else null
	var resolved := hit.port if hit.port != null else (hit.actor.get_best_open_port_for_cable(cdata, cables.routing_start_port) if (hit.actor != null and cdata != null) else null)
	targeting.update_port_beacons(get_tree(), connection_graph, cdata, cables.routing_start_port, resolved, false)
	HudPresenter.update_vs_room_prompt(hud, hit, held.moving_actor, held.carried_actor, held.carried_cable, cables.routing_start_port, connection_graph, ghost.has_ghost(), ghost.is_valid, ghost.invalid_reason)


func _room_primary_action() -> void:
	var hit := targeting.sample_room_hit(rig.raycast)
	if held.moving_actor != null:
		if hit.is_colliding and hit.normal.y > 0.55 and ghost.is_valid:
			move_actor_to(held.moving_actor, ghost.surface_position(held.moving_actor.part_data, hit.point), Vector3(0.0, ghost.yaw_deg, 0.0))
			held.moving_actor = null; ghost.clear()
			ism.transition_to(InteractionStateMachine.State.IDLE); _update_held_hud()
		else:
			_emit_error(ghost.invalid_reason if not ghost.invalid_reason.is_empty() else Loc.t("NOTIF_AIM_CLEAR_SURFACE"))
		return
	if cables.routing_start_port != null and held.carried_cable != null:
		var target := _hovered_port if _hovered_port != null else (hit.actor.get_best_open_port_for_cable(held.carried_cable.cable_data, cables.routing_start_port) if hit.actor != null else null)
		if target != null:
			var res := connect_ports_with_cable(cables.routing_start_port, target, held.carried_cable)
			if not res.ok: _emit_error(res.reason)
			return
	if held.carried_cable != null:
		if _hovered_port != null:
			if _hovered_port.is_occupied(): _emit_error(Loc.t("NOTIF_PORT_OCCUPIED", [_hovered_port.port_data.display_name]))
			else: _start_cable_routing(_hovered_port)
			return
		if hit.is_colliding and hit.normal.y > 0.55 and ghost.is_valid:
			history.execute_command(PlacementCommands.PlaceLooseCableCommand.new(held, world_node, held.carried_cable, hit.point, Vector3(0.0, ghost.yaw_deg, 0.0)))
			held.carried_cable = null; ghost.clear(); ism.transition_to(InteractionStateMachine.State.IDLE); _update_held_hud()
			GameEvents.sfx_requested.emit(&"place_surface", hit.point, true, 1.0)
		else:
			_emit_error(Loc.t("NOTIF_AIM_PORT_OR_SURFACE"))
		return
	if held.carried_actor != null:
		if hit.is_colliding and hit.normal.y > 0.55 and ghost.is_valid:
			var ppos := ghost.surface_position(held.carried_actor.part_data, hit.point)
			history.execute_command(PlacementCommands.PlaceLooseActorCommand.new(held, world_node, held.carried_actor, ppos, Vector3(0.0, ghost.yaw_deg, 0.0)))
			held.carried_actor = null; ghost.clear(); ism.transition_to(InteractionStateMachine.State.IDLE); _update_held_hud()
			GameEvents.sfx_requested.emit(&"place_surface", ppos, true, 1.0)
		else:
			_emit_error(ghost.invalid_reason if not ghost.invalid_reason.is_empty() else Loc.t("NOTIF_AIM_CLEAR_SURFACE"))
		return
	if hit.collider != null and hit.collider.has_meta("vs_power_actor"):
		var pa := hit.collider.get_meta("vs_power_actor") as VSPartActor
		if pa != null and (not pa.is_loose or pa.has_connected_cables()): _toggle_actor_power(pa); return
	if hit.collider != null and hit.collider.has_meta("vs_panel_actor"):
		_toggle_actor_panel(hit.collider.get_meta("vs_panel_actor") as VSPartActor); return
	if hit.actor != null and hit.actor.is_loose and not hit.actor.part_data.is_rack():
		if hit.actor.has_connected_cables():
			history.execute_command(BuildCommands.MoveContainerCommand.new(hit.actor.model, hit.actor.global_position, hit.actor.rotation_degrees, root_model, connection_graph))
			_sync_cables_from_graph()
		ghost.yaw_deg = held.pick_up_actor(hit.actor, rig.hold_point, feel, self, ism)
		_refresh_inspect_bench_strip(); _update_held_hud(); return
	if hit.cable != null and hit.cable.is_loose:
		_pick_up_loose_cable(hit.cable)


func _room_remove_or_pickup_container() -> void:
	if held.is_carrying_anything() or cables.routing_start_port != null: return
	if held.carried_cable != null: return
	if _hovered_port != null and _hovered_port.is_occupied(): _unplug_port_into_hand(_hovered_port); return
	if held.hovered_actor != null and held.hovered_actor.part_data.is_container:
		ghost.yaw_deg = held.start_moving_actor(held.hovered_actor, ism); _update_held_hud()


func _try_enter_inspect_from_room() -> void:
	if held.moving_actor == null and cables.routing_start_port == null and held.hovered_actor != null and held.hovered_actor.part_data.is_container:
		enter_inspect_actor(held.hovered_actor)


func enter_inspect_actor(actor: VSPartActor) -> void:
	if actor == null or actor.model == null or actor == held.carried_actor: return
	var was_inspecting := ism.is_inspecting()
	if not ism.enter_inspect(actor.model): return
	rig.sync_mouse_mode(true, debug_overlay_open)
	rig.set_inspect_active(true, not was_inspecting)
	inspect_ctrl.enter_actor(actor, rig.inspect_camera, feel, self)
	if hud != null:
		hud.set_inspect_mode(true, actor.part_data.display_name)
		_refresh_inspect_bench_strip(); _sync_inspect_hud_controls()
	_update_held_hud()


func set_inspect_view_preset(preset_name: String) -> void:
	inspect_ctrl.set_view_preset(preset_name, _get_active_inspect_actor(), rig.inspect_camera, feel, self)


func _update_inspect_mode(delta: float) -> void:
	var actor := _get_active_inspect_actor()
	if actor == null:
		ism.force_reset_to_idle(); _exit_inspect_to_room(); return
	inspect_ctrl.update_actor_camera(delta, actor, rig.inspect_camera)
	_snapped_slot = null; _snapped_slot_result = null; _hovered_port = null
	if held.carried_actor == null: ghost.clear()
	var space := get_world_3d().direct_space_state
	var mp := get_viewport().get_mouse_position()
	if held.carried_actor != null:
		var slot_res := targeting.sample_inspect_slot(rig.inspect_camera, mp, space, actor, held.carried_actor.part_data, feel)
		_snapped_slot = slot_res["slot"] as BuildSlot; _snapped_slot_result = slot_res["result"] as CompatibilityResult
		if _snapped_slot != null:
			actor.set_slot_beacons_for_part(held.carried_actor.part_data, _snapped_slot.slot_id)
			ghost.update_slot_ghost(world_node, _snapped_slot, held.carried_actor.part_data, _snapped_slot_result.ok, feel, delta)
		else:
			ghost.clear(); actor.set_slot_beacons_for_part(held.carried_actor.part_data, "")
		HudPresenter.update_vs_inspect_tooltip(hud, actor, held.carried_actor, held.carried_cable, _snapped_slot, _snapped_slot_result, null, cables.routing_start_port, null)
		return
	actor.set_slot_beacons_for_part(null, "")
	_hovered_port = targeting.sample_inspect_port(rig.inspect_camera, mp, space)
	if cables.routing_start_port != null:
		var camera := rig.inspect_camera
		var origin := camera.project_ray_origin(mp)
		var ray := camera.project_ray_normal(mp)
		var surface := space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, origin + ray * 4.5, 3))
		var depth := origin.distance_to(cables.routing_start_port.get_plug_global_position())
		cables.cursor_point = surface.get("position", origin + ray * depth)
		if not surface.is_empty():
			cables.cursor_point += (surface.normal as Vector3) * held.carried_cable.cable_data.radius_m
	var col := targeting.sample_inspect_body(rig.inspect_camera, mp, space, 8 | 2) if _hovered_port == null else null
	HudPresenter.update_vs_inspect_tooltip(hud, actor, null, held.carried_cable, null, null, _hovered_port, cables.routing_start_port, col)


func _inspect_primary_action() -> void:
	var actor := _get_active_inspect_actor()
	if actor == null: return
	if held.carried_actor != null:
		if _snapped_slot != null:
			var res := install_actor_into_slot(actor, _snapped_slot.slot_id, held.carried_actor)
			if not res.ok: actor.play_error_shake(); _emit_error(res.reason)
			return
		_emit_error(Loc.t("NOTIF_AIM_VALID_SLOT", [actor.part_data.display_name])); return
	if held.carried_cable != null and _hovered_port != null:
		if cables.routing_start_port == null:
			var data := held.carried_cable.cable_data
			if _hovered_port.is_occupied() or not (data.connector_a.mates_with_port(_hovered_port.port_data).ok or data.connector_b.mates_with_port(_hovered_port.port_data).ok):
				_emit_error(Loc.t("ROUTE_BAD_START"))
				return
			_start_cable_routing(_hovered_port)
		else:
			var res := connect_ports_with_cable(cables.routing_start_port, _hovered_port, held.carried_cable)
			if not res.ok: _emit_error(res.reason)
		return
	if held.carried_cable != null: return
	if _hovered_port != null and _hovered_port.is_occupied(): _unplug_port_into_hand(_hovered_port); return
	var col := targeting.sample_inspect_body(rig.inspect_camera, get_viewport().get_mouse_position(), get_world_3d().direct_space_state, 8 | 2)
	if col == null: return
	if col.has_meta("vs_power_actor"): _toggle_actor_power(col.get_meta("vs_power_actor") as VSPartActor)
	elif col.has_meta("vs_panel_actor"): _toggle_actor_panel(col.get_meta("vs_panel_actor") as VSPartActor)
	elif col.has_meta("vs_actor"):
		var ha := col.get_meta("vs_actor") as VSPartActor
		if ha != null and ha != actor:
			if ha.is_loose: ghost.yaw_deg = held.pick_up_actor(ha, rig.hold_point, feel, self, ism); _refresh_inspect_bench_strip(); _update_held_hud()
			elif ha.parent_actor == actor: remove_slot_to_hand(actor, ha.parent_slot_id)


func _inspect_remove_shortcut() -> void:
	if held.carried_actor == null and held.carried_cable == null: _inspect_primary_action()


func _inspect_focus_or_exit() -> void:
	var actor := _get_active_inspect_actor()
	if actor != null:
		var col := targeting.sample_inspect_body(rig.inspect_camera, get_viewport().get_mouse_position(), get_world_3d().direct_space_state, 2)
		if col != null and col.has_meta("vs_actor"):
			var ha := col.get_meta("vs_actor") as VSPartActor
			if ha != null and ha != actor and ha.parent_actor == actor and ha.part_data.is_container:
				enter_inspect_actor(ha); return
	_handle_cancel()


func _handle_cancel() -> void:
	if held.moving_actor != null:
		held.cancel_moving_actor(ism); ghost.clear(); _update_held_hud(); return
	if cables.routing_start_port != null:
		cables.cancel_routing(held.carried_cable, hud); ism.step_back(); _update_held_hud(); return
	if held.carried_actor != null or held.carried_cable != null:
		_return_held_item()
		_refresh_inspect_bench_strip()
		_update_held_hud()
		return
	var prev_inspect := ism.is_inspecting()
	var next_state := ism.step_back()
	if prev_inspect and next_state != InteractionStateMachine.State.INSPECTING: _exit_inspect_to_room()
	elif ism.is_inspecting():
		var active_a := _get_active_inspect_actor()
		if active_a != null:
			inspect_ctrl.blend_to_actor(active_a, rig.inspect_camera, feel, self)
			if hud != null: hud.set_inspect_mode(true, active_a.part_data.display_name)
			_refresh_inspect_bench_strip(); _sync_inspect_hud_controls()
	_update_held_hud()


func _exit_inspect_to_room() -> void:
	inspect_ctrl.reset(); ghost.clear()
	for act_v in _actor_registry.values():
		if act_v is VSPartActor: (act_v as VSPartActor).set_slot_beacons_for_part(null, "")
	rig.set_inspect_active(false)
	rig.sync_mouse_mode(false, debug_overlay_open)
	if hud != null: hud.set_inspect_mode(false); hud.set_cursor_tooltip("", false)


func _handle_rotate() -> void:
	held.apply_rotate_tween(ghost.rotate_step(feel), feel, self)
	GameEvents.sfx_requested.emit(&"rotate_click", global_position, false, 1.0)


func install_actor_into_slot(host_actor: VSPartActor, slot_id: String, child_actor: VSPartActor) -> CompatibilityResult:
	if host_actor == null or child_actor == null: return CompatibilityResult.fail(Loc.t("NOTIF_MISSING_HOST_CHILD"))
	if not child_actor.is_loose or child_actor == host_actor:
		return CompatibilityResult.fail(Loc.t("PART_ALREADY_INSTALLED"))
	var res := history.execute_command(BuildCommands.InstallPartCommand.new(host_actor.model, slot_id, child_actor.model))
	if res.ok:
		held.stop_hand_motion()
		host_actor.attach_child_actor(slot_id, child_actor, true)
		if held.carried_actor == child_actor:
			held.carried_actor = null
			ism.transition_to(InteractionStateMachine.State.INSPECTING if ism.is_inspecting() else InteractionStateMachine.State.IDLE)
		ghost.clear(); host_actor.set_slot_beacons_for_part(null, "")
		_sync_checklist(); _refresh_inspect_bench_strip(); _update_held_hud()
		var snd := child_actor.part_data.sound_profile.snap_event if child_actor.part_data.sound_profile != null else &"part_snap_medium"
		GameEvents.sfx_requested.emit(snd, host_actor.global_position, true, 1.0); trigger_camera_kick(1.0, -1.0)
	return res


func remove_slot_to_hand(host_actor: VSPartActor, slot_id: String) -> CompatibilityResult:
	if host_actor == null: return CompatibilityResult.fail(Loc.t("NOTIF_NO_HOST"))
	var res := history.execute_command(BuildCommands.RemovePartCommand.new(host_actor.model, slot_id))
	if not res.ok:
		host_actor.play_error_shake(); _emit_error(res.reason); return res
	var detached := host_actor.detach_child_actor(slot_id, world_node, rig.hold_point.global_position)
	if detached != null:
		ghost.yaw_deg = held.pick_up_actor(detached, rig.hold_point, feel, self, ism)
		_refresh_inspect_bench_strip(); _update_held_hud()
	_sync_checklist()
	GameEvents.sfx_requested.emit(&"part_remove", host_actor.global_position, true, 1.0)
	return res


func move_actor_to(actor: VSPartActor, world_pos: Vector3, rot_deg: Vector3) -> CompatibilityResult:
	var res := history.execute_command(BuildCommands.MoveContainerCommand.new(actor.model, world_pos, rot_deg, root_model, connection_graph))
	if res.ok:
		actor.global_position = world_pos; actor.rotation_degrees = rot_deg; actor.visible = true; actor.set_colliders_enabled(true)
		_sync_cables_from_graph(); GameEvents.sfx_requested.emit(&"place_surface", world_pos, true, 0.9)
	return res


func _toggle_actor_panel(actor: VSPartActor) -> void:
	history.execute_command(BuildCommands.TogglePanelCommand.new(actor.model, not actor.model.panel_open))
	actor.sync_panel_visual(true); _sync_inspect_hud_controls()
	GameEvents.sfx_requested.emit(&"panel_slide", actor.global_position, true, 1.0)


func _toggle_active_inspect_panel() -> void:
	var act := _get_active_inspect_actor()
	if act != null and act.part_data.has_access_panel: _toggle_actor_panel(act)


func _toggle_active_inspect_power() -> void:
	var act := _get_active_inspect_actor()
	if act != null and act.part_data.category == PartData.Category.CHASSIS: _toggle_actor_power(act)


func _toggle_actor_power(actor: VSPartActor) -> void:
	if actor == null or actor.model == null: return
	if actor.model.is_powered:
		actor.model.set_powered(false); actor.sync_power_visual()
		_sync_inspect_hud_controls()
		_sync_checklist()
		GameEvents.container_power_changed.emit(actor.model.instance_id, false)
		GameEvents.sfx_requested.emit(&"power_off", actor.global_position, true, 1.0); return
	var errors := CompatibilityEngine.diagnose_boot(actor.model, actor.is_container_energized())
	if errors.is_empty():
		actor.model.set_powered(true); actor.sync_power_visual(); actor.play_power_boot_sequence(); _sync_inspect_hud_controls()
		GameEvents.container_power_changed.emit(actor.model.instance_id, true)
		GameEvents.notification_pushed.emit(Loc.t("NOTIF_POWER_ON_SUCCESS", [actor.part_data.display_name]), "success")
		GameEvents.sfx_requested.emit(&"power_on", actor.global_position, true, 1.0)
		trigger_camera_kick(0.5, 1.0); _sync_checklist()
	else:
		actor.play_error_shake(); _emit_error(errors[0])


func _pick_up_loose_cable(cable: CLCableActor) -> void:
	ghost.yaw_deg = held.pick_up_cable(cable, rig.hold_point, feel, null if ism.is_inspecting() else self, ism, not ism.is_inspecting())
	if ism.is_inspecting(): _refresh_inspect_bench_strip()
	_update_held_hud()


func _place_cable_on_surface_immediate(cable: CLCableActor, pos: Vector3, rot_deg: Vector3) -> void:
	held.place_cable_immediate(cable, world_node, pos, rot_deg)


func _start_cable_routing(start_port: CLPortNode) -> void:
	cables.start_routing(start_port, held.carried_cable, ism); _update_held_hud()


func connect_ports_with_cable(port_a: CLPortNode, port_b: CLPortNode, cable_actor: CLCableActor) -> CompatibilityResult:
	var res := cables.connect_ports(port_a, port_b, cable_actor, ism, "cable")
	if res.ok:
		if held.carried_cable == cable_actor: held.carried_cable = null
		if ism.is_inspecting(): _refresh_inspect_bench_strip()
		if hud != null: hud.set_cable_meter(false)
		held.stop_hand_motion()
		_update_held_hud(); GameEvents.sfx_requested.emit(&"cable_plug_in", port_b.global_position, true, 1.0)
		trigger_camera_kick(0.6, -1.0)
	return res


func _unplug_port_into_hand(port: CLPortNode) -> void:
	var spawned := cables.unplug_port(port)
	if spawned != null:
		spawned.global_position = port.global_position
		_pick_up_loose_cable(spawned)


func undo_last() -> void:
	if cables.routing_start_port != null: _handle_cancel()
	var restoring_part := history.peek_undo() is BuildCommands.RemovePartCommand
	if history.undo():
		if restoring_part: _checklist_flags[4] = true
		_sync_visuals_from_models()
		GameEvents.sfx_requested.emit(&"undo_redo", global_position, false, 0.95); GameEvents.notification_pushed.emit(Loc.t("HISTORY_UNDO"), "info")


func redo_last() -> void:
	if cables.routing_start_port != null: _handle_cancel()
	if history.redo():
		_sync_visuals_from_models()
		GameEvents.sfx_requested.emit(&"undo_redo", global_position, false, 1.05); GameEvents.notification_pushed.emit(Loc.t("HISTORY_REDO"), "info")


func _sync_visuals_from_models() -> void:
	held.sync_actors_from_models(_actor_registry, world_node)
	_sync_cables_from_graph()
	if not held.is_carrying_anything() and ism.current_state == InteractionStateMachine.State.CARRYING:
		ism.transition_to(InteractionStateMachine.State.INSPECTING if ism.is_inspecting() else InteractionStateMachine.State.IDLE)
	_refresh_inspect_bench_strip(); _sync_inspect_hud_controls(); _update_held_hud()


func _sync_cables_from_graph() -> void:
	if cables.sync_visuals_from_graph(held.carried_cable): held.carried_cable = null


func _refresh_all_actors_power() -> void:
	for act_v in _actor_registry.values():
		if is_instance_valid(act_v) and act_v is VSPartActor and act_v.parent_actor == null:
			(act_v as VSPartActor).refresh_downstream_power()
	_sync_checklist()
	_sync_inspect_hud_controls()


func _inspect_rack() -> VSPartActor:
	var actor := _get_active_inspect_actor()
	while actor != null and not actor.part_data.is_rack():
		actor = actor.parent_actor
	return actor


func _return_held_item() -> void:
	if held.carried_cable != null:
		held.place_cable_immediate(held.carried_cable, world_node, held.cable_origin.origin, held.cable_origin.basis.get_euler() * (180.0 / PI))
		held.carried_cable = null
	elif held.carried_actor != null:
		var model := held.carried_actor.model
		held.place_actor_immediate(held.carried_actor, world_node, model.world_position, model.world_rotation_deg)
		held.carried_actor = null
	ghost.clear()
	ism.transition_to(InteractionStateMachine.State.INSPECTING if ism.is_inspecting() else InteractionStateMachine.State.IDLE)


func _on_hud_select_bench_part(item: Node3D) -> void:
	if not is_instance_valid(item) or item.is_queued_for_deletion() or not ism.is_inspecting(): return
	if item == held.carried_actor or item == held.carried_cable: return
	if cables.routing_start_port != null: _handle_cancel()
	_return_held_item()
	if item is CLCableActor:
		_pick_up_loose_cable(item)
		return
	var act := item as VSPartActor
	if act == null or not act.is_loose: return
	ghost.yaw_deg = held.pick_up_actor(act, rig.hold_point, feel, self, ism); _refresh_inspect_bench_strip(); _update_held_hud()


func _get_bench_loose_actors() -> Array[VSPartActor]:
	var active_act := _get_active_inspect_actor()
	var loose: Array[VSPartActor] = []
	if held.carried_actor != null and not held.carried_actor.part_data.is_cable(): loose.append(held.carried_actor)
	for act_v in _actor_registry.values():
		var act := act_v as VSPartActor
		if act != null and is_instance_valid(act) and act.is_loose and act != held.carried_actor and act != active_act and not act.part_data.is_rack() and not act.part_data.is_cable():
			loose.append(act)
	return loose


func _get_active_inspect_actor() -> VSPartActor:
	var active_m := ism.get_active_inspect_container()
	return _actor_registry.get(active_m.instance_id) as VSPartActor if active_m != null else null


func _sync_inspect_hud_controls() -> void:
	if hud == null: return
	var act := _get_active_inspect_actor()
	if act == null or act.part_data == null: hud.update_inspect_controls(false, false, false, false)
	else: hud.update_inspect_controls(act.part_data.has_access_panel, act.model.panel_open, act.part_data.category == PartData.Category.CHASSIS, act.model.is_powered)


func is_idle_for_pause() -> bool:
	return not ism.is_inspecting() and not held.is_carrying_anything() and cables.routing_start_port == null


func _refresh_inspect_bench_strip() -> void:
	if hud == null: return
	hud.set_bench_parts(_get_bench_loose_actors(), held.carried_actor, _get_active_inspect_actor(), loose_coils(), held.carried_cable)


func loose_coils() -> Array[CLCableActor]:
	var coils: Array[CLCableActor] = []
	for node in get_tree().get_nodes_in_group("cl_cable_actors"):
		var coil := node as CLCableActor
		if coil != null and coil.is_loose and coil != held.carried_cable and not coil.is_queued_for_deletion() and world_node.is_ancestor_of(coil):
			coils.append(coil)
	return coils


func _update_held_hud() -> void:
	HudPresenter.update_vs_held_text(hud, held.moving_actor, held.carried_actor, held.carried_cable, cables.routing_start_port)
	if hud != null and ism.is_inspecting() and cables.routing_start_port != null:
		var hint := Loc.t("ROUTE_HINT", [BuildInput.get_action_key_label(&"route_pin"), BuildInput.get_action_key_label(&"route_clear")])
		if _inspect_rack() != null:
			hint += "  ·  " + Loc.t("ROUTE_RACK", [BuildInput.get_action_key_label(&"route_rack"), Loc.t("ROUTE_ON" if cables.channel != null else "ROUTE_OFF")])
		hud.set_held_text(hint)


func _sync_checklist() -> void:
	if hud == null: return
	var server := tutorial_server
	var mounted := server != null and server.parent_actor != null and server.parent_actor.model == root_model
	_checklist_flags[0] = mounted
	_checklist_flags[1] = server != null and server.model.is_slot_occupied("gpu_0")
	_checklist_flags[2] = mounted and server.parent_actor.is_container_energized() and server.is_container_energized()
	_checklist_flags[3] = server != null and server.model.is_powered
	hud.update_checklist(_checklist_flags)
	build_progress_changed.emit(mounted, _checklist_flags[1], _checklist_flags[2], _checklist_flags[3])


func trigger_camera_kick(strength_scale: float = 1.0, vertical_dir: float = -1.0) -> void:
	rig.trigger_kick(feel, strength_scale, vertical_dir)


func _emit_error(reason: String) -> void:
	trigger_camera_kick(0.7, 0.0)
	var fx_pos := held.hovered_actor.global_position if held.hovered_actor != null else (global_position + Vector3(0.0, 1.2, -0.8))
	HudPresenter.emit_error(reason, global_position, fx_pos)
