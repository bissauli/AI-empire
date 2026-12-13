class_name CableLabController
extends CharacterBody3D

const WALK_SPEED := 4.4
const SPRINT_SPEED := 7.0
const GRAVITY := 14.0
const RAY_LENGTH := 4.2
const SAVE_PATH := "user://cable_lab_save.json"

var feel: FeelConfig = null
var graph: ConnectionGraph = null
var world_node: Node3D = null
var hud: VSHUD = null
var dispenser: CLCableDispenser = null

var ism: InteractionStateMachine = InteractionStateMachine.new()
var history: CommandHistory = CommandHistory.new()

var head: Node3D = null
var room_camera: Camera3D = null
var inspect_camera: Camera3D = null
var raycast: RayCast3D = null
var hold_point: Marker3D = null

var carried_cable: CLCableActor = null
var routing_start_port: CLPortNode = null
var routing_preview: CLCableVisual = null

var _hovered_cable: CLCableActor = null
var _hovered_port: CLPortNode = null
var _hovered_station: Node3D = null
var _placement_ghost: Node3D = null
var _placement_yaw_deg: float = 0.0
var _placement_valid: bool = false

var _pitch: float = 0.0
var _orbit_yaw: float = 0.0
var _orbit_pitch: float = 0.25
var _orbit_distance: float = 1.15
var _orbit_pivot: Vector3 = Vector3.ZERO
var _orbit_dragging: bool = false
var _rmb_press_pos: Vector2 = Vector2.ZERO
var _rmb_press_ms: int = 0
var _cam_kick_offset: Vector3 = Vector3.ZERO

var _port_nodes: Dictionary = {}   # "container_id:port_id" -> CLPortNode
var _cable_visuals: Dictionary = {} # cable_id -> CLCableVisual
var _next_cable_uid: int = 1

var debug_overlay_open: bool = false
var catalog_open: bool = false
var _catalog_layer: CanvasLayer = null
var _catalog_list: VBoxContainer = null
var _balance_lbl: Label = null


func _ready() -> void:
	BuildInput.ensure_default_actions()
	if feel == null:
		feel = ResourceLoader.load("res://resources/config/default_feel_config.tres") as FeelConfig
	if feel == null:
		feel = FeelConfig.new()
	history.configure(feel)
	_build_camera_rig()
	_build_quick_catalog_ui()
	if not OS.has_feature("web"):
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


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
	if hud != null:
		hud.bind_callbacks(
			func(_preset: String) -> void: pass,
			func() -> void: undo_last(),
			func() -> void: redo_last(),
			func() -> void: _handle_cancel(),
			func(_act: VSPartActor) -> void: pass
		)
	_refresh_port_registry()
	_update_held_hud()


func register_port_node(port_node: CLPortNode) -> void:
	if port_node == null:
		return
	var key := ConnectionGraph.make_port_key(port_node.container_id, port_node.port_id)
	_port_nodes[key] = port_node


func _refresh_port_registry() -> void:
	_port_nodes.clear()
	for n in get_tree().get_nodes_in_group("cl_port_nodes"):
		if n is CLPortNode:
			register_port_node(n as CLPortNode)


func set_debug_overlay_open(open: bool) -> void:
	debug_overlay_open = open
	_sync_mouse_mode()


func toggle_quick_catalog() -> void:
	catalog_open = not catalog_open
	if _catalog_layer != null:
		_catalog_layer.visible = catalog_open
		if catalog_open:
			_populate_quick_catalog()
	_sync_mouse_mode()


