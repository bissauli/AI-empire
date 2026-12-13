class_name VSBuildController
extends CharacterBody3D

const WALK_SPEED := 4.4
const SPRINT_SPEED := 7.0
const GRAVITY := 14.0
const RAY_LENGTH := 4.0

var feel: FeelConfig = null
var root_model: ContainerModel = null
var connection_graph: ConnectionGraph = null
var world_node: Node3D = null
var hud: VSHUD = null

var ism: InteractionStateMachine = InteractionStateMachine.new()
var history: CommandHistory = CommandHistory.new()

var head: Node3D = null
var room_camera: Camera3D = null
var inspect_camera: Camera3D = null
var raycast: RayCast3D = null
var hold_point: Marker3D = null

var carried_actor: VSPartActor = null
var carried_cable: CLCableActor = null
var moving_actor: VSPartActor = null
var routing_start_port: CLPortNode = null
var routing_preview_cable: CLCableVisual = null

var _hovered_actor: VSPartActor = null
var _hovered_cable: CLCableActor = null
var _hovered_port: CLPortNode = null
var _snapped_slot: BuildSlot = null
var _snapped_slot_result: CompatibilityResult = null
var _placement_ghost: Node3D = null
var _placement_ghost_id: String = ""
var _placement_yaw_deg: float = 0.0
var _placement_valid: bool = false
var _placement_reason: String = ""

var _pitch: float = 0.0
var _orbit_yaw: float = 0.0
var _orbit_pitch: float = 0.25
var _orbit_distance: float = 1.2
var _orbit_pivot_y: float = 0.8
var _orbit_dragging: bool = false
var _rmb_press_pos: Vector2 = Vector2.ZERO
var _rmb_press_ms: int = 0
var _cam_blend_tween: Tween = null

var _actor_registry: Dictionary = {} # instance_id (String) -> VSPartActor
var _cable_visuals: Dictionary = {}  # cable_id (String) -> CLCableVisual
var _port_registry: Dictionary = {}  # "container_id:port_id" -> CLPortNode
var _dropped_cable_actors: Dictionary = {} # cable_id (String) -> CLCableActor
var _next_cable_uid: int = 1
var _checklist_flags: Array[bool] = [false, false, false, false, false]
var debug_overlay_open: bool = false
var _cam_kick_offset: Vector3 = Vector3.ZERO
var _sway_time: float = 0.0


## Undoable command for placing a loose actor onto a world surface.
class PlaceLooseActorCommand extends BuildCommand:
	var controller: VSBuildController
	var actor: VSPartActor
	var target_pos: Vector3
	var target_rot_deg: Vector3
	var _prev_pos: Vector3 = Vector3.ZERO
	var _prev_rot_deg: Vector3 = Vector3.ZERO

	func _init(p_ctrl: VSBuildController, p_actor: VSPartActor, p_pos: Vector3, p_rot: Vector3) -> void:
		controller = p_ctrl
		actor = p_actor
		target_pos = p_pos
		target_rot_deg = p_rot
		var pname := actor.part_data.display_name if actor != null and actor.part_data != null else "Part"
		label = "Place %s" % pname

	func execute() -> CompatibilityResult:
		if controller == null or actor == null:
			return CompatibilityResult.fail("Missing actor to place.")
		_prev_pos = actor.model.world_position
		_prev_rot_deg = actor.model.world_rotation_deg
		controller._place_actor_on_surface_immediate(actor, target_pos, target_rot_deg)
		return CompatibilityResult.success()

	func undo() -> bool:
		if controller == null or actor == null:
			return false
		controller._place_actor_on_surface_immediate(actor, _prev_pos, _prev_rot_deg)
		return true


## Undoable command for placing a loose coiled cable onto a world surface.
class PlaceLooseCableCommand extends BuildCommand:
	var controller: VSBuildController
	var cable_actor: CLCableActor
	var target_pos: Vector3
	var target_rot_deg: Vector3
	var _prev_pos: Vector3 = Vector3.ZERO
	var _prev_rot_deg: Vector3 = Vector3.ZERO

	func _init(p_ctrl: VSBuildController, p_cable: CLCableActor, p_pos: Vector3, p_rot: Vector3) -> void:
		controller = p_ctrl
		cable_actor = p_cable
		target_pos = p_pos
		target_rot_deg = p_rot
		var cname := cable_actor.cable_data.display_name if cable_actor != null and cable_actor.cable_data != null else "Cable"
		label = "Place %s" % cname

	func execute() -> CompatibilityResult:
		if controller == null or cable_actor == null:
			return CompatibilityResult.fail("Missing cable to place.")
		_prev_pos = cable_actor.global_position
		_prev_rot_deg = cable_actor.rotation_degrees
		controller._place_cable_on_surface_immediate(cable_actor, target_pos, target_rot_deg)
		return CompatibilityResult.success()

	func undo() -> bool:
		if controller == null or cable_actor == null:
			return false
		controller._place_cable_on_surface_immediate(cable_actor, _prev_pos, _prev_rot_deg)
		return true


func _ready() -> void:
	BuildInput.ensure_default_actions()
	if feel == null:
		feel = ResourceLoader.load("res://resources/config/default_feel_config.tres") as FeelConfig
	if feel == null:
		feel = FeelConfig.new()
	history.configure(feel)
	_build_camera_rig()
	if not OS.has_feature("web"):
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func setup(p_world: Node3D, p_root_model: ContainerModel, p_hud: VSHUD, p_feel: FeelConfig = null, p_graph: ConnectionGraph = null) -> void:
	world_node = p_world
	root_model = p_root_model
	hud = p_hud
	connection_graph = p_graph if p_graph != null else ConnectionGraph.new()
	if p_feel != null:
		feel = p_feel
		history.configure(feel)
	if hud != null:
		hud.bind_callbacks(
			func(preset: String) -> void: set_inspect_view_preset(preset),
			func() -> void: undo_last(),
			func() -> void: redo_last(),
			func() -> void: _handle_cancel(),
			func(act: VSPartActor) -> void: _on_hud_select_bench_part(act)
		)
		hud.bind_inspect_actions(
			func() -> void: _toggle_active_inspect_panel(),
			func() -> void: _toggle_active_inspect_power()
		)


func set_debug_overlay_open(open: bool) -> void:
	debug_overlay_open = open
	if open:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	else:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE if ism.is_inspecting() else Input.MOUSE_MODE_CAPTURED)


func clear_transient_state() -> void:
	_cancel_cable_routing()
	_clear_placement_ghost()
	carried_actor = null
	carried_cable = null
	moving_actor = null
	_hovered_actor = null
	_hovered_cable = null
	_hovered_port = null
	_snapped_slot = null
	_snapped_slot_result = null
	for cv_v in _cable_visuals.values():
		var cv := cv_v as CLCableVisual
		if cv != null and is_instance_valid(cv):
			cv.detach_and_free()
	_cable_visuals.clear()
	_dropped_cable_actors.clear()
	_actor_registry.clear()
	_port_registry.clear()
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
		var port := actor.ports[cid_v] as CLPortNode
		if port != null:
			_port_registry[ConnectionGraph.make_port_key(actor.model.instance_id, str(cid_v))] = port


func register_root_port(container_id: String, connector_id: String, port: CLPortNode) -> void:
	if port != null:
		if connection_graph != null and port.graph != connection_graph:
			port.bind_graph(connection_graph)
		_port_registry[ConnectionGraph.make_port_key(container_id, connector_id)] = port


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
	raycast.collision_mask = 2 | 4 | 1 # 1=world, 2=actors, 4=ports
	raycast.collide_with_areas = false
	raycast.collide_with_bodies = true
	raycast.add_exception(self)
	room_camera.add_child(raycast)

	hold_point = Marker3D.new()
	hold_point.position = Vector3(0.32, -0.24, -0.82)
	room_camera.add_child(hold_point)

	inspect_camera = Camera3D.new()
	inspect_camera.fov = feel.inspect_fov_deg
	inspect_camera.near = 0.03
	inspect_camera.current = false
	add_child(inspect_camera)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_help") and hud != null:
		hud.toggle_checklist()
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

	if debug_overlay_open:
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
		_try_enter_inspect_from_room()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"build_remove"):
		_room_remove_or_pickup_container()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"build_rotate"):
		_handle_rotate()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"build_cancel"):
		_handle_cancel()
		get_viewport().set_input_as_handled()


