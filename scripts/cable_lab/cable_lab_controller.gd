class_name CableLabController
extends CharacterBody3D

const RAY_LENGTH := 4.2
const SAVE_PATH := "user://cable_lab_save.json"
var save_path: String = SAVE_PATH

var feel: FeelConfig = null
var graph: ConnectionGraph = null
var world_node: Node3D = null
var hud: VSHUD = null
var dispenser: CLCableDispenser = null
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
var quick_catalog: CLQuickCatalogUI = CLQuickCatalogUI.new()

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
var carried_cable: CLCableActor:
	get: return held.carried_cable
	set(v): held.carried_cable = v
var routing_start_port: CLPortNode:
	get: return cables.routing_start_port
var _port_nodes: Dictionary:
	get: return cables.port_registry
var catalog_open: bool:
	get: return quick_catalog.catalog_open

var _hovered_port: CLPortNode = null
var _hovered_station: Node3D = null


func _ready() -> void:
	BuildInput.ensure_default_actions()
	if feel == null:
		feel = ResourceLoader.load("res://resources/config/default_feel_config.tres") as FeelConfig
	if feel == null:
		feel = FeelConfig.new()
	history.configure(feel)
	rig.build(self, feel, RAY_LENGTH, Vector3(0.32, -0.24, -0.78))
	quick_catalog.build(self, toggle_quick_catalog, _on_catalog_buy)
	rig.sync_mouse_mode(false, false)
	inspect_ctrl.cancel_requested.connect(_handle_cancel)
	inspect_ctrl.primary_requested.connect(_inspect_primary_action)
	inspect_ctrl.remove_requested.connect(_try_unplug_hovered_port)
	inspect_ctrl.focus_or_exit_requested.connect(_handle_cancel)
	cables.overstretch_unplugged.connect(func(max_len_m: float) -> void:
		_update_held_hud()
		_emit_error(Loc.t("NOTIF_OVERSTRETCH", [max_len_m]))
	)


func setup(
	p_world: Node3D,
	p_graph: ConnectionGraph,
	p_hud: VSHUD,
	p_dispenser: CLCableDispenser,
	p_feel: FeelConfig = null
) -> void:
	world_node = p_world
	graph = p_graph
	hud = p_hud
	dispenser = p_dispenser
	if p_feel != null:
		feel = p_feel
		history.configure(feel)
	cables.configure(world_node, graph, history, feel, false)
	if hud != null:
		hud.bind_callbacks(
			func(_preset: String) -> void: pass,
			func() -> void: undo_last(),
			func() -> void: redo_last(),
			func() -> void: _handle_cancel(),
			func(_act: VSPartActor) -> void: pass
		)
	cables.refresh_ports_from_tree(get_tree())
	_update_held_hud()


func register_port_node(port_node: CLPortNode) -> void:
	if port_node != null:
		cables.register_port(port_node.container_id, port_node.port_id, port_node)


func set_debug_overlay_open(open: bool) -> void:
	debug_overlay_open = open
	rig.sync_mouse_mode(ism.is_inspecting(), debug_overlay_open or quick_catalog.catalog_open)


func toggle_quick_catalog() -> void:
	quick_catalog.toggle()
	rig.sync_mouse_mode(ism.is_inspecting(), debug_overlay_open or quick_catalog.catalog_open)


func _on_catalog_buy(cable_id: String) -> void:
	if dispenser != null:
		dispenser.select_cable_by_id(cable_id)
		dispenser.dispense_selected(world_node)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_tray"):
		toggle_quick_catalog(); get_viewport().set_input_as_handled(); return
	if event.is_action_pressed(&"build_undo"):
		undo_last(); get_viewport().set_input_as_handled(); return
	if event.is_action_pressed(&"build_redo"):
		redo_last(); get_viewport().set_input_as_handled(); return
	if debug_overlay_open or quick_catalog.catalog_open:
		if event.is_action_pressed(&"build_cancel") and quick_catalog.catalog_open:
			toggle_quick_catalog(); get_viewport().set_input_as_handled()
		return
	if ism.is_inspecting():
		if inspect_ctrl.handle_input(event, feel, false, false):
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
		_try_enter_inspect(); get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"build_remove"):
		_try_unplug_hovered_port(); get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"build_rotate"):
		ghost.rotate_step(feel); get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"build_cancel"):
		_handle_cancel(); get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	var frozen := debug_overlay_open or quick_catalog.catalog_open
	movement.step(self, delta, frozen or ism.is_inspecting())
	if frozen:
		return
	if ism.is_inspecting():
		_update_inspect_mode(delta)
	else:
		_update_room_targeting()
	HudPresenter.update_capture_hint(hud, ism.is_inspecting(), frozen)
	rig.update_feedback(delta, false, ism.is_inspecting(), velocity.length())
	cables.update_preview_and_tension(held.carried_cable, _hovered_port, rig.hold_point, hud, ism)


