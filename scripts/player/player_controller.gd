class_name PlayerController
extends CharacterBody3D

const WALK_SPEED := 4.4
const SPRINT_SPEED := 7.0
const JUMP_VELOCITY := 4.2
const GRAVITY := 14.0
const MOUSE_SENSITIVITY := 0.0022
const RAY_LENGTH := 3.6

var head: Node3D
var camera: Camera3D
var raycast: RayCast3D
var hold_point: Marker3D

var held_item: Node3D = null
var moving_rig: PCRig = null
var wiring_rig: Node = null
var active_start_port: CablePort = null
var preview_cable: PowerCable3D = null
var active_cable_info: Dictionary = {}

var os_open: bool = false
var build_mode_open: bool = false
var current_prompt: String = ""

var _pitch: float = 0.0
var _hovered_rig_preview: PCRig = null
var _hovered_hw_item: HardwareItem = null
var _placement_ghost: Node3D = null
var _placement_ghost_part_id: String = ""
var _placement_yaw: float = 0.0
var _moving_rig_prev_pos: Vector3 = Vector3.ZERO
var _moving_rig_prev_yaw: float = 0.0

func _ready() -> void:
	_build_rig_nodes()
	GameEvents.os_focus_requested.connect(_on_os_focus_requested)
	GameEvents.os_focus_closed.connect(_on_os_focus_closed)
	GameEvents.build_mode_requested.connect(_on_build_mode_requested)
	GameEvents.build_mode_closed.connect(_on_build_mode_closed)
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _build_rig_nodes() -> void:
	var col := CollisionShape3D.new()
	col.name = "CollisionShape3D"
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.34
	capsule.height = 1.72
	col.shape = capsule
	col.position = Vector3(0.0, 0.86, 0.0)
	add_child(col)

	head = Node3D.new()
	head.name = "Head"
	head.position = Vector3(0.0, 1.55, 0.0)
	add_child(head)

	camera = Camera3D.new()
	camera.name = "Camera3D"
	camera.fov = 74.0
	camera.near = 0.05
	head.add_child(camera)

	raycast = RayCast3D.new()
	raycast.name = "RayCast3D"
	raycast.target_position = Vector3(0.0, 0.0, -RAY_LENGTH)
	raycast.enabled = true
	raycast.collision_mask = 3
	raycast.collide_with_areas = false
	raycast.collide_with_bodies = true
	raycast.add_exception(self)
	camera.add_child(raycast)

	hold_point = Marker3D.new()
	hold_point.name = "HoldPoint"
	hold_point.position = Vector3(0.35, -0.25, -0.95)
	camera.add_child(hold_point)

func _on_os_focus_requested(_rig_node: Node) -> void:
	os_open = true
	current_prompt = ""
	_clear_all_previews()
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

func _on_os_focus_closed() -> void:
	os_open = false
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _on_build_mode_requested(_rig_node: Node) -> void:
	build_mode_open = true
	current_prompt = ""
	_clear_all_previews()
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

func _on_build_mode_closed() -> void:
	build_mode_open = false
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _unhandled_input(event: InputEvent) -> void:
	if os_open or build_mode_open:
		return

	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * MOUSE_SENSITIVITY)
		_pitch = clampf(_pitch - event.relative.y * MOUSE_SENSITIVITY, deg_to_rad(-82.0), deg_to_rad(82.0))
		head.rotation.x = _pitch
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT and Input.get_mouse_mode() != Input.MOUSE_MODE_CAPTURED:
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		elif event.button_index == MOUSE_BUTTON_RIGHT and active_start_port != null:
			_cancel_wiring()
			GameEvents.notification_pushed.emit("Cable wiring cancelled.", "info")
		elif event.button_index == MOUSE_BUTTON_RIGHT and moving_rig != null:
			_cancel_move_rig()
			GameEvents.notification_pushed.emit("Move PC cancelled.", "info")
	elif event.is_action_pressed("interact"):
		_handle_interact()
	elif event.is_action_pressed("drop"):
		if moving_rig != null:
			_cancel_move_rig()
			GameEvents.notification_pushed.emit("Move PC cancelled.", "info")
		elif active_start_port != null:
			_cancel_wiring()
			GameEvents.notification_pushed.emit("Cable wiring cancelled.", "info")
		else:
			_handle_drop()
	elif event.is_action_pressed("rotate_part"):
		_handle_rotate()
	elif event.is_action_pressed("move_rig"):
		_handle_move_rig()
	elif event.is_action_pressed("build_mode"):
		if moving_rig == null and raycast.is_colliding() and raycast.get_collider() is PCRig:
			GameEvents.build_mode_requested.emit(raycast.get_collider())