func _handle_inspect_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"view_preset_1"):
		set_inspect_view_preset("front")
		get_viewport().set_input_as_handled()
		return
	elif event.is_action_pressed(&"view_preset_2"):
		set_inspect_view_preset("interior")
		get_viewport().set_input_as_handled()
		return
	elif event.is_action_pressed(&"view_preset_3"):
		set_inspect_view_preset("rear")
		get_viewport().set_input_as_handled()
		return
	elif event.is_action_pressed(&"view_preset_4"):
		set_inspect_view_preset("top")
		get_viewport().set_input_as_handled()
		return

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
			_orbit_distance = clampf(_orbit_distance - 0.10, 0.35, 2.60)
			get_viewport().set_input_as_handled()
			return
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_orbit_distance = clampf(_orbit_distance + 0.10, 0.35, 2.60)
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
		_inspect_remove_shortcut()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"build_rotate"):
		_handle_rotate()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"build_inspect"):
		_inspect_focus_or_exit()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and (event as InputEventKey).pressed and (event as InputEventKey).keycode == KEY_ESCAPE:
		_handle_cancel()
		get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	if debug_overlay_open:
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
	_cam_kick_offset = _cam_kick_offset.lerp(Vector3.ZERO, clampf(delta * 18.0, 0.0, 1.0))
	if room_camera != null:
		room_camera.position = _cam_kick_offset
	if hold_point != null:
		var holding_vis := (carried_actor != null and carried_actor.visible) or (carried_cable != null and carried_cable.visible)
		if holding_vis and not ism.is_inspecting():
			_sway_time += delta * (6.0 if velocity.length() > 0.3 else 1.8)
			var amp := 0.008 if velocity.length() > 0.3 else 0.0025
			hold_point.position = Vector3(0.32 + cos(_sway_time * 0.5) * amp * 0.5, -0.24 + sin(_sway_time) * amp, -0.82)
		else:
			hold_point.position = Vector3(0.32, -0.24, -0.82)
	if hud != null:
		var need_capture := not ism.is_inspecting() and not debug_overlay_open and Input.get_mouse_mode() != Input.MOUSE_MODE_CAPTURED and DisplayServer.get_name() != "headless"
		hud.set_capture_hint_visible(need_capture)
	_update_routing_preview()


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

	var next_actor: VSPartActor = null
	var next_cable: CLCableActor = null
	var next_port: CLPortNode = null
	if col is CLPortNode:
		next_port = col as CLPortNode
	elif col != null and col.has_meta("cl_cable_actor"):
		next_cable = col.get_meta("cl_cable_actor") as CLCableActor
	elif col != null and col.has_meta("vs_actor"):
		next_actor = col.get_meta("vs_actor") as VSPartActor
	elif col != null and col.has_meta("vs_panel_actor"):
		next_actor = col.get_meta("vs_panel_actor") as VSPartActor
	elif col != null and col.has_meta("vs_power_actor"):
		next_actor = col.get_meta("vs_power_actor") as VSPartActor

	if _hovered_actor != next_actor:
		if _hovered_actor != null and is_instance_valid(_hovered_actor):
			_hovered_actor.set_hovered(false)
		_hovered_actor = next_actor
		if _hovered_actor != null and carried_actor == null and carried_cable == null and moving_actor == null:
			_hovered_actor.set_hovered(true)
			GameEvents.sfx_requested.emit(&"hover_tick", _hovered_actor.global_position, false, 1.0)
	if _hovered_cable != next_cable:
		if _hovered_cable != null and is_instance_valid(_hovered_cable):
			_hovered_cable.set_hovered(false)
		_hovered_cable = next_cable
		if _hovered_cable != null and carried_actor == null and carried_cable == null and moving_actor == null:
			_hovered_cable.set_hovered(true)
			GameEvents.sfx_requested.emit(&"hover_tick", _hovered_cable.global_position, false, 1.0)
	_hovered_port = next_port

	# Update placement ghost for carried item, carried cable, or moving container
	var ghost_actor := moving_actor if moving_actor != null else carried_actor
	if ghost_actor != null and routing_start_port == null and raycast.is_colliding() and hit_norm.y > 0.55 and next_port == null:
		_update_surface_ghost(ghost_actor, hit_pos)
	elif carried_cable != null and routing_start_port == null and raycast.is_colliding() and hit_norm.y > 0.55 and next_port == null:
		_update_cable_surface_ghost(carried_cable, hit_pos)
	else:
		_clear_placement_ghost()

	# Update port beacons when holding a cable
	_update_port_beacons(next_port, next_actor)

	# Update HUD prompt & red disconnect warning
	_update_room_hud_prompt(col, next_port, next_actor, next_cable, hit_norm)


func _update_surface_ghost(actor: VSPartActor, hit_pos: Vector3) -> void:
	if actor == null or actor.part_data == null:
		return
	var pid := actor.part_data.id
	if _placement_ghost == null or _placement_ghost_id != pid:
		_clear_placement_ghost()
		_placement_ghost_id = pid
		_placement_ghost = VSGreyboxMesh.build_part_visual(actor.part_data)
		if world_node != null:
			world_node.add_child(_placement_ghost)

	var placed_pos := hit_pos
	if actor.part_data.category == PartData.Category.GPU:
		placed_pos.y += actor.part_data.bounds_size.y * 0.5
	_placement_ghost.global_position = placed_pos
	_placement_ghost.rotation_degrees = Vector3(0.0, _placement_yaw_deg, 0.0)
	_placement_ghost.visible = true

	var check := _check_surface_clearance(actor, placed_pos)
	_placement_valid = check.ok
	_placement_reason = check.reason
	VSGreyboxMesh.apply_ghost_material(
		_placement_ghost,
		Color(0.22, 0.96, 0.52) if _placement_valid else Color(0.98, 0.24, 0.24),
		0.45
	)


func _check_surface_clearance(actor: VSPartActor, world_pos: Vector3) -> CompatibilityResult:
	if not actor.part_data.placeable_on_surface:
		return CompatibilityResult.fail("Cannot place this on a surface.")
	var shape := BoxShape3D.new()
	shape.size = actor.part_data.bounds_size * 0.88
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(
		Basis.from_euler(Vector3(0.0, deg_to_rad(_placement_yaw_deg), 0.0)),
		world_pos + actor.part_data.bounds_offset + Vector3(0.0, 0.015, 0.0)
	)
	query.collision_mask = 2 # other actors
	var hits := get_world_3d().direct_space_state.intersect_shape(query, 4)
	for h in hits:
		var collider: Object = h.get("collider")
		if collider == actor.body or collider == actor.panel_picker or collider == actor.power_btn_picker:
			continue
		if collider != null and collider.has_meta("vs_actor"):
			var other := collider.get_meta("vs_actor") as VSPartActor
			if other != null and other != actor:
				return CompatibilityResult.fail("Blocked by %s." % other.part_data.display_name)
	return CompatibilityResult.success()


func _update_cable_surface_ghost(cable_actor: CLCableActor, hit_pos: Vector3) -> void:
	if cable_actor == null or cable_actor.cable_data == null:
		return
	var gid := "cable_" + cable_actor.cable_data.id
	if _placement_ghost == null or _placement_ghost_id != gid:
		_clear_placement_ghost()
		_placement_ghost_id = gid
		var g_pd := PartData.new()
		g_pd.id = gid
		g_pd.category = PartData.Category.CABLE
		g_pd.base_color = cable_actor.cable_data.jacket_color
		g_pd.accent_color = cable_actor.cable_data.connector_a.accent_color if cable_actor.cable_data.connector_a != null else Color(0.95, 0.62, 0.12)
		_placement_ghost = VSGreyboxMesh.build_part_visual(g_pd)
		if world_node != null:
			world_node.add_child(_placement_ghost)

	_placement_ghost.global_position = hit_pos
	_placement_ghost.rotation_degrees = Vector3(0.0, _placement_yaw_deg, 0.0)
	_placement_ghost.visible = true
	_placement_valid = true
	_placement_reason = ""
	VSGreyboxMesh.apply_ghost_material(_placement_ghost, Color(0.22, 0.96, 0.52), 0.45)