func _sync_mouse_mode() -> void:
	if debug_overlay_open or catalog_open or ism.is_inspecting():
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	elif not OS.has_feature("web"):
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func _build_camera_rig() -> void:
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.72
	col.shape = cap
	col.position = Vector3(0.0, 0.86, 0.0)
	add_child(col)

	head = Node3D.new()
	head.position = Vector3(0.0, 1.56, 0.0)
	add_child(head)

	room_camera = Camera3D.new()
	room_camera.fov = feel.room_fov_deg
	room_camera.near = 0.05
	room_camera.current = true
	head.add_child(room_camera)

	raycast = RayCast3D.new()
	raycast.target_position = Vector3(0.0, 0.0, -RAY_LENGTH)
	raycast.enabled = true
	raycast.collision_mask = 4 | 2 | 1
	raycast.collide_with_areas = false
	raycast.collide_with_bodies = true
	raycast.add_exception(self)
	room_camera.add_child(raycast)

	hold_point = Marker3D.new()
	hold_point.position = Vector3(0.32, -0.24, -0.78)
	room_camera.add_child(hold_point)

	inspect_camera = Camera3D.new()
	inspect_camera.fov = feel.inspect_fov_deg
	inspect_camera.near = 0.03
	inspect_camera.current = false
	add_child(inspect_camera)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_tray"):
		toggle_quick_catalog()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed(&"build_undo"):
		undo_last()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed(&"build_redo"):
		redo_last()
		get_viewport().set_input_as_handled()
		return
	if debug_overlay_open or catalog_open:
		if event.is_action_pressed(&"build_cancel") and catalog_open:
			toggle_quick_catalog()
			get_viewport().set_input_as_handled()
		return

	if ism.is_inspecting():
		_handle_inspect_input(event)
	else:
		_handle_room_input(event)


func _handle_room_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		var mm := event as InputEventMouseMotion
		rotate_y(-mm.relative.x * feel.room_mouse_sensitivity)
		_pitch = clampf(_pitch - mm.relative.y * feel.room_mouse_sensitivity, deg_to_rad(-82.0), deg_to_rad(82.0))
		head.rotation.x = _pitch
		return

	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		if (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT and Input.get_mouse_mode() != Input.MOUSE_MODE_CAPTURED:
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
			get_viewport().set_input_as_handled()
			return

	if event.is_action_pressed(&"build_primary"):
		_room_primary_action()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"build_inspect"):
		_try_enter_inspect()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"build_remove"):
		_try_unplug_hovered_port()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"build_rotate"):
		_placement_yaw_deg = fmod(_placement_yaw_deg + feel.rotate_step_deg, 360.0)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"build_cancel"):
		_handle_cancel()
		get_viewport().set_input_as_handled()


func _handle_inspect_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE:
			if mb.pressed:
				_orbit_dragging = true
				_rmb_press_pos = mb.position
				_rmb_press_ms = Time.get_ticks_msec()
			else:
				var was_drag := _rmb_press_pos.distance_to(mb.position) > 5.0 or (Time.get_ticks_msec() - _rmb_press_ms) > 200
				_orbit_dragging = false
				if mb.button_index == MOUSE_BUTTON_RIGHT and not was_drag:
					_handle_cancel()
			get_viewport().set_input_as_handled()
			return
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_orbit_distance = clampf(_orbit_distance - 0.08, 0.35, 2.2)
			get_viewport().set_input_as_handled()
			return
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_orbit_distance = clampf(_orbit_distance + 0.08, 0.35, 2.2)
			get_viewport().set_input_as_handled()
			return

	if event is InputEventMouseMotion and _orbit_dragging:
		var mm := event as InputEventMouseMotion
		_orbit_yaw -= mm.relative.x * feel.inspect_orbit_sensitivity
		_orbit_pitch = clampf(_orbit_pitch + mm.relative.y * feel.inspect_orbit_sensitivity, deg_to_rad(-25.0), deg_to_rad(75.0))
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed(&"build_primary"):
		_inspect_primary_action()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"build_remove"):
		_try_unplug_hovered_port()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"build_inspect") or (event is InputEventKey and (event as InputEventKey).pressed and (event as InputEventKey).keycode == KEY_ESCAPE):
		_handle_cancel()
		get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	if debug_overlay_open or catalog_open:
		velocity = Vector3.ZERO
		move_and_slide()
		return

	if ism.is_inspecting():
		velocity = Vector3.ZERO
		move_and_slide()
		_update_inspect_mode(delta)
	else:
		_update_room_movement(delta)
		_update_room_targeting()

	if hud != null:
		var need_capture := not ism.is_inspecting() and Input.get_mouse_mode() != Input.MOUSE_MODE_CAPTURED and DisplayServer.get_name() != "headless"
		hud.set_capture_hint_visible(need_capture)

	_cam_kick_offset = _cam_kick_offset.lerp(Vector3.ZERO, clampf(delta * 18.0, 0.0, 1.0))
	if room_camera != null:
		room_camera.position = _cam_kick_offset

	_update_routing_preview_and_tension()