func _physics_process(delta: float) -> void:
	if os_open or build_mode_open:
		velocity = Vector3.ZERO
		move_and_slide()
		return

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	elif Input.is_action_just_pressed("ui_accept"):
		velocity.y = JUMP_VELOCITY

	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var forward := -global_transform.basis.z
	var right := global_transform.basis.x
	var move_dir := (right * input_dir.x - forward * input_dir.y).normalized()

	var speed := SPRINT_SPEED if Input.is_action_pressed("sprint") else WALK_SPEED
	if move_dir != Vector3.ZERO:
		velocity.x = move_dir.x * speed
		velocity.z = move_dir.z * speed
	else:
		velocity.x = lerpf(velocity.x, 0.0, 12.0 * delta)
		velocity.z = lerpf(velocity.z, 0.0, 12.0 * delta)

	move_and_slide()
	_update_live_building_and_cables()
	_update_prompt()

func _get_held_spec() -> Dictionary:
	if held_item == null:
		return {}
	var pid := str(held_item.get("part_id"))
	return PartCatalog.get_part(pid)

func _is_holding_cable() -> bool:
	var spec := _get_held_spec()
	return int(spec.get("slot_type", -1)) == PartCatalog.SlotType.CABLE

func _is_holding_placeable_prop() -> bool:
	var spec := _get_held_spec()
	var st := int(spec.get("slot_type", -1))
	return st == PartCatalog.SlotType.COOLING_PROP or st == PartCatalog.SlotType.INFRA_PROP or st == PartCatalog.SlotType.CASE

func _resolve_port_for_collider(col: Object, cable_kind: String, prefer_role: String = "") -> CablePort:
	if col == null:
		return null
	if col is CablePort:
		var cp := col as CablePort
		return cp if cp.cable_kind == cable_kind else null
	if col.has_method("get_best_open_port"):
		var res: Variant = col.call("get_best_open_port", cable_kind, prefer_role)
		if res is CablePort:
			return res as CablePort
	return null