func _update_port_beacons(hovered_port: CLPortNode, hovered_actor: VSPartActor) -> void:
	var holding_cable := carried_cable != null and carried_cable.cable_data != null
	if not holding_cable:
		for n in get_tree().get_nodes_in_group("cl_port_nodes"):
			if n is CLPortNode:
				(n as CLPortNode).set_beacon_mode("off")
		return

	var cdata := carried_cable.cable_data
	var resolved := hovered_port
	if resolved == null and hovered_actor != null:
		resolved = hovered_actor.get_best_open_port_for_cable(cdata, routing_start_port)

	for n in get_tree().get_nodes_in_group("cl_port_nodes"):
		var p := n as CLPortNode
		if p == null or p.port_data == null:
			continue
		if routing_start_port == null:
			var mates_a := cdata.connector_a != null and cdata.connector_a.mates_with_port(p.port_data).ok
			var mates_b := cdata.connector_b != null and cdata.connector_b.mates_with_port(p.port_data).ok
			if (mates_a or mates_b) and not p.is_occupied():
				p.set_beacon_mode("targeted" if p == resolved else "available")
			else:
				p.set_beacon_mode("off")
		else:
			if connection_graph == null:
				p.set_beacon_mode("off")
				continue
			var dist := routing_start_port.get_plug_global_position().distance_to(p.get_plug_global_position())
			var check := connection_graph.validate_connection(
				cdata,
				routing_start_port.container_id, routing_start_port.port_id,
				p.container_id, p.port_id,
				dist
			)
			var res := check.get("result") as CompatibilityResult
			if res != null and res.ok:
				p.set_beacon_mode("targeted" if p == resolved else "available")
			elif dist > cdata.length_m and not p.is_occupied() and p.container_id != routing_start_port.container_id:
				var unlimited := cdata.can_bridge_ports(routing_start_port.port_data, p.port_data, 0.0)
				var u_res := unlimited.get("result") as CompatibilityResult
				p.set_beacon_mode("too_far" if (u_res != null and u_res.ok) else "off")
			else:
				p.set_beacon_mode("off")


func _update_room_hud_prompt(col: Object, port: CLPortNode, actor: VSPartActor, cable: CLCableActor, hit_norm: Vector3) -> void:
	if hud == null:
		return
	var prompt := ""
	var warn := ""

	if moving_actor != null:
		if raycast.is_colliding() and hit_norm.y > 0.55:
			prompt = "[LMB] Place %s here  |  [R] Rotate  |  [RMB] Cancel" % moving_actor.part_data.display_name if _placement_valid else _placement_reason
		else:
			prompt = "Aim at floor or workbench to place %s  |  [RMB] Cancel" % moving_actor.part_data.display_name
		hud.set_room_prompt(prompt, "")
		return

	if routing_start_port != null and carried_cable != null and carried_cable.cable_data != null:
		var target := port
		if target == null and actor != null:
			target = actor.get_best_open_port_for_cable(carried_cable.cable_data, routing_start_port)
		if target != null and connection_graph != null:
			var d := routing_start_port.get_plug_global_position().distance_to(target.get_plug_global_position())
			var check := connection_graph.validate_connection(
				carried_cable.cable_data,
				routing_start_port.container_id, routing_start_port.port_id,
				target.container_id, target.port_id,
				d
			)
			var res := check.get("result") as CompatibilityResult
			prompt = ("[LMB] Plug into %s (%.1fm / %.1fm)" % [target.port_data.display_name, d, carried_cable.cable_data.length_m]) if (res != null and res.ok) else res.reason
		else:
			prompt = "Aim at a glowing port [LMB]  |  [RMB / Esc] Return cable to hand"
		hud.set_room_prompt(prompt, "")
		return

	if carried_cable != null and carried_cable.cable_data != null:
		if port != null:
			if port.is_occupied():
				prompt = "%s occupied  |  [X] Unplug" % port.port_data.display_name
			else:
				prompt = "[LMB] Start %s from %s" % [carried_cable.cable_data.display_name, port.port_data.display_name]
		elif raycast.is_colliding() and hit_norm.y > 0.55 and _placement_ghost != null:
			prompt = "[LMB] Place %s here  |  [R] Rotate" % carried_cable.cable_data.display_name
		hud.set_room_prompt(prompt, "")
		return

	if carried_actor != null:
		if raycast.is_colliding() and hit_norm.y > 0.55 and _placement_ghost != null:
			prompt = ("[LMB] Place %s here  |  [R] Rotate" % carried_actor.part_data.display_name) if _placement_valid else _placement_reason
		hud.set_room_prompt(prompt, "")
		return

	# Empty hands
	if col != null and col.has_meta("vs_power_actor"):
		var pa := col.get_meta("vs_power_actor") as VSPartActor
		if pa != null and (not pa.is_loose or pa.has_connected_cables()):
			prompt = "[LMB] Power %s  |  [F] Inspect" % ("OFF" if pa.model.is_powered else "ON")
			hud.set_room_prompt(prompt, warn)
			return
	if col != null and col.has_meta("vs_panel_actor"):
		var pan := col.get_meta("vs_panel_actor") as VSPartActor
		if pan != null:
			prompt = "[LMB] Open Lid  |  [F] Inspect  |  [X] Move"
			if pan.has_connected_cables():
				warn = "Warning: Picking up now will disconnect plugged-in cables."
	elif port != null:
		if port.is_occupied():
			prompt = "%s  |  [X] Unplug Cable" % port.get_tooltip_text()
		else:
			prompt = port.get_tooltip_text()
	elif cable != null and cable.cable_data != null:
		prompt = "[LMB] Pick up %s (%.1fm)" % [cable.cable_data.display_name, cable.cable_data.length_m]
	elif actor != null:
		if actor.part_data.is_rack():
			prompt = "[F] Inspect / Build %s  |  [X] Move Rack" % actor.part_data.display_name
			if actor.has_connected_cables():
				warn = "Warning: Picking up now will disconnect plugged-in cables."
		elif actor.part_data.is_container and actor.is_loose:
			prompt = "[LMB] Pick up %s  |  [F] Inspect Inside  |  [X] Move" % actor.part_data.display_name
			if actor.has_connected_cables():
				warn = "Warning: Picking up now will disconnect plugged-in cables."
		elif actor.part_data.is_container:
			prompt = "[F] Inspect Inside %s  |  [X] Move" % actor.part_data.display_name
			if actor.has_connected_cables():
				warn = "Warning: Picking up now will disconnect plugged-in cables."
		else:
			prompt = "[LMB] Pick up %s" % actor.part_data.display_name

	hud.set_room_prompt(prompt, warn)