func _update_room_movement(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	var input_dir := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	var forward := -global_transform.basis.z
	var right := global_transform.basis.x
	var move_dir := (right * input_dir.x - forward * input_dir.y).normalized()
	var speed := SPRINT_SPEED if Input.is_action_pressed(&"sprint") else WALK_SPEED
	if move_dir != Vector3.ZERO:
		velocity.x = move_dir.x * speed
		velocity.z = move_dir.z * speed
	else:
		velocity.x = lerpf(velocity.x, 0.0, 12.0 * delta)
		velocity.z = lerpf(velocity.z, 0.0, 12.0 * delta)
	move_and_slide()


func _update_room_targeting() -> void:
	var col: Object = raycast.get_collider() if raycast.is_colliding() else null
	var hit_pos: Vector3 = raycast.get_collision_point() if raycast.is_colliding() else Vector3.ZERO
	var hit_norm: Vector3 = raycast.get_collision_normal() if raycast.is_colliding() else Vector3.UP

	var next_cable: CLCableActor = col.get_meta("cl_cable_actor") as CLCableActor if (col != null and col.has_meta("cl_cable_actor")) else null
	var next_port: CLPortNode = col as CLPortNode if col is CLPortNode else null
	_hovered_station = col.get_meta("cl_station") as Node3D if (col != null and col.has_meta("cl_station")) else null

	if _hovered_cable != next_cable:
		if _hovered_cable != null and is_instance_valid(_hovered_cable):
			_hovered_cable.set_hovered(false)
		_hovered_cable = next_cable
		if _hovered_cable != null and carried_cable == null:
			_hovered_cable.set_hovered(true)
	_hovered_port = next_port

	if carried_cable != null and routing_start_port == null and raycast.is_colliding() and hit_norm.y > 0.55 and next_port == null and not (col != null and col.has_meta("cl_dispenser")):
		_update_surface_ghost(hit_pos)
	else:
		_clear_placement_ghost()

	_update_port_beacons(_hovered_port)
	_update_room_prompt(col, hit_norm)


func _update_surface_ghost(hit_pos: Vector3) -> void:
	if carried_cable == null or carried_cable.cable_data == null or world_node == null:
		return
	if _placement_ghost == null:
		_placement_ghost = Node3D.new()
		var mi := MeshInstance3D.new()
		var bm := CylinderMesh.new()
		bm.top_radius = 0.075
		bm.bottom_radius = 0.075
		bm.height = 0.025
		mi.mesh = bm
		mi.position = Vector3(0.0, 0.015, 0.0)
		mi.material_override = CableMaterialCache.get_mat(Color(0.22, 0.96, 0.52, 0.45), 0.0, 0.4, true, 0.9)
		_placement_ghost.add_child(mi)
		world_node.add_child(_placement_ghost)
	_placement_ghost.global_position = hit_pos
	_placement_ghost.rotation_degrees = Vector3(0.0, _placement_yaw_deg, 0.0)
	_placement_ghost.visible = true
	_placement_valid = true


func _clear_placement_ghost() -> void:
	if _placement_ghost != null:
		_placement_ghost.queue_free()
		_placement_ghost = null
	_placement_valid = false


func _update_port_beacons(targeted: CLPortNode) -> void:
	if carried_cable == null or carried_cable.cable_data == null:
		for pn_v in get_tree().get_nodes_in_group("cl_port_nodes"):
			if pn_v is CLPortNode:
				(pn_v as CLPortNode).set_beacon_mode("off")
		return

	var cdata := carried_cable.cable_data
	for pn_v in get_tree().get_nodes_in_group("cl_port_nodes"):
		var pn := pn_v as CLPortNode
		if pn == null or pn.port_data == null:
			continue
		if routing_start_port == null:
			if not pn.is_occupied() and (cdata.connector_a.mates_with_port(pn.port_data).ok or cdata.connector_b.mates_with_port(pn.port_data).ok):
				pn.set_beacon_mode("targeted" if pn == targeted else "available")
			elif pn == targeted:
				pn.set_beacon_mode("incompatible")
			else:
				pn.set_beacon_mode("off")
		else:
			var dist := routing_start_port.get_plug_global_position().distance_to(pn.get_plug_global_position())
			var check: Dictionary = graph.validate_connection(
				cdata,
				routing_start_port.container_id, routing_start_port.port_id,
				pn.container_id, pn.port_id,
				dist
			)
			var res := check["result"] as CompatibilityResult
			if res.ok:
				pn.set_beacon_mode("targeted" if pn == targeted else "available")
			elif dist > cdata.length_m and pn == targeted:
				pn.set_beacon_mode("too_far")
			elif pn == targeted and pn != routing_start_port:
				pn.set_beacon_mode("incompatible")
			else:
				pn.set_beacon_mode("off")


func _update_room_prompt(col: Object, hit_norm: Vector3) -> void:
	if hud == null:
		return
	var prompt := ""
	if routing_start_port != null and carried_cable != null:
		if _hovered_port != null:
			var dist := routing_start_port.get_plug_global_position().distance_to(_hovered_port.get_plug_global_position())
			var check: Dictionary = graph.validate_connection(
				carried_cable.cable_data,
				routing_start_port.container_id, routing_start_port.port_id,
				_hovered_port.container_id, _hovered_port.port_id,
				dist
			)
			var res := check["result"] as CompatibilityResult
			prompt = ("[LMB] Connect to %s (%.2fm / %.2fm)" % [_hovered_port.port_data.display_name, dist, carried_cable.cable_data.length_m]) if res.ok else res.reason
		else:
			prompt = "Aim at a highlighted port [LMB]  |  [RMB / Esc] Return cable to hand"
	elif carried_cable != null:
		if _hovered_port != null:
			if _hovered_port.is_occupied():
				prompt = "%s  |  [X] Unplug" % _hovered_port.get_tooltip_text()
			else:
				prompt = "[LMB] Start %s at %s" % [carried_cable.cable_data.display_name, _hovered_port.port_data.display_name]
		elif raycast.is_colliding() and hit_norm.y > 0.55 and _placement_valid:
			prompt = "[LMB] Place %s here  |  [R] Rotate" % carried_cable.cable_data.display_name
	else:
		if col != null and col.has_meta("cl_dispenser"):
			var act_str := str(col.get_meta("cl_dispenser_action"))
			if act_str == "dispense" and dispenser != null and dispenser.get_selected_cable() != null:
				var sel := dispenser.get_selected_cable()
				prompt = "[LMB] Buy %s ($%d)" % [sel.display_name, sel.price]
			else:
				prompt = "[LMB] %s" % str(col.get_meta("cl_dispenser_label"))
		elif _hovered_port != null:
			prompt = _hovered_port.get_tooltip_text() + ("  |  [X] Unplug" if _hovered_port.is_occupied() else "  |  [F] Close-Up")
		elif _hovered_cable != null:
			prompt = "[LMB] Pick up %s (%.2fm)" % [_hovered_cable.cable_data.display_name, _hovered_cable.cable_data.length_m]
		elif _hovered_station != null:
			prompt = "[F] Close-Up Inspect %s" % _hovered_station.name
	hud.set_room_prompt(prompt, "")


func _room_primary_action() -> void:
	var col: Object = raycast.get_collider() if raycast.is_colliding() else null
	var hit_pos: Vector3 = raycast.get_collision_point() if raycast.is_colliding() else Vector3.ZERO
	var hit_norm: Vector3 = raycast.get_collision_normal() if raycast.is_colliding() else Vector3.UP

	# 1. Finish cable routing
	if routing_start_port != null and carried_cable != null and _hovered_port != null:
		var res := connect_ports(routing_start_port, _hovered_port, carried_cable)
		if not res.ok:
			_emit_error(res.reason)
		return

	# 2. Start cable routing
	if carried_cable != null and _hovered_port != null:
		if _hovered_port.is_occupied():
			_emit_error("%s is already occupied." % _hovered_port.port_data.display_name)
			return
		var ca := carried_cable.cable_data.connector_a
		var cb := carried_cable.cable_data.connector_b
		var ra := ca.mates_with_port(_hovered_port.port_data)
		var rb := cb.mates_with_port(_hovered_port.port_data)
		if not ra.ok and not rb.ok:
			_emit_error(ra.reason)
			return
		start_cable_routing(_hovered_port)
		return

	# 3. Place carried cable onto surface
	if carried_cable != null:
		if raycast.is_colliding() and hit_norm.y > 0.55 and _placement_valid:
			place_cable_on_surface(carried_cable, hit_pos, Vector3(0.0, _placement_yaw_deg, 0.0))
			carried_cable = null
			_clear_placement_ghost()
			ism.transition_to(InteractionStateMachine.State.IDLE)
			_update_held_hud()
		else:
			_emit_error("Aim at a clear bench or floor surface to place the cable.")
		return

	# 4. Dispenser buttons
	if col != null and col.has_meta("cl_dispenser"):
		var disp := col.get_meta("cl_dispenser") as CLCableDispenser
		var act := str(col.get_meta("cl_dispenser_action"))
		if disp != null:
			if act == "prev":
				disp.cycle_selection(-1)
			elif act == "next":
				disp.cycle_selection(1)
			elif act == "dispense":
				disp.dispense_selected(world_node)
		return

	# 5. Pick up loose cable
	if _hovered_cable != null:
		pick_up_cable(_hovered_cable)


func _try_unplug_hovered_port() -> void:
	if _hovered_port != null and _hovered_port.is_occupied() and carried_cable == null:
		unplug_port_into_hand(_hovered_port)


func _try_enter_inspect() -> void:
	if _hovered_station == null and _hovered_port == null:
		return
	var target_pos := _hovered_port.global_position if _hovered_port != null else (_hovered_station.global_position + Vector3(0.0, 0.9, 0.0))
	_orbit_pivot = target_pos
	_orbit_yaw = global_rotation.y
	_orbit_pitch = 0.22
	_orbit_distance = 0.95
	ism.transition_to(InteractionStateMachine.State.INSPECTING)
	inspect_camera.global_transform = room_camera.global_transform
	room_camera.current = false
	inspect_camera.current = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if hud != null:
		hud.set_inspect_mode(true, _hovered_station.name if _hovered_station != null else "PORT INSPECT")


func _update_inspect_mode(delta: float) -> void:
	var pan_y := Input.get_axis(&"move_back", &"move_forward")
	if absf(pan_y) > 0.01:
		_orbit_pivot.y = clampf(_orbit_pivot.y + pan_y * delta * 0.9, 0.15, 2.1)

	var horiz := cos(_orbit_pitch) * _orbit_distance
	var offset := Vector3(sin(_orbit_yaw) * horiz, sin(_orbit_pitch) * _orbit_distance, cos(_orbit_yaw) * horiz)
	var cam_pos := _orbit_pivot + offset
	var target_tf := Transform3D(Transform3D(Basis.IDENTITY, cam_pos).looking_at(_orbit_pivot, Vector3.UP).basis, cam_pos)
	inspect_camera.global_transform = inspect_camera.global_transform.interpolate_with(target_tf, clampf(delta * 14.0, 0.0, 1.0))

	var mp := get_viewport().get_mouse_position()
	var orig := inspect_camera.project_ray_origin(mp)
	var dir := inspect_camera.project_ray_normal(mp)
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(orig, orig + dir * 4.5, 4))
	_hovered_port = hit["collider"] as CLPortNode if (not hit.is_empty() and hit["collider"] is CLPortNode) else null
	_update_port_beacons(_hovered_port)
	if hud != null:
		if _hovered_port != null:
			hud.set_cursor_tooltip(_hovered_port.get_tooltip_text(), false)
		else:
			hud.set_cursor_tooltip("Aim at a port  |  RMB-Drag: Orbit  |  Esc: Exit", false)