func _update_live_building_and_cables() -> void:
	var col: Object = raycast.get_collider() if raycast.is_colliding() else null
	var spec := _get_held_spec()
	var holding_cable := _is_holding_cable()

	# 0. Hover highlight for loose HardwareItem pickups
	var next_hw := col as HardwareItem if (col is HardwareItem and held_item == null and moving_rig == null) else null
	if _hovered_hw_item != next_hw:
		if _hovered_hw_item != null and is_instance_valid(_hovered_hw_item):
			_hovered_hw_item.set_hovered(false)
		_hovered_hw_item = next_hw
		if _hovered_hw_item != null:
			_hovered_hw_item.set_hovered(true)

	# 1. Live Holographic PC Socket Preview
	if held_item != null and not holding_cable and not _is_holding_placeable_prop() and col is PCRig:
		var rig := col as PCRig
		if _hovered_rig_preview != null and _hovered_rig_preview != rig:
			_hovered_rig_preview.clear_install_preview()
		_hovered_rig_preview = rig
		rig.show_install_preview(held_item as HardwareItem)
	else:
		if _hovered_rig_preview != null:
			_hovered_rig_preview.clear_install_preview()
			_hovered_rig_preview = null

	# 2. Live Floor/Desk Placement Ghost (Moving Rig, Case, Box Fan, Power Strip, Network Switch)
	if moving_rig != null and raycast.is_colliding() and raycast.get_collision_normal().y > 0.45:
		var hit_pos := raycast.get_collision_point()
		if _placement_ghost == null or _placement_ghost_part_id != "__moving_rig__":
			_clear_placement_ghost()
			_placement_ghost_part_id = "__moving_rig__"
			_placement_ghost = HardwareMeshFactory.build_mesh("case_stanza_scrap")
			HardwareMeshFactory.apply_ghost_material(_placement_ghost, Color(0.25, 0.85, 1.0))
			var world_parent := get_parent() if get_parent() != null else get_tree().current_scene
			world_parent.add_child(_placement_ghost)
		_placement_ghost.global_position = hit_pos
		_placement_ghost.rotation = Vector3(0.0, _placement_yaw, 0.0)
		_placement_ghost.visible = true
	elif held_item != null and _is_holding_placeable_prop() and raycast.is_colliding() and raycast.get_collision_normal().y > 0.45:
		var hit_pos := raycast.get_collision_point()
		var pid := str(held_item.get("part_id"))
		if _placement_ghost == null or _placement_ghost_part_id != pid:
			_clear_placement_ghost()
			_placement_ghost_part_id = pid
			_placement_ghost = HardwareMeshFactory.build_mesh(pid)
			HardwareMeshFactory.apply_ghost_material(_placement_ghost, Color(0.25, 0.92, 0.55))
			var world_parent := get_parent() if get_parent() != null else get_tree().current_scene
			world_parent.add_child(_placement_ghost)
		_placement_ghost.global_position = hit_pos
		_placement_ghost.rotation = Vector3(0.0, _placement_yaw, 0.0)
		_placement_ghost.visible = true
	else:
		_clear_placement_ghost()

	# 3. Cable Port Beacons + Live Elastic Preview Cable
	var target_port: CablePort = null
	if holding_cable:
		var kind := str(spec.get("cable_kind", "power"))
		var max_len := float(spec.get("max_length", 2.6))
		if active_start_port != null:
			var prefer := "source" if active_start_port.port_role == "sink" else ""
			target_port = _resolve_port_for_collider(col, kind, prefer)
			if target_port != null:
				var check := active_start_port.can_connect_to(target_port, kind)
				if not bool(check.get("ok", false)):
					target_port = null

		var all_ports := get_tree().get_nodes_in_group("cable_ports")
		for node in all_ports:
			var cp := node as CablePort
			if cp == null:
				continue
			if active_start_port == null:
				if cp.cable_kind == kind and not cp.is_occupied():
					var resolved := _resolve_port_for_collider(col, kind)
					cp.set_highlight("targeted" if cp == resolved else "available")
				else:
					cp.set_highlight("off")
			else:
				var check := active_start_port.can_connect_to(cp, kind)
				if bool(check.get("ok", false)):
					var d := active_start_port.get_plug_global_position().distance_to(cp.get_plug_global_position())
					if cp == target_port:
						cp.set_highlight("too_far" if d > max_len else "targeted")
					elif d > max_len:
						cp.set_highlight("too_far")
					else:
						cp.set_highlight("available")
				else:
					cp.set_highlight("off")

		if active_start_port != null and preview_cable != null:
			var start_pos := active_start_port.get_plug_global_position()
			var end_pos := target_port.get_plug_global_position() if target_port != null else hold_point.global_position
			var dist := start_pos.distance_to(end_pos)
			var overstretched := dist > max_len
			preview_cable.update_endpoints(start_pos, end_pos, true, overstretched)
			active_cable_info = {
				"active": true,
				"kind": kind,
				"dist": dist,
				"max_len": max_len,
				"overstretched": overstretched,
				"snapped": target_port != null
			}
		else:
			active_cable_info = {}
	else:
		active_cable_info = {}
		for node in get_tree().get_nodes_in_group("cable_ports"):
			var cp := node as CablePort
			if cp != null:
				cp.set_highlight("off")

func _clear_placement_ghost() -> void:
	if _placement_ghost != null:
		_placement_ghost.queue_free()
		_placement_ghost = null
	_placement_ghost_part_id = ""

func _clear_all_previews() -> void:
	if _hovered_hw_item != null and is_instance_valid(_hovered_hw_item):
		_hovered_hw_item.set_hovered(false)
	_hovered_hw_item = null
	if _hovered_rig_preview != null:
		_hovered_rig_preview.clear_install_preview()
		_hovered_rig_preview = null
	_clear_placement_ghost()
	for node in get_tree().get_nodes_in_group("cable_ports"):
		var cp := node as CablePort
		if cp != null:
			cp.set_highlight("off")