func _room_primary_action() -> void:
	var col: Object = raycast.get_collider() if raycast.is_colliding() else null
	var hit_pos: Vector3 = raycast.get_collision_point() if raycast.is_colliding() else Vector3.ZERO
	var hit_norm: Vector3 = raycast.get_collision_normal() if raycast.is_colliding() else Vector3.UP

	# 1. Moving a container
	if moving_actor != null:
		if raycast.is_colliding() and hit_norm.y > 0.55 and _placement_valid:
			move_actor_to(moving_actor, hit_pos, Vector3(0.0, _placement_yaw_deg, 0.0))
			moving_actor = null
			_clear_placement_ghost()
			ism.transition_to(InteractionStateMachine.State.IDLE)
			_update_held_hud()
		else:
			_emit_error(_placement_reason if not _placement_reason.is_empty() else "Aim at a clear floor or workbench surface.")
		return

	# 2. Cable routing finish
	if routing_start_port != null and carried_cable != null:
		var target := _hovered_port
		if target == null and _hovered_actor != null:
			target = _hovered_actor.get_best_open_port_for_cable(carried_cable.cable_data, routing_start_port)
		if target != null:
			var res := connect_ports_with_cable(routing_start_port, target, carried_cable)
			if not res.ok:
				_emit_error(res.reason)
			return

	# 3. Cable routing start (only if directly aiming at a port)
	if carried_cable != null:
		var start_p := _hovered_port
		if start_p != null:
			if start_p.is_occupied():
				_emit_error("%s is already occupied." % start_p.port_data.display_name)
				return
			_start_cable_routing(start_p)
			return
		if raycast.is_colliding() and hit_norm.y > 0.55 and _placement_valid:
			var cmd_cab := PlaceLooseCableCommand.new(self, carried_cable, hit_pos, Vector3(0.0, _placement_yaw_deg, 0.0))
			history.execute_command(cmd_cab)
			carried_cable = null
			_clear_placement_ghost()
			ism.transition_to(InteractionStateMachine.State.IDLE)
			_update_held_hud()
			GameEvents.sfx_requested.emit(&"place_surface", hit_pos, true, 1.0)
		else:
			_emit_error("Aim at a port or a clear horizontal surface.")
		return

	# 4. Place carried part on any valid horizontal surface
	if carried_actor != null:
		if raycast.is_colliding() and hit_norm.y > 0.55 and _placement_valid:
			var placed_pos := hit_pos
			if carried_actor.part_data.category == PartData.Category.GPU:
				placed_pos.y += carried_actor.part_data.bounds_size.y * 0.5
			var cmd := PlaceLooseActorCommand.new(self, carried_actor, placed_pos, Vector3(0.0, _placement_yaw_deg, 0.0))
			history.execute_command(cmd)
			carried_actor = null
			_clear_placement_ghost()
			ism.transition_to(InteractionStateMachine.State.IDLE)
			_update_held_hud()
			GameEvents.sfx_requested.emit(&"place_surface", placed_pos, true, 1.0)
		else:
			_emit_error(_placement_reason if not _placement_reason.is_empty() else "Aim at a clear floor or workbench surface.")
		return

	# 5. Empty hands interactions
	if col != null and col.has_meta("vs_power_actor"):
		var pa := col.get_meta("vs_power_actor") as VSPartActor
		if pa != null and (not pa.is_loose or pa.has_connected_cables()):
			_toggle_actor_power(pa)
			return
	if col != null and col.has_meta("vs_panel_actor"):
		var pan := col.get_meta("vs_panel_actor") as VSPartActor
		if pan != null:
			_toggle_actor_panel(pan)
		return
	var target_actor := _hovered_actor
	if target_actor == null and col != null:
		if col.has_meta("vs_actor"):
			target_actor = col.get_meta("vs_actor") as VSPartActor
		elif col.has_meta("vs_power_actor"):
			target_actor = col.get_meta("vs_power_actor") as VSPartActor
		elif col.has_meta("vs_panel_actor"):
			target_actor = col.get_meta("vs_panel_actor") as VSPartActor
	if target_actor != null and target_actor.is_loose and not target_actor.part_data.is_rack():
		if target_actor.has_connected_cables():
			# Realistic cable unplug when picking up a wired loose server via LMB
			var cmd := BuildCommands.MoveContainerCommand.new(target_actor.model, target_actor.global_position, target_actor.rotation_degrees, root_model, connection_graph)
			history.execute_command(cmd)
			_sync_cables_from_graph()
		_pick_up_loose_actor(target_actor)
		return
	if _hovered_cable != null and _hovered_cable.is_loose:
		_pick_up_loose_cable(_hovered_cable)


func _room_remove_or_pickup_container() -> void:
	if carried_actor != null or carried_cable != null or moving_actor != null or routing_start_port != null:
		return
	if _hovered_port != null and _hovered_port.is_occupied():
		_unplug_port_into_hand(_hovered_port)
		return
	if _hovered_actor != null and _hovered_actor.part_data.is_container:
		moving_actor = _hovered_actor
		_placement_yaw_deg = moving_actor.rotation_degrees.y
		moving_actor.visible = false
		moving_actor.set_colliders_enabled(false)
		ism.transition_to(InteractionStateMachine.State.CARRYING, {"moving": moving_actor})
		_update_held_hud()
		GameEvents.sfx_requested.emit(&"pickup_heavy", moving_actor.global_position, true, 1.0)


func _try_enter_inspect_from_room() -> void:
	if moving_actor != null or routing_start_port != null:
		return
	if _hovered_actor != null and _hovered_actor.part_data.is_container:
		enter_inspect_actor(_hovered_actor)


func enter_inspect_actor(actor: VSPartActor) -> void:
	if actor == null or actor.model == null:
		return
	var was_inspecting := ism.is_inspecting()
	ism.enter_inspect(actor.model)
	_orbit_dragging = false
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	if actor.part_data.is_rack():
		_orbit_yaw = actor.global_rotation.y + 0.15
		_orbit_pitch = 0.18
		_orbit_distance = 1.65
		_orbit_pivot_y = 0.85
	else:
		_orbit_yaw = actor.global_rotation.y + 0.35
		_orbit_pitch = 0.45
		_orbit_distance = 0.85
		_orbit_pivot_y = actor.part_data.bounds_size.y * 0.5

	if not was_inspecting:
		inspect_camera.global_transform = room_camera.global_transform
	room_camera.current = false
	inspect_camera.current = true
	_blend_inspect_camera(actor)

	if hud != null:
		hud.set_inspect_mode(true, actor.part_data.display_name)
		_refresh_inspect_bench_strip()
		_sync_inspect_hud_controls()
	_update_held_hud()


func _blend_inspect_camera(actor: VSPartActor) -> void:
	if actor == null or not is_inside_tree():
		return
	if _cam_blend_tween != null and _cam_blend_tween.is_valid():
		_cam_blend_tween.kill()
	var target_tf := _compute_inspect_camera_transform(actor)
	_cam_blend_tween = create_tween()
	_cam_blend_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_cam_blend_tween.tween_property(inspect_camera, "global_transform", target_tf, feel.camera_blend_duration_s)


func _compute_inspect_camera_transform(actor: VSPartActor) -> Transform3D:
	var pivot := actor.global_position + Vector3(0.0, _orbit_pivot_y, 0.0)
	var horiz := cos(_orbit_pitch) * _orbit_distance
	var offset := Vector3(sin(_orbit_yaw) * horiz, sin(_orbit_pitch) * _orbit_distance, cos(_orbit_yaw) * horiz)
	var pos := pivot + offset
	var basis := Transform3D(Basis.IDENTITY, pos).looking_at(pivot, Vector3.UP).basis
	return Transform3D(basis, pos)


func set_inspect_view_preset(preset_name: String) -> void:
	var active_model := ism.get_active_inspect_container()
	var actor := _actor_registry.get(active_model.instance_id) as VSPartActor if active_model != null else null
	if actor == null:
		return
	var yaw_base := actor.global_rotation.y
	match preset_name:
		"front":
			_orbit_yaw = yaw_base
			_orbit_pitch = 0.16
		"interior":
			_orbit_yaw = yaw_base + 0.35
			_orbit_pitch = 0.48
		"rear":
			_orbit_yaw = yaw_base + PI
			_orbit_pitch = 0.16
		"top":
			_orbit_yaw = yaw_base
			_orbit_pitch = 1.15
	_blend_inspect_camera(actor)


func _update_inspect_mode(delta: float) -> void:
	var active_model := ism.get_active_inspect_container()
	var actor := _actor_registry.get(active_model.instance_id) as VSPartActor if active_model != null else null
	if actor == null:
		ism.force_reset_to_idle()
		_exit_inspect_to_room()
		return

	# Tall rack vertical elevator pan with W/S
	var pan_y := Input.get_axis(&"move_back", &"move_forward")
	if absf(pan_y) > 0.01:
		var max_h := actor.part_data.bounds_size.y if actor.part_data != null else 1.8
		_orbit_pivot_y = clampf(_orbit_pivot_y + pan_y * delta * 1.1, 0.12, maxf(0.25, max_h - 0.12))

	if _cam_blend_tween == null or not _cam_blend_tween.is_valid():
		var target_tf := _compute_inspect_camera_transform(actor)
		inspect_camera.global_transform = inspect_camera.global_transform.interpolate_with(target_tf, clampf(delta * 14.0, 0.0, 1.0))

	_update_inspect_hover_and_snap(actor, delta)