func _inspect_primary_action() -> void:
	if routing_start_port != null and carried_cable != null and _hovered_port != null:
		var res := connect_ports(routing_start_port, _hovered_port, carried_cable)
		if not res.ok:
			_emit_error(res.reason)
		return
	if carried_cable != null and _hovered_port != null:
		if _hovered_port.is_occupied():
			_emit_error("%s is already occupied." % _hovered_port.port_data.display_name)
			return
		start_cable_routing(_hovered_port)
		return
	if _hovered_port != null and _hovered_port.is_occupied() and carried_cable == null:
		unplug_port_into_hand(_hovered_port)


func _handle_cancel() -> void:
	if routing_start_port != null:
		cancel_cable_routing()
		_update_held_hud()
		return
	if ism.is_inspecting():
		inspect_camera.current = false
		room_camera.current = true
		ism.force_reset_to_idle()
		if hud != null:
			hud.set_inspect_mode(false)
			hud.set_cursor_tooltip("", false)
		_sync_mouse_mode()
		_update_held_hud()


func pick_up_cable(actor: CLCableActor) -> void:
	if actor == null:
		return
	carried_cable = actor
	actor.set_hovered(false)
	actor.set_collider_enabled(false)
	actor.reparent(hold_point)
	actor.position = Vector3.ZERO
	actor.rotation = Vector3.ZERO
	ism.transition_to(InteractionStateMachine.State.CARRYING, {"cable": actor})
	_update_held_hud()