func _cancel_wiring() -> void:
	active_start_port = null
	wiring_rig = null
	active_cable_info = {}
	if preview_cable != null:
		preview_cable.queue_free()
		preview_cable = null
	if held_item != null:
		held_item.visible = true

func _update_prompt() -> void:
	if moving_rig != null:
		if raycast.is_colliding() and raycast.get_collision_normal().y > 0.45:
			current_prompt = "[E] Place PC Case here  |  [R] Rotate  |  [Q] Cancel"
		else:
			current_prompt = "Aim at workbench or floor to place PC Case  |  [Q] Cancel"
		return

	if not raycast.is_colliding():
		if active_start_port != null:
			current_prompt = "Aim at a glowing %s port and press [E]  |  [Right-Click] Cancel" % active_start_port.cable_kind.capitalize()
		else:
			current_prompt = ""
		return

	var col := raycast.get_collider()
	if col == null:
		current_prompt = ""
		return

	if active_start_port != null:
		var target := _resolve_port_for_collider(col, active_start_port.cable_kind, "source" if active_start_port.port_role == "sink" else "")
		if target != null:
			var check := active_start_port.can_connect_to(target, active_start_port.cable_kind)
			if bool(check.get("ok", false)):
				var max_len := float(_get_held_spec().get("max_length", 2.6))
				var d := active_start_port.get_plug_global_position().distance_to(target.get_plug_global_position())
				if d > max_len:
					current_prompt = "Too far! (%.1fm / %.1fm max) — Move closer or use a Long Lead" % [d, max_len]
				else:
					current_prompt = "[E] Plug into %s (%.1fm / %.1fm)" % [target.port_label, d, max_len]
				return
			current_prompt = str(check.get("reason", "Cannot connect here"))
			return

	if col is CablePort:
		current_prompt = (col as CablePort).get_interaction_prompt(self)
	elif col is PCRig:
		current_prompt = (col as PCRig).get_interaction_prompt(held_item as HardwareItem, wiring_rig)
	elif col is HardwareItem:
		current_prompt = (col as HardwareItem).get_interaction_prompt(self) if held_item == null else "Hands full ([Q] Drop)"
	elif col is DeliveryBox:
		current_prompt = (col as DeliveryBox).get_interaction_prompt(self)
	elif col is BoxFanProp:
		current_prompt = (col as BoxFanProp).get_interaction_prompt(self)
	elif col.has_method("get_interaction_prompt"):
		current_prompt = str(col.get_interaction_prompt(self))
	elif held_item != null and _is_holding_placeable_prop() and raycast.get_collision_normal().y > 0.45:
		current_prompt = "[E] Place %s  |  [R] Rotate" % str(_get_held_spec().get("name", "Prop"))
	else:
		current_prompt = ""