func _update_inspect_hover_and_snap(actor: VSPartActor, delta: float = 0.016) -> void:
	_snapped_slot = null
	_snapped_slot_result = null
	_hovered_port = null
	if carried_actor == null or carried_actor.part_data.is_cable():
		_clear_placement_ghost()

	var mouse_pos := get_viewport().get_mouse_position()
	var origin := inspect_camera.project_ray_origin(mouse_pos)
	var dir := inspect_camera.project_ray_normal(mouse_pos)
	var space := get_world_3d().direct_space_state

	# 1. If carrying a non-cable part: magnetic slot snapping
	if carried_actor != null:
		var q8 := PhysicsRayQueryParameters3D.create(origin, origin + dir * 4.5, 8)
		var hit8 := space.intersect_ray(q8)
		var best_slot: BuildSlot = null
		if not hit8.is_empty() and hit8["collider"].has_meta("vs_slot_actor") and hit8["collider"].get_meta("vs_slot_actor") == actor:
			var sid := str(hit8["collider"].get_meta("vs_slot_id"))
			best_slot = actor.slots.get(sid) as BuildSlot
		else:
			# Screen-space magnetic pull fallback (FS-3.2)
			var best_px := feel.inspect_snap_screen_px
			for s_v in actor.slots.values():
				var bs := s_v as BuildSlot
				if bs == null or bs.is_occupied():
					continue
				var sp := inspect_camera.unproject_position(bs.get_snap_global_transform().origin)
				var d_px := sp.distance_to(mouse_pos)
				if d_px < best_px:
					best_px = d_px
					best_slot = bs

		if best_slot != null:
			_snapped_slot = best_slot
			_snapped_slot_result = CompatibilityEngine.can_install_in_slot(actor.model, best_slot.slot_id, carried_actor.part_data)
			actor.set_slot_beacons_for_part(carried_actor.part_data, best_slot.slot_id)
			_show_slot_ghost(best_slot, carried_actor.part_data, _snapped_slot_result.ok, delta)
			if hud != null:
				if _snapped_slot_result.ok:
					hud.set_cursor_tooltip("[+] [LMB] Install %s into %s" % [carried_actor.part_data.display_name, best_slot.display_name], false)
				else:
					hud.set_cursor_tooltip("[!] " + _snapped_slot_result.reason, true)
			return
		else:
			_clear_placement_ghost()
			actor.set_slot_beacons_for_part(carried_actor.part_data, "")
			if hud != null:
				hud.set_cursor_tooltip("Aim at a highlighted slot on %s" % actor.part_data.display_name, false)
			return

	actor.set_slot_beacons_for_part(null, "")

	# 2. Check cable ports (layer 4)
	var q4 := PhysicsRayQueryParameters3D.create(origin, origin + dir * 4.5, 4)
	var hit4 := space.intersect_ray(q4)
	if not hit4.is_empty() and hit4["collider"] is CLPortNode:
		_hovered_port = hit4["collider"] as CLPortNode
		if hud != null:
			if carried_cable != null:
				hud.set_cursor_tooltip("[LMB] %s %s" % ["Plug into" if routing_start_port != null else "Start cable at", _hovered_port.port_data.display_name], false)
			elif _hovered_port.is_occupied():
				hud.set_cursor_tooltip("[LMB / X] Unplug %s" % _hovered_port.port_data.display_name, false)
			else:
				hud.set_cursor_tooltip(_hovered_port.get_tooltip_text(), false)
		return

	# 3. Check panel / power button / mounted child / loose bench part (layers 8 | 2)
	var q_all := PhysicsRayQueryParameters3D.create(origin, origin + dir * 4.5, 8 | 2)
	var hit := space.intersect_ray(q_all)
	if not hit.is_empty():
		var col: Object = hit["collider"]
		if col.has_meta("vs_power_actor"):
			var pa := col.get_meta("vs_power_actor") as VSPartActor
			if hud != null and pa != null:
				hud.set_cursor_tooltip("[LMB] Power %s" % ("OFF" if pa.model.is_powered else "ON"), false)
			return
		if col.has_meta("vs_panel_actor"):
			if hud != null:
				hud.set_cursor_tooltip("[LMB] Open Access Lid", false)
			return
		if col.has_meta("vs_actor"):
			var ha := col.get_meta("vs_actor") as VSPartActor
			if ha != null and ha != actor:
				if ha.is_loose:
					if hud != null:
						hud.set_cursor_tooltip("[LMB] Pick up %s" % ha.part_data.display_name, false)
					return
				elif ha.parent_actor == actor:
					if hud != null:
						var extra := "  |  [F] Inspect Inside" if ha.part_data.is_container else ""
						hud.set_cursor_tooltip("[LMB] Remove %s%s" % [ha.part_data.display_name, extra], false)
					return
	if hud != null:
		hud.set_cursor_tooltip("", false)


func _show_slot_ghost(slot: BuildSlot, pd: PartData, is_valid: bool, delta: float = 0.016) -> void:
	var target_tf := slot.get_snap_global_transform()
	var is_new := _placement_ghost == null or _placement_ghost_id != ("slot_" + pd.id)
	if is_new:
		_clear_placement_ghost()
		_placement_ghost_id = "slot_" + pd.id
		_placement_ghost = VSGreyboxMesh.build_part_visual(pd)
		if world_node != null:
			world_node.add_child(_placement_ghost)
		var pull_offset := Vector3(0.0, 0.08, 0.14)
		_placement_ghost.global_transform = Transform3D(target_tf.basis, target_tf.origin + pull_offset)
	else:
		var pull_speed := 12.0 + feel.rotation_assist_strength * 26.0
		_placement_ghost.global_transform = _placement_ghost.global_transform.interpolate_with(target_tf, clampf(delta * pull_speed, 0.0, 1.0))
	_placement_ghost.visible = true
	VSGreyboxMesh.apply_ghost_material(
		_placement_ghost,
		Color(0.22, 0.96, 0.52) if is_valid else Color(0.98, 0.24, 0.24),
		0.48
	)


func _inspect_primary_action() -> void:
	var active_model := ism.get_active_inspect_container()
	var actor := _actor_registry.get(active_model.instance_id) as VSPartActor if active_model != null else null
	if actor == null:
		return

	# 1. Install carried part into snapped slot
	if carried_actor != null:
		if _snapped_slot != null:
			var res := install_actor_into_slot(actor, _snapped_slot.slot_id, carried_actor)
			if not res.ok:
				actor.play_error_shake()
				_emit_error(res.reason)
			return
		_emit_error("Aim at a valid slot on %s." % actor.part_data.display_name)
		return

	# 2. Cable routing in Inspect Mode
	if carried_cable != null and _hovered_port != null:
		if routing_start_port == null:
			_start_cable_routing(_hovered_port)
		else:
			var res := connect_ports_with_cable(routing_start_port, _hovered_port, carried_cable)
			if not res.ok:
				_emit_error(res.reason)
		return

	# 3. Empty hands: unplug port, toggle power/panel, detach installed part, or pick up bench part
	if _hovered_port != null and _hovered_port.is_occupied():
		_unplug_port_into_hand(_hovered_port)
		return

	var mouse_pos := get_viewport().get_mouse_position()
	var origin := inspect_camera.project_ray_origin(mouse_pos)
	var dir := inspect_camera.project_ray_normal(mouse_pos)
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * 4.5, 8 | 2)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return
	var col: Object = hit["collider"]
	if col.has_meta("vs_power_actor"):
		_toggle_actor_power(col.get_meta("vs_power_actor") as VSPartActor)
	elif col.has_meta("vs_panel_actor"):
		_toggle_actor_panel(col.get_meta("vs_panel_actor") as VSPartActor)
	elif col.has_meta("vs_actor"):
		var ha := col.get_meta("vs_actor") as VSPartActor
		if ha != null and ha != actor:
			if ha.is_loose:
				_pick_up_loose_actor(ha)
			elif ha.parent_actor == actor:
				remove_slot_to_hand(actor, ha.parent_slot_id)