func place_cable_on_surface(actor: CLCableActor, world_pos: Vector3, rot_deg: Vector3) -> void:
	if actor == null or world_node == null:
		return
	if actor.get_parent() != world_node:
		actor.reparent(world_node)
	actor.global_position = world_pos
	actor.rotation_degrees = rot_deg
	actor.visible = true
	actor.set_collider_enabled(true)
	actor.play_settle_bounce()
	GameEvents.vfx_requested.emit(&"place_dust", world_pos, Vector3.UP)


func start_cable_routing(start_port: CLPortNode) -> void:
	routing_start_port = start_port
	carried_cable.visible = false
	routing_preview = CLCableVisual.new()
	routing_preview.configure(carried_cable.cable_data, feel)
	if world_node != null:
		world_node.add_child(routing_preview)
	ism.transition_to(InteractionStateMachine.State.ROUTING_CABLE)
	_update_held_hud()


func cancel_cable_routing() -> void:
	routing_start_port = null
	if routing_preview != null:
		routing_preview.queue_free()
		routing_preview = null
	if carried_cable != null:
		carried_cable.visible = true
	if hud != null:
		hud.set_cable_meter(false)


func _update_routing_preview_and_tension() -> void:
	if routing_start_port == null or routing_preview == null or carried_cable == null or carried_cable.cable_data == null:
		return
	var start_pos := routing_start_port.get_plug_global_position()
	var hold_dist := start_pos.distance_to(hold_point.global_position)
	var end_pos := _hovered_port.get_plug_global_position() if _hovered_port != null else hold_point.global_position
	var dist := start_pos.distance_to(end_pos)
	var max_len := carried_cable.cable_data.length_m
	var margin := feel.cable_overstretch_unplug_margin_m if feel != null else 0.15

	# User Decision #2: auto-unplug safely back to hand if pulled beyond physical length + margin
	if hold_dist > max_len + margin or (_hovered_port == null and dist > max_len + margin):
		cancel_cable_routing()
		ism.transition_to(InteractionStateMachine.State.CARRYING)
		_update_held_hud()
		_emit_error("Cable overstretched (> %.2fm) — unplugged back to hand." % max_len)
		return

	routing_preview.update_endpoints(start_pos, end_pos, true, dist > max_len)
	if hud != null:
		hud.set_cable_meter(true, dist, max_len, _hovered_port != null and dist <= max_len)