func _update_room_targeting() -> void:
	var hit := targeting.sample_room_hit(rig.raycast)
	held.update_hover(null, hit.cable, false)
	_hovered_port = hit.port
	_hovered_station = hit.station
	if held.carried_cable != null and cables.routing_start_port == null and hit.is_colliding and hit.normal.y > 0.55 and hit.port == null and not hit.is_dispenser:
		ghost.update_cable_surface_ghost(world_node, held.carried_cable, hit.point)
	else:
		ghost.clear()
	var cdata := held.carried_cable.cable_data if held.carried_cable != null else null
	targeting.update_port_beacons(get_tree(), graph, cdata, cables.routing_start_port, _hovered_port, true)
	HudPresenter.update_cl_room_prompt(hud, hit, held.carried_cable, cables.routing_start_port, graph, dispenser, ghost.is_valid)


func _room_primary_action() -> void:
	var hit := targeting.sample_room_hit(rig.raycast)
	if cables.routing_start_port != null and held.carried_cable != null and _hovered_port != null:
		var res := connect_ports(cables.routing_start_port, _hovered_port, held.carried_cable)
		if not res.ok: _emit_error(res.reason)
		return
	if held.carried_cable != null and _hovered_port != null:
		if _hovered_port.is_occupied():
			_emit_error("%s is already occupied." % _hovered_port.port_data.display_name); return
		var ca := held.carried_cable.cable_data.connector_a
		var cb := held.carried_cable.cable_data.connector_b
		var ra := ca.mates_with_port(_hovered_port.port_data)
		if not ra.ok and not cb.mates_with_port(_hovered_port.port_data).ok:
			_emit_error(ra.reason); return
		start_cable_routing(_hovered_port); return
	if held.carried_cable != null:
		if hit.is_colliding and hit.normal.y > 0.55 and ghost.is_valid:
			place_cable_on_surface(held.carried_cable, hit.point, Vector3(0.0, ghost.yaw_deg, 0.0))
			held.carried_cable = null; ghost.clear()
			ism.transition_to(InteractionStateMachine.State.IDLE); _update_held_hud()
		else:
			_emit_error("Aim at a clear bench or floor surface to place the cable.")
		return
	if hit.is_dispenser and hit.collider != null:
		var disp := hit.collider.get_meta("cl_dispenser") as CLCableDispenser
		var act := str(hit.collider.get_meta("cl_dispenser_action"))
		if disp != null:
			if act == "prev": disp.cycle_selection(-1)
			elif act == "next": disp.cycle_selection(1)
			elif act == "dispense": disp.dispense_selected(world_node)
		return
	if hit.cable != null:
		pick_up_cable(hit.cable)


func _try_unplug_hovered_port() -> void:
	if _hovered_port != null and _hovered_port.is_occupied() and held.carried_cable == null:
		unplug_port_into_hand(_hovered_port)


func _try_enter_inspect() -> void:
	if _hovered_station == null and _hovered_port == null:
		return
	var target_pos := _hovered_port.global_position if _hovered_port != null else (_hovered_station.global_position + Vector3(0.0, 0.9, 0.0))
	inspect_ctrl.enter_pivot(target_pos, global_rotation.y)
	ism.transition_to(InteractionStateMachine.State.INSPECTING)
	rig.set_inspect_active(true, true)
	rig.sync_mouse_mode(true, debug_overlay_open or quick_catalog.catalog_open)
	if hud != null:
		hud.set_inspect_mode(true, _hovered_station.name if _hovered_station != null else "PORT INSPECT")


func _update_inspect_mode(delta: float) -> void:
	inspect_ctrl.update_pivot_camera(delta, rig.inspect_camera)
	var space := get_world_3d().direct_space_state
	_hovered_port = targeting.sample_inspect_port(rig.inspect_camera, get_viewport().get_mouse_position(), space)
	var cdata := held.carried_cable.cable_data if held.carried_cable != null else null
	targeting.update_port_beacons(get_tree(), graph, cdata, cables.routing_start_port, _hovered_port, true)
	if hud != null:
		hud.set_cursor_tooltip(_hovered_port.get_tooltip_text() if _hovered_port != null else "Aim at a port  |  RMB-Drag: Orbit  |  Esc: Exit", false)