func _inspect_remove_shortcut() -> void:
	if carried_actor != null or carried_cable != null:
		return
	_inspect_primary_action()


func _inspect_focus_or_exit() -> void:
	var active_model := ism.get_active_inspect_container()
	var actor := _actor_registry.get(active_model.instance_id) as VSPartActor if active_model != null else null
	if actor != null:
		var mouse_pos := get_viewport().get_mouse_position()
		var origin := inspect_camera.project_ray_origin(mouse_pos)
		var dir := inspect_camera.project_ray_normal(mouse_pos)
		var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(origin, origin + dir * 4.5, 2))
		if not hit.is_empty() and hit["collider"].has_meta("vs_actor"):
			var ha := hit["collider"].get_meta("vs_actor") as VSPartActor
			if ha != null and ha != actor and ha.parent_actor == actor and ha.part_data.is_container:
				enter_inspect_actor(ha)
				return
	_handle_cancel()


func _handle_cancel() -> void:
	if moving_actor != null:
		moving_actor.visible = true
		moving_actor.set_colliders_enabled(true)
		moving_actor = null
		_clear_placement_ghost()
		ism.transition_to(InteractionStateMachine.State.IDLE)
		_update_held_hud()
		return

	if routing_start_port != null:
		_cancel_cable_routing()
		ism.step_back()
		_update_held_hud()
		return

	if ism.is_inspecting() and carried_actor != null and ism.current_state == InteractionStateMachine.State.CARRYING:
		_place_actor_on_surface_immediate(carried_actor, carried_actor.model.world_position, carried_actor.model.world_rotation_deg)
		carried_actor = null
		_clear_placement_ghost()
		ism.step_back()
		_refresh_inspect_bench_strip()
		_update_held_hud()
		return

	var prev_inspect := ism.is_inspecting()
	var next_state := ism.step_back()
	if prev_inspect and next_state != InteractionStateMachine.State.INSPECTING:
		_exit_inspect_to_room()
	elif ism.is_inspecting():
		var active_m := ism.get_active_inspect_container()
		var active_a := _actor_registry.get(active_m.instance_id) as VSPartActor if active_m != null else null
		if active_a != null:
			_blend_inspect_camera(active_a)
			if hud != null:
				hud.set_inspect_mode(true, active_a.part_data.display_name)
			_refresh_inspect_bench_strip()
			_sync_inspect_hud_controls()
	_update_held_hud()


func _exit_inspect_to_room() -> void:
	_orbit_dragging = false
	_clear_placement_ghost()
	for act_v in _actor_registry.values():
		var act := act_v as VSPartActor
		if act != null:
			act.set_slot_beacons_for_part(null, "")
	inspect_camera.current = false
	room_camera.current = true
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	if hud != null:
		hud.set_inspect_mode(false)
		hud.set_cursor_tooltip("", false)


func _handle_rotate() -> void:
	var step := feel.rotate_fine_step_deg if Input.is_key_pressed(KEY_ALT) else feel.rotate_step_deg
	if Input.is_key_pressed(KEY_SHIFT):
		step = -step
	_placement_yaw_deg = fmod(_placement_yaw_deg + step, 360.0)
	if carried_actor != null and is_instance_valid(carried_actor):
		var tw := create_tween()
		tw.tween_property(carried_actor, "rotation_degrees:y", carried_actor.rotation_degrees.y + step, feel.rotate_ease_duration_s)
	elif carried_cable != null and is_instance_valid(carried_cable):
		var tw_c := create_tween()
		tw_c.tween_property(carried_cable, "rotation_degrees:y", carried_cable.rotation_degrees.y + step, feel.rotate_ease_duration_s)
	GameEvents.sfx_requested.emit(&"rotate_click", global_position, false, 1.0)


func _pick_up_loose_actor(actor: VSPartActor) -> void:
	if actor == null or not actor.is_loose:
		return
	carried_actor = actor
	_placement_yaw_deg = actor.rotation_degrees.y
	actor.set_hovered(false)
	actor.set_colliders_enabled(false)
	actor.reparent(hold_point)
	actor.rotation = Vector3.ZERO
	actor.visible = not actor.part_data.is_container
	if is_inside_tree() and actor.visible:
		actor.position = Vector3(0.0, -0.10, 0.08)
		var lift_dur := feel.pickup_lift_duration_s if feel != null else 0.10
		var tw := create_tween()
		tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(actor, "position", Vector3.ZERO, lift_dur)
	else:
		actor.position = Vector3.ZERO
	ism.transition_to(InteractionStateMachine.State.CARRYING, {"actor": actor})
	_update_held_hud()
	_refresh_inspect_bench_strip()
	var snd := actor.part_data.sound_profile.pickup_event if actor.part_data.sound_profile != null else &"pickup_medium"
	GameEvents.sfx_requested.emit(snd, global_position, false, 1.0)


func _pick_up_loose_cable(cable: CLCableActor) -> void:
	if cable == null or not cable.is_loose:
		return
	carried_cable = cable
	_placement_yaw_deg = cable.rotation_degrees.y
	cable.set_hovered(false)
	cable.set_collider_enabled(false)
	cable.reparent(hold_point)
	cable.rotation = Vector3.ZERO
	cable.visible = true
	if is_inside_tree():
		cable.position = Vector3(0.0, -0.08, 0.06)
		var lift_dur := feel.pickup_lift_duration_s if feel != null else 0.10
		var tw := create_tween()
		tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(cable, "position", Vector3.ZERO, lift_dur)
	else:
		cable.position = Vector3.ZERO
	ism.transition_to(InteractionStateMachine.State.CARRYING, {"cable": cable})
	_update_held_hud()
	GameEvents.sfx_requested.emit(&"pickup_small", global_position, false, 1.0)


func _place_cable_on_surface_immediate(cable: CLCableActor, world_pos: Vector3, rot_deg: Vector3) -> void:
	if cable == null:
		return
	if cable.get_parent() != world_node and world_node != null:
		cable.reparent(world_node)
	cable.global_position = world_pos
	cable.rotation_degrees = rot_deg
	cable.visible = true
	cable.is_loose = true
	cable.set_collider_enabled(true)
	cable.play_settle_bounce()
	GameEvents.vfx_requested.emit(&"place_dust", world_pos, Vector3.UP)


func _place_actor_on_surface_immediate(actor: VSPartActor, world_pos: Vector3, rot_deg: Vector3) -> void:
	if actor == null:
		return
	if actor.get_parent() != world_node and world_node != null:
		actor.reparent(world_node)
	actor.global_position = world_pos
	actor.rotation_degrees = rot_deg
	actor.visible = true
	actor.is_loose = true
	actor.set_colliders_enabled(true)
	actor.model.world_position = world_pos
	actor.model.world_rotation_deg = rot_deg
	actor.play_place_settle()
	GameEvents.vfx_requested.emit(&"place_dust", world_pos, Vector3.UP)


func install_actor_into_slot(host_actor: VSPartActor, slot_id: String, child_actor: VSPartActor) -> CompatibilityResult:
	if host_actor == null or child_actor == null:
		return CompatibilityResult.fail("Missing host or child part.")
	var cmd := BuildCommands.InstallPartCommand.new(host_actor.model, slot_id, child_actor.model)
	var res := history.execute_command(cmd)
	if res.ok:
		host_actor.attach_child_actor(slot_id, child_actor, true)
		if carried_actor == child_actor:
			carried_actor = null
		_clear_placement_ghost()
		host_actor.set_slot_beacons_for_part(null, "")
		if host_actor.part_data.is_rack():
			_checklist_flags[0] = true
		elif child_actor.part_data.category == PartData.Category.GPU:
			_checklist_flags[1] = true
		_sync_checklist()
		_refresh_inspect_bench_strip()
		_update_held_hud()
		var snd := child_actor.part_data.sound_profile.snap_event if child_actor.part_data.sound_profile != null else &"part_snap_medium"
		GameEvents.sfx_requested.emit(snd, host_actor.global_position, true, 1.0)
		trigger_camera_kick(1.0, -1.0)
	return res