func _handle_interact() -> void:
	if moving_rig != null:
		if raycast.is_colliding() and raycast.get_collision_normal().y > 0.45:
			var hit_pos := raycast.get_collision_point()
			moving_rig.finish_placement(hit_pos, _placement_yaw)
			moving_rig = null
			_clear_placement_ghost()
			GameEvents.notification_pushed.emit("Moved PC Case!", "success")
		else:
			GameEvents.notification_pushed.emit("Aim at a floor or workbench surface to place the PC.", "warning")
		return

	if not raycast.is_colliding():
		return

	var col := raycast.get_collider()
	if col == null:
		return

	# 1. Cable Wiring Flow (works on CablePort OR any device with get_best_open_port)
	if held_item != null and _is_holding_cable():
		var spec := _get_held_spec()
		var pid := str(held_item.get("part_id"))
		var kind := str(spec.get("cable_kind", "power"))
		var max_len := float(spec.get("max_length", 2.6))

		if active_start_port == null:
			var start_p := _resolve_port_for_collider(col, kind)
			if start_p != null:
				if start_p.is_occupied():
					GameEvents.notification_pushed.emit("%s is already occupied ([R] on port to unplug)." % start_p.port_label, "warning")
					return
				active_start_port = start_p
				held_item.visible = false
				preview_cable = PowerCable3D.new()
				preview_cable.configure(pid, kind, max_len)
				var world_parent := get_parent() if get_parent() != null else get_tree().current_scene
				world_parent.add_child(preview_cable)
				GameEvents.notification_pushed.emit("Started %s cable at %s — aim at a glowing port [E]!" % [kind.capitalize(), start_p.port_label], "info")
				return
		else:
			var prefer := "source" if active_start_port.port_role == "sink" else ""
			var end_p := _resolve_port_for_collider(col, kind, prefer)
			if end_p != null:
				var check := active_start_port.can_connect_to(end_p, kind)
				if not bool(check.get("ok", false)):
					GameEvents.notification_pushed.emit(str(check.get("reason", "Invalid connection")), "warning")
					return
				var d := active_start_port.get_plug_global_position().distance_to(end_p.get_plug_global_position())
				if d > max_len:
					GameEvents.notification_pushed.emit("Cable too short (%.1fm / %.1fm)! Buy a Long Lead or use a Strip/Switch." % [d, max_len], "error")
					return
				var final_cable := PowerCable3D.new()
				final_cable.configure(pid, kind, max_len)
				var world_parent := get_parent() if get_parent() != null else get_tree().current_scene
				world_parent.add_child(final_cable)
				final_cable.attach_ports(active_start_port, end_p)
				var start_label := active_start_port.port_label
				_cancel_wiring()
				held_item.queue_free()
				held_item = null
				GameEvents.notification_pushed.emit("Connected %s -> %s!" % [start_label, end_p.port_label], "success")
				return

	# 2. DeliveryBox
	if col.has_method("unbox"):
		var spawned = col.unbox()
		if held_item == null and spawned is Node3D and spawned.get("part_id") != null:
			_pick_up_item(spawned)
		return

	# 3. PCRig component installation or power toggle
	if col is PCRig:
		var rig := col as PCRig
		if held_item != null and not _is_holding_cable() and not _is_holding_placeable_prop():
			var pdata := _get_held_spec()
			if rig.install_part(held_item as HardwareItem):
				GameEvents.notification_pushed.emit("Installed %s" % str(pdata.get("name", "Part")), "success")
				held_item = null
		elif held_item == null:
			rig.toggle_power()
		return

	# 4. Generic interactables (DeskMonitor, CircuitBreakerBox, GarageDoor, BoxFanProp)
	if col.has_method("interact"):
		col.interact(self)
		return

	# 5. Loose HardwareItem pickup
	if col is HardwareItem:
		if held_item == null:
			_pick_up_item(col as Node3D)
		else:
			GameEvents.notification_pushed.emit("Hands are full! Press [Q] to drop.", "warning")
		return

	# 6. Place Prop (Box Fan, Power Strip, Network Switch, Extra PC Case)
	if held_item != null and _is_holding_placeable_prop():
		var hit_pos := raycast.get_collision_point()
		var hit_normal := raycast.get_collision_normal()
		if hit_normal.y > 0.45:
			_place_held_prop_at(hit_pos)
		else:
			GameEvents.notification_pushed.emit("Aim at a floor or workbench surface to place this.", "warning")

func _place_held_prop_at(pos: Vector3) -> void:
	var spec := _get_held_spec()
	var pid := str(held_item.get("part_id"))
	var slot_type := int(spec.get("slot_type", -1))
	var world_parent := get_parent() if get_parent() != null else get_tree().current_scene
	var spawned: Node3D = null

	if slot_type == PartCatalog.SlotType.COOLING_PROP:
		spawned = BoxFanProp.new()
	elif slot_type == PartCatalog.SlotType.INFRA_PROP:
		if str(spec.get("prop_kind", "")) == "power_strip":
			spawned = InfraProps.PowerStripProp.new()
		else:
			spawned = InfraProps.NetworkSwitchProp.new()
	elif slot_type == PartCatalog.SlotType.CASE:
		var rig := PCRig.new()
		rig.rig_id = "rig_%d" % (get_tree().get_nodes_in_group("pc_rigs").size() + 1)
		spawned = rig

	if spawned != null:
		world_parent.add_child(spawned)
		spawned.global_position = pos
		spawned.rotation = Vector3(0.0, _placement_yaw, 0.0)
		if slot_type == PartCatalog.SlotType.CASE and spawned is PCRig:
			(spawned as PCRig).install_part_by_id(pid)
		GameEvents.notification_pushed.emit("Placed %s!" % str(spec.get("name", pid)), "success")
		_clear_placement_ghost()
		held_item.queue_free()
		held_item = null