func connect_ports(port_a: CLPortNode, port_b: CLPortNode, cable_actor: CLCableActor) -> CompatibilityResult:
	if port_a == null or port_b == null or cable_actor == null or cable_actor.cable_data == null:
		return CompatibilityResult.fail("Missing port or cable.")
	var dist := port_a.get_plug_global_position().distance_to(port_b.get_plug_global_position())
	var cid := "cl_cable_%d" % _next_cable_uid
	_next_cable_uid += 1
	var edge := ConnectionGraph.CableEdge.create(
		cid,
		cable_actor.cable_data.id,
		port_a.container_id, port_a.port_id,
		port_b.container_id, port_b.port_id,
		false,
		cable_actor.cable_data.length_m
	)
	var cmd := BuildCommands.ConnectGraphCableCommand.new(graph, edge, cable_actor.cable_data, dist)
	var res := history.execute_command(cmd)
	if res.ok:
		cancel_cable_routing()
		if carried_cable == cable_actor:
			carried_cable = null
		cable_actor.queue_free()
		_sync_visuals_from_graph()
		ism.transition_to(InteractionStateMachine.State.INSPECTING if ism.is_inspecting() else InteractionStateMachine.State.IDLE)
		_update_held_hud()
		_cam_kick_offset = Vector3(0.0, -feel.camera_kick_strength * 0.6, feel.camera_kick_strength * 0.25)
	return res