func remove_slot_to_hand(host_actor: VSPartActor, slot_id: String) -> CompatibilityResult:
	if host_actor == null:
		return CompatibilityResult.fail("No host container.")
	var cmd := BuildCommands.RemovePartCommand.new(host_actor.model, slot_id)
	var res := history.execute_command(cmd)
	if not res.ok:
		host_actor.play_error_shake()
		_emit_error(res.reason)
		return res
	var detached := host_actor.detach_child_actor(slot_id, world_node, hold_point.global_position)
	if detached != null:
		_pick_up_loose_actor(detached)
	_checklist_flags[4] = true
	_sync_checklist()
	GameEvents.sfx_requested.emit(&"part_remove", host_actor.global_position, true, 1.0)
	return res


func move_actor_to(actor: VSPartActor, world_pos: Vector3, rot_deg: Vector3) -> CompatibilityResult:
	var cmd := BuildCommands.MoveContainerCommand.new(actor.model, world_pos, rot_deg, root_model, connection_graph)
	var res := history.execute_command(cmd)
	if res.ok:
		actor.global_position = world_pos
		actor.rotation_degrees = rot_deg
		actor.visible = true
		actor.set_colliders_enabled(true)
		_sync_cables_from_graph()
		GameEvents.sfx_requested.emit(&"place_surface", world_pos, true, 0.9)
	return res


func _toggle_actor_panel(actor: VSPartActor) -> void:
	var cmd := BuildCommands.TogglePanelCommand.new(actor.model, not actor.model.panel_open)
	history.execute_command(cmd)
	actor.sync_panel_visual(true)
	_sync_inspect_hud_controls()
	GameEvents.sfx_requested.emit(&"panel_slide", actor.global_position, true, 1.0)


func _toggle_active_inspect_panel() -> void:
	var active_m := ism.get_active_inspect_container()
	var act := _actor_registry.get(active_m.instance_id) as VSPartActor if active_m != null else null
	if act != null and act.part_data.has_access_panel:
		_toggle_actor_panel(act)


func _toggle_active_inspect_power() -> void:
	var active_m := ism.get_active_inspect_container()
	var act := _actor_registry.get(active_m.instance_id) as VSPartActor if active_m != null else null
	if act != null and act.part_data.category == PartData.Category.CHASSIS:
		_toggle_actor_power(act)


func _sync_inspect_hud_controls() -> void:
	if hud == null:
		return
	var active_m := ism.get_active_inspect_container()
	var act := _actor_registry.get(active_m.instance_id) as VSPartActor if active_m != null else null
	if act == null or act.part_data == null:
		hud.update_inspect_controls(false, false, false, false)
		return
	hud.update_inspect_controls(
		act.part_data.has_access_panel,
		act.model.panel_open,
		act.part_data.category == PartData.Category.CHASSIS,
		act.model.is_powered
	)


func _toggle_actor_power(actor: VSPartActor) -> void:
	if actor == null or actor.model == null:
		return
	if actor.model.is_powered:
		actor.model.set_powered(false)
		actor.sync_power_visual()
		GameEvents.container_power_changed.emit(actor.model.instance_id, false)
		GameEvents.sfx_requested.emit(&"power_off", actor.global_position, true, 1.0)
		return

	var errors := CompatibilityEngine.diagnose_boot(actor.model, actor.is_container_energized())
	if errors.is_empty():
		actor.model.set_powered(true)
		actor.sync_power_visual()
		actor.play_power_boot_sequence()
		_sync_inspect_hud_controls()
		GameEvents.container_power_changed.emit(actor.model.instance_id, true)
		GameEvents.notification_pushed.emit("%s powered ON!" % actor.part_data.display_name, "success")
		GameEvents.sfx_requested.emit(&"power_on", actor.global_position, true, 1.0)
		trigger_camera_kick(0.5, 1.0)
		_checklist_flags[3] = true
		_sync_checklist()
	else:
		actor.play_error_shake()
		_emit_error(errors[0])


func _start_cable_routing(start_port: CLPortNode) -> void:
	routing_start_port = start_port
	carried_cable.visible = false
	routing_preview_cable = CLCableVisual.new()
	routing_preview_cable.configure(carried_cable.cable_data, feel)
	if world_node != null:
		world_node.add_child(routing_preview_cable)
	ism.transition_to(InteractionStateMachine.State.ROUTING_CABLE, {"start_port": start_port})
	_update_held_hud()


func _cancel_cable_routing() -> void:
	routing_start_port = null
	if routing_preview_cable != null:
		routing_preview_cable.queue_free()
		routing_preview_cable = null
	if carried_cable != null:
		carried_cable.visible = true
	if hud != null:
		hud.set_cable_meter(false)


func _update_routing_preview() -> void:
	if routing_start_port == null or routing_preview_cable == null or carried_cable == null or carried_cable.cable_data == null:
		return
	var start_pos := routing_start_port.get_plug_global_position()
	var hold_dist := start_pos.distance_to(hold_point.global_position)
	var end_pos := _hovered_port.get_plug_global_position() if _hovered_port != null else hold_point.global_position
	var dist := start_pos.distance_to(end_pos)
	var max_len := carried_cable.cable_data.length_m
	var margin := feel.cable_overstretch_unplug_margin_m if feel != null else 0.15

	# Pull-to-unplug safety when player walks beyond physical cable length + margin
	if hold_dist > max_len + margin or (_hovered_port == null and dist > max_len + margin):
		_cancel_cable_routing()
		ism.transition_to(InteractionStateMachine.State.CARRYING)
		_update_held_hud()
		_emit_error("Cable overstretched (> %.2fm) — unplugged back to hand." % max_len)
		return

	routing_preview_cable.update_endpoints(start_pos, end_pos, true, dist > max_len)
	if hud != null:
		hud.set_cable_meter(true, dist, max_len, _hovered_port != null and dist <= max_len)


func connect_ports_with_cable(port_a: CLPortNode, port_b: CLPortNode, cable_actor: CLCableActor) -> CompatibilityResult:
	if port_a == null or port_b == null or cable_actor == null or cable_actor.cable_data == null:
		return CompatibilityResult.fail("Missing cable or port.")
	if connection_graph == null:
		return CompatibilityResult.fail("Missing connection graph.")
	var dist := port_a.get_plug_global_position().distance_to(port_b.get_plug_global_position())
	var cid := "cable_%d" % _next_cable_uid
	_next_cable_uid += 1
	var edge := ConnectionGraph.CableEdge.create(
		cid,
		cable_actor.cable_data.id,
		port_a.container_id, port_a.port_id,
		port_b.container_id, port_b.port_id,
		false,
		cable_actor.cable_data.length_m
	)
	var cmd := BuildCommands.ConnectGraphCableCommand.new(connection_graph, edge, cable_actor.cable_data, dist)
	var res := history.execute_command(cmd)
	if res.ok:
		_cancel_cable_routing()
		if carried_cable == cable_actor:
			carried_cable = null
		cable_actor.queue_free()
		_sync_cables_from_graph()
		ism.transition_to(InteractionStateMachine.State.INSPECTING if ism.is_inspecting() else InteractionStateMachine.State.IDLE)
		_update_held_hud()
		GameEvents.sfx_requested.emit(&"cable_plug_in", port_b.global_position, true, 1.0)
		trigger_camera_kick(0.6, -1.0)
		if connection_graph.edges.size() >= 2:
			_checklist_flags[2] = true
			_sync_checklist()
	return res


func _unplug_port_into_hand(port: CLPortNode) -> void:
	if port == null or not (port.connected_visual is CLCableVisual) or connection_graph == null:
		return
	var vis := port.connected_visual as CLCableVisual
	if vis.edge == null:
		return
	var cdata := vis.cable_data
	var cab_id := vis.edge.cable_id
	var cmd := BuildCommands.DisconnectGraphCableCommand.new(connection_graph, cab_id)
	var res := history.execute_command(cmd)
	if res.ok:
		if cdata != null and world_node != null:
			var new_actor := CLCableActor.new()
			new_actor.setup(cdata)
			world_node.add_child(new_actor)
			_dropped_cable_actors[cab_id] = new_actor
			_sync_cables_from_graph()
			_pick_up_loose_cable(new_actor)
		else:
			_sync_cables_from_graph()
		GameEvents.sfx_requested.emit(&"cable_unplug", port.global_position, true, 1.0)