func _inspect_primary_action() -> void:
	if cables.routing_start_port != null and held.carried_cable != null and _hovered_port != null:
		var res := connect_ports(cables.routing_start_port, _hovered_port, held.carried_cable)
		if not res.ok: _emit_error(res.reason)
		return
	if held.carried_cable != null and _hovered_port != null:
		if _hovered_port.is_occupied(): _emit_error("%s is already occupied." % _hovered_port.port_data.display_name)
		else: start_cable_routing(_hovered_port)
		return
	if _hovered_port != null and _hovered_port.is_occupied() and held.carried_cable == null:
		unplug_port_into_hand(_hovered_port)


func _handle_cancel() -> void:
	if cables.routing_start_port != null:
		cancel_cable_routing(); _update_held_hud(); return
	if ism.is_inspecting():
		inspect_ctrl.reset()
		rig.set_inspect_active(false)
		ism.force_reset_to_idle()
		if hud != null:
			hud.set_inspect_mode(false); hud.set_cursor_tooltip("", false)
		rig.sync_mouse_mode(false, debug_overlay_open or quick_catalog.catalog_open)
		_update_held_hud()


func pick_up_cable(actor: CLCableActor) -> void:
	if actor == null: return
	ghost.yaw_deg = held.pick_up_cable(actor, rig.hold_point, feel, self, ism, false)
	_update_held_hud()


func place_cable_on_surface(actor: CLCableActor, world_pos: Vector3, rot_deg: Vector3) -> void:
	held.place_cable_immediate(actor, world_node, world_pos, rot_deg)


func start_cable_routing(start_port: CLPortNode) -> void:
	cables.start_routing(start_port, held.carried_cable, ism); _update_held_hud()


func cancel_cable_routing() -> void:
	cables.cancel_routing(held.carried_cable, hud)
	if ism.current_state == InteractionStateMachine.State.ROUTING_CABLE:
		ism.step_back()


func connect_ports(port_a: CLPortNode, port_b: CLPortNode, cable_actor: CLCableActor) -> CompatibilityResult:
	var res := cables.connect_ports(port_a, port_b, cable_actor, ism, "cl_cable")
	if res.ok:
		if held.carried_cable == cable_actor: held.carried_cable = null
		if hud != null: hud.set_cable_meter(false)
		_update_held_hud(); rig.trigger_kick(feel, 0.6, -1.0)
	return res


func unplug_port_into_hand(port: CLPortNode) -> void:
	var spawned := cables.unplug_port(port)
	if spawned != null: pick_up_cable(spawned)


func undo_last() -> void:
	if history.undo():
		_sync_visuals_from_graph(); GameEvents.notification_pushed.emit(Loc.t("HISTORY_UNDO"), "info")


func redo_last() -> void:
	if history.redo():
		_sync_visuals_from_graph(); GameEvents.notification_pushed.emit(Loc.t("HISTORY_REDO"), "info")


func save_lab() -> Error:
	var err := BuildSerializer.save_graph_to_file(graph, save_path)
	if err == OK: GameEvents.notification_pushed.emit(Loc.t("LAB_SAVED"), "success")
	return err


func load_lab() -> bool:
	if BuildSerializer.load_graph_from_file(save_path, graph):
		history.clear()
		if cables.routing_start_port != null: cancel_cable_routing()
		cables.clear_visuals()
		_update_held_hud()
		_sync_visuals_from_graph(); GameEvents.notification_pushed.emit(Loc.t("LAB_LOADED"), "success")
		return true
	GameEvents.notification_pushed.emit(Loc.t("LAB_LOAD_ERROR"), "warning")
	return false


func _sync_visuals_from_graph() -> void:
	if cables.sync_visuals_from_graph(held.carried_cable): held.carried_cable = null


func is_idle_for_pause() -> bool:
	return not ism.is_inspecting() and not held.is_carrying_anything() and cables.routing_start_port == null


func _update_held_hud() -> void:
	HudPresenter.update_cl_held_text(hud, held.carried_cable, cables.routing_start_port)


func _emit_error(reason: String) -> void:
	rig.trigger_kick(feel, 0.5, 0.0)
	var fx_pos := _hovered_port.global_position if _hovered_port != null else (global_position + Vector3(0.0, 1.2, -0.8))
	HudPresenter.emit_error(reason, global_position, fx_pos)