func unplug_port_into_hand(port: CLPortNode) -> void:
	if port == null or not (port.connected_visual is CLCableVisual):
		return
	var vis := port.connected_visual as CLCableVisual
	if vis.edge == null:
		return
	var cdata := vis.cable_data
	var cmd := BuildCommands.DisconnectGraphCableCommand.new(graph, vis.edge.cable_id)
	var res := history.execute_command(cmd)
	if res.ok:
		_sync_visuals_from_graph()
		if cdata != null and world_node != null:
			var actor := CLCableActor.new()
			actor.setup(cdata)
			world_node.add_child(actor)
			pick_up_cable(actor)


func undo_last() -> void:
	if history.undo():
		_sync_visuals_from_graph()
		GameEvents.notification_pushed.emit("Undid action", "info")


func redo_last() -> void:
	if history.redo():
		_sync_visuals_from_graph()
		GameEvents.notification_pushed.emit("Redid action", "info")


func save_lab() -> Error:
	var err := BuildSerializer.save_graph_to_file(graph, SAVE_PATH)
	if err == OK:
		GameEvents.notification_pushed.emit("Saved Cable Lab connections!", "success")
	return err


func load_lab() -> bool:
	if BuildSerializer.load_graph_from_file(SAVE_PATH, graph):
		_sync_visuals_from_graph()
		GameEvents.notification_pushed.emit("Loaded Cable Lab connections!", "success")
		return true
	GameEvents.notification_pushed.emit("No saved Cable Lab found yet (press F5 first).", "warning")
	return false


func _sync_visuals_from_graph() -> void:
	if graph == null:
		return
	var active_ids := {}
	for e in graph.edges:
		active_ids[e.cable_id] = true
		if not _cable_visuals.has(e.cable_id):
			var pa := _port_nodes.get(e.from_key()) as CLPortNode
			var pb := _port_nodes.get(e.to_key()) as CLPortNode
			var cdata := PartRegistry.get_cable_data(e.cable_data_id)
			if pa != null and pb != null and cdata != null:
				var vis := CLCableVisual.new()
				vis.configure(cdata, feel)
				if world_node != null:
					world_node.add_child(vis)
				vis.attach_ports(pa, pb, e)
				_cable_visuals[e.cable_id] = vis

	for cid_v in _cable_visuals.keys().duplicate():
		if not active_ids.has(str(cid_v)):
			var vis := _cable_visuals[cid_v] as CLCableVisual
			_cable_visuals.erase(cid_v)
			if vis != null and is_instance_valid(vis):
				vis.detach_and_free()

	for pn_v in _port_nodes.values():
		var pn := pn_v as CLPortNode
		if pn != null:
			pn.sync_from_graph()