func undo_last() -> void:
	if history.undo():
		_sync_visuals_from_models()
		_checklist_flags[4] = true
		_sync_checklist()
		GameEvents.sfx_requested.emit(&"undo_redo", global_position, false, 0.95)
		GameEvents.notification_pushed.emit("Undid action", "info")


func redo_last() -> void:
	if history.redo():
		_sync_visuals_from_models()
		GameEvents.sfx_requested.emit(&"undo_redo", global_position, false, 1.05)
		GameEvents.notification_pushed.emit("Redid action", "info")


func _sync_visuals_from_models() -> void:
	for act_v in _actor_registry.values():
		var act := act_v as VSPartActor
		if act == null or not is_instance_valid(act) or act.model == null:
			continue
		act.sync_panel_visual(false)
		act.sync_power_visual()
		if act.is_loose and act != carried_actor and act != moving_actor:
			act.global_position = act.model.world_position
			act.rotation_degrees = act.model.world_rotation_deg

		# Ensure installed slots match model
		for sid_v in act.slots.keys():
			var sid := str(sid_v)
			var expected_child := act.model.get_installed_part(sid)
			var current_child := act.child_actors.get(sid) as VSPartActor
			if expected_child == null and current_child != null:
				var drop_pos := act.global_position + Vector3(0.4, 0.85, 0.2)
				act.detach_child_actor(sid, world_node, drop_pos)
			elif expected_child != null and (current_child == null or current_child.model != expected_child):
				var child_act := _actor_registry.get(expected_child.instance_id) as VSPartActor
				if child_act != null:
					if carried_actor == child_act:
						carried_actor = null
					act.attach_child_actor(sid, child_act, false)
	_sync_cables_from_graph()
	if carried_actor == null and carried_cable == null and moving_actor == null and ism.current_state == InteractionStateMachine.State.CARRYING:
		ism.transition_to(InteractionStateMachine.State.INSPECTING if ism.is_inspecting() else InteractionStateMachine.State.IDLE)
	_refresh_inspect_bench_strip()
	_sync_inspect_hud_controls()
	_update_held_hud()


func _sync_cables_from_graph() -> void:
	if connection_graph == null:
		return
	var active_ids := {}
	for e in connection_graph.edges:
		active_ids[e.cable_id] = true
		# If a dropped loose cable actor was spawned for this cable_id, clean it up on Undo/reconnect
		if _dropped_cable_actors.has(e.cable_id):
			var drop_act := _dropped_cable_actors[e.cable_id] as CLCableActor
			_dropped_cable_actors.erase(e.cable_id)
			if drop_act != null and is_instance_valid(drop_act):
				if carried_cable == drop_act:
					carried_cable = null
				drop_act.queue_free()
		if not _cable_visuals.has(e.cable_id):
			var pa := _port_registry.get(e.from_key()) as CLPortNode
			var pb := _port_registry.get(e.to_key()) as CLPortNode
			var cdata := PartRegistry.get_cable_data(e.cable_data_id)
			if pa != null and pb != null and cdata != null:
				var vis := CLCableVisual.new()
				vis.configure(cdata, feel)
				if world_node != null:
					world_node.add_child(vis)
				vis.attach_ports(pa, pb, e)
				_cable_visuals[e.cable_id] = vis

	var to_remove: Array[String] = []
	for cid_v in _cable_visuals.keys():
		if not active_ids.has(str(cid_v)):
			to_remove.append(str(cid_v))
	for cid in to_remove:
		var vis := _cable_visuals[cid] as CLCableVisual
		_cable_visuals.erase(cid)
		if vis != null and is_instance_valid(vis):
			var drop_pos := Vector3(0.0, 0.02, -1.2)
			if vis.port_a != null and not vis.port_a.is_root_source():
				drop_pos = vis.port_a.global_position
			elif vis.port_b != null:
				drop_pos = vis.port_b.global_position
			drop_pos.y = maxf(0.02, drop_pos.y - 0.18)
			var cdata := vis.cable_data
			vis.detach_and_free()
			if not _dropped_cable_actors.has(cid) and world_node != null and cdata != null:
				var drop_act := CLCableActor.new()
				drop_act.setup(cdata, "drop_" + cid)
				drop_act.position = drop_pos
				world_node.add_child(drop_act)
				_dropped_cable_actors[cid] = drop_act

	for pn_v in _port_registry.values():
		var pn := pn_v as CLPortNode
		if pn != null and is_instance_valid(pn):
			pn.sync_from_graph()
	for act_v in _actor_registry.values():
		var act := act_v as VSPartActor
		if act != null and is_instance_valid(act):
			act.refresh_downstream_power()


func _on_hud_select_bench_part(act: VSPartActor) -> void:
	if act == null or not act.is_loose:
		return
	if carried_actor == act:
		return
	if carried_actor != null:
		# Put previous carried item back on its last surface
		_place_actor_on_surface_immediate(carried_actor, carried_actor.model.world_position, carried_actor.model.world_rotation_deg)
		carried_actor = null
	_pick_up_loose_actor(act)


func _get_bench_loose_actors() -> Array[VSPartActor]:
	var active_m := ism.get_active_inspect_container()
	var active_act := _actor_registry.get(active_m.instance_id) as VSPartActor if active_m != null else null
	var loose: Array[VSPartActor] = []
	if carried_actor != null and not carried_actor.part_data.is_cable():
		loose.append(carried_actor)
	for act_v in _actor_registry.values():
		var act := act_v as VSPartActor
		if act != null and is_instance_valid(act) and act.is_loose and act != carried_actor and act != active_act and not act.part_data.is_rack() and not act.part_data.is_cable():
			loose.append(act)
	return loose


func _refresh_inspect_bench_strip() -> void:
	if hud == null:
		return
	hud.set_bench_parts(_get_bench_loose_actors(), carried_actor)


func _update_held_hud() -> void:
	if hud == null:
		return
	if moving_actor != null:
		hud.set_held_text("Moving: %s  |  [LMB] Place  [R] Rotate  [RMB] Cancel" % moving_actor.part_data.display_name)
	elif routing_start_port != null and carried_cable != null and carried_cable.cable_data != null:
		hud.set_held_text("Routing %s from %s  |  [RMB / Esc] Return to hand" % [carried_cable.cable_data.display_name, routing_start_port.port_data.display_name])
	elif carried_cable != null and carried_cable.cable_data != null:
		hud.set_held_text("Carrying: %s (%.2fm)  |  [LMB] Plug / Place  [R] Rotate  [Ctrl+Z] Undo" % [carried_cable.cable_data.display_name, carried_cable.cable_data.length_m])
	elif carried_actor != null:
		hud.set_held_text("Carrying: %s  |  [LMB] Place / Install  [R] Rotate  [Ctrl+Z] Undo" % carried_actor.part_data.display_name)
	else:
		hud.set_held_text("")


func _sync_checklist() -> void:
	if hud != null:
		hud.update_checklist(_checklist_flags)


func _clear_placement_ghost() -> void:
	if _placement_ghost != null:
		_placement_ghost.queue_free()
		_placement_ghost = null
	_placement_ghost_id = ""


func trigger_camera_kick(strength_scale: float = 1.0, vertical_dir: float = -1.0) -> void:
	if feel == null or not feel.camera_feedback_enabled:
		return
	var k := feel.camera_kick_strength * strength_scale
	_cam_kick_offset = Vector3(0.0, vertical_dir * k, k * 0.4)


func _emit_error(reason: String) -> void:
	GameEvents.notification_pushed.emit(reason, "warning")
	GameEvents.sfx_requested.emit(&"error_reject", global_position, false, 1.0)
	trigger_camera_kick(0.7, 0.0)
	var fx_pos := _hovered_actor.global_position if _hovered_actor != null else (global_position + Vector3(0.0, 1.2, -0.8))
	GameEvents.vfx_requested.emit(&"error_flash", fx_pos, Vector3.UP)