func _handle_drop() -> void:
	if held_item == null:
		return

	_clear_all_previews()
	var world_parent := get_parent() if get_parent() != null else get_tree().current_scene
	var drop_pos := camera.global_position - camera.global_transform.basis.z * 0.95

	held_item.visible = true
	held_item.reparent(world_parent)
	held_item.global_position = drop_pos
	_set_item_physics_enabled(held_item, true)
	if held_item is RigidBody3D:
		held_item.linear_velocity = Vector3.ZERO
		held_item.angular_velocity = Vector3.ZERO
		held_item.apply_central_impulse(-camera.global_transform.basis.z * 2.2 + Vector3.UP * 0.6)

	held_item = null

func _handle_rotate() -> void:
	if moving_rig != null:
		_placement_yaw += deg_to_rad(45.0)
		return
	if held_item != null:
		_placement_yaw += deg_to_rad(45.0)
		held_item.rotate_y(deg_to_rad(45.0))
		return

	if not raycast.is_colliding():
		return
	var col := raycast.get_collider()
	if col is CablePort:
		var cp := col as CablePort
		if cp.is_occupied() and cp.connected_cable is PowerCable3D:
			var cable := cp.connected_cable as PowerCable3D
			var cable_pid := cable.detach_and_get_part_id()
			var item := HardwareItem.new()
			item.part_id = cable_pid
			var world_parent := get_parent() if get_parent() != null else get_tree().current_scene
			world_parent.add_child(item)
			_pick_up_item(item)
			GameEvents.notification_pushed.emit("Unplugged cable — ready to re-route!", "info")
		return

	if col != null and col.has_method("remove_last_part"):
		var removed = col.remove_last_part()
		if removed is Node3D and held_item == null and removed.get("part_id") != null:
			_pick_up_item(removed)

func _pick_up_item(item: Node3D) -> void:
	held_item = item
	held_item.visible = true
	_set_item_physics_enabled(item, false)
	item.reparent(hold_point)
	item.position = Vector3.ZERO
	item.rotation = Vector3.ZERO

func _set_item_physics_enabled(item: Node, enabled: bool) -> void:
	if item is RigidBody3D:
		item.freeze = not enabled
	for child in item.get_children():
		if child is CollisionShape3D:
			child.disabled = not enabled

func _handle_move_rig() -> void:
	if moving_rig != null or held_item != null or active_start_port != null:
		return
	if raycast.is_colliding() and raycast.get_collider() is PCRig:
		var rig := raycast.get_collider() as PCRig
		moving_rig = rig
		_moving_rig_prev_pos = rig.global_position
		_moving_rig_prev_yaw = rig.rotation.y
		_placement_yaw = rig.rotation.y
		rig.prepare_for_pickup()
		GameEvents.notification_pushed.emit("Carrying PC Case — aim at a surface & press [E] to place ([Q] Cancel)", "info")

func _cancel_move_rig() -> void:
	if moving_rig == null:
		return
	moving_rig.finish_placement(_moving_rig_prev_pos, _moving_rig_prev_yaw)
	moving_rig = null
	_clear_placement_ghost()

func get_held_label() -> String:
	if moving_rig != null:
		return "Moving PC Case  ([E] Place  [R] Rotate  [Q] Cancel)"
	if active_start_port != null:
		return "Wiring %s Cable from %s  ([Right-Click / Q] Cancel)" % [active_start_port.cable_kind.capitalize(), active_start_port.port_label]
	if held_item == null:
		return ""
	var pid := str(held_item.get("part_id"))
	var pdata := PartCatalog.get_part(pid)
	var pname := str(pdata.get("name", pid))
	return "%s  ([Q] Drop  [R] Rotate)" % pname

func get_held_item_name() -> String:
	return get_held_label()