func _update_held_hud() -> void:
	if hud == null:
		return
	if routing_start_port != null and carried_cable != null:
		hud.set_held_text("Routing %s (%.2fm) from %s  |  [RMB / Esc] Cancel" % [carried_cable.cable_data.display_name, carried_cable.cable_data.length_m, routing_start_port.port_data.display_name])
	elif carried_cable != null:
		hud.set_held_text("Carrying: %s (%.2fm)  |  [LMB] Plug / Place  [Tab] Quick Catalog" % [carried_cable.cable_data.display_name, carried_cable.cable_data.length_m])
	else:
		hud.set_held_text("[Tab] Quick Cable Catalog  |  [F] Close-Up Port Inspect  |  [F3] Tune Feel")


func _emit_error(reason: String) -> void:
	GameEvents.notification_pushed.emit(reason, "warning")
	GameEvents.sfx_requested.emit(&"error_reject", global_position, false, 1.0)
	if feel != null and feel.camera_feedback_enabled:
		_cam_kick_offset = Vector3(0.0, 0.0, feel.camera_kick_strength * 0.7)
	var fx_pos := _hovered_port.global_position if _hovered_port != null else (global_position + Vector3(0.0, 1.2, -0.8))
	GameEvents.vfx_requested.emit(&"error_flash", fx_pos, Vector3.UP)


func _build_quick_catalog_ui() -> void:
	_catalog_layer = CanvasLayer.new()
	_catalog_layer.layer = 25
	_catalog_layer.visible = false
	add_child(_catalog_layer)

	var bg := PanelContainer.new()
	bg.set_anchors_preset(Control.PRESET_CENTER)
	bg.offset_left = -280
	bg.offset_right = 280
	bg.offset_top = -240
	bg.offset_bottom = 240
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.08, 0.12, 0.94)
	sb.border_color = Color(0.28, 0.76, 1.0, 0.85)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(12)
	bg.add_theme_stylebox_override("panel", sb)
	_catalog_layer.add_child(bg)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	bg.add_child(vb)

	var hdr := HBoxContainer.new()
	vb.add_child(hdr)
	var title := Label.new()
	title.text = "QUICK CABLE CATALOG [Tab]"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_color_override("font_color", Color(0.32, 0.94, 1.0))
	hdr.add_child(title)

	_balance_lbl = Label.new()
	_balance_lbl.add_theme_color_override("font_color", Color(0.35, 0.98, 0.55))
	hdr.add_child(_balance_lbl)

	var close_b := Button.new()
	close_b.text = "X"
	close_b.pressed.connect(toggle_quick_catalog)
	hdr.add_child(close_b)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(scroll)

	_catalog_list = VBoxContainer.new()
	_catalog_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_catalog_list.add_theme_constant_override("separation", 5)
	scroll.add_child(_catalog_list)


func _populate_quick_catalog() -> void:
	if _catalog_list == null:
		return
	if _balance_lbl != null:
		_balance_lbl.text = "Balance: $%.0f  " % GameState.money
	for c in _catalog_list.get_children():
		c.queue_free()

	for cab in PartRegistry.get_all_cables():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		_catalog_list.add_child(row)

		var lbl := Label.new()
		lbl.text = "%s  (%.2fm | %s)" % [cab.display_name, cab.length_m, cab.rating_label]
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 12)
		row.add_child(lbl)

		var buy_b := Button.new()
		buy_b.text = "Buy $%d" % cab.price
		var target_cab := cab
		buy_b.pressed.connect(func() -> void:
			if dispenser != null:
				dispenser.select_cable_by_id(target_cab.id)
				dispenser.dispense_selected(world_node)
				_balance_lbl.text = "Balance: $%.0f  " % GameState.money
		)
		row.add_child(buy_b)
