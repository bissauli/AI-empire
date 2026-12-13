class_name PCWorkbenchMode
extends Node

signal state_changed()

enum Tool { INSTALL, REMOVE, PASTE, CABLES }

const MIN_ZOOM := 0.38
const MAX_ZOOM := 1.25
const DEFAULT_ZOOM := 0.78
const ORBIT_SENSITIVITY := 0.006

var player: PlayerController = null
var active_rig: PCRig = null
var is_active: bool = false
var current_tool: int = Tool.INSTALL
var selected_install_item: HardwareItem = null
var selected_cable_start: String = ""
var hover_tooltip: String = ""

var _camera: Camera3D = null
var _yaw: float = 0.0
var _pitch: float = 0.22
var _distance: float = DEFAULT_ZOOM
var _dragging: bool = false
var _hidden_obstructions: Array[Node3D] = []

func _ready() -> void:
	_camera = Camera3D.new()
	_camera.name = "WorkbenchCamera3D"
	_camera.fov = 56.0
	_camera.near = 0.03
	_camera.current = false
	add_child(_camera)

	GameEvents.build_mode_requested.connect(_on_build_mode_requested)
	GameEvents.build_mode_closed.connect(_on_build_mode_closed)

func setup(p_player: PlayerController) -> void:
	player = p_player

func _on_build_mode_requested(rig_node: Node) -> void:
	if not (rig_node is PCRig):
		return
	active_rig = rig_node as PCRig
	is_active = true
	_dragging = false
	current_tool = Tool.INSTALL
	selected_install_item = null
	selected_cable_start = ""
	hover_tooltip = ""

	if player != null and player.held_item is HardwareItem:
		var hi := player.held_item as HardwareItem
		var st := int(hi.spec.get("slot_type", -1))
		if st != PartCatalog.SlotType.CABLE and st != PartCatalog.SlotType.COOLING_PROP and st != PartCatalog.SlotType.INFRA_PROP:
			selected_install_item = hi

	_hide_nearby_obstructions()
	set_view_preset("interior", true)
	_camera.current = true
	_sync_rig_pick_mode()
	state_changed.emit()

func _on_build_mode_closed() -> void:
	if not is_active:
		return
	is_active = false
	_dragging = false
	hover_tooltip = ""
	selected_install_item = null
	selected_cable_start = ""
	if active_rig != null and is_instance_valid(active_rig):
		active_rig.clear_install_preview()
		active_rig.clear_slot_highlights()
		active_rig.set_build_pick_mode("NONE")
	active_rig = null
	_restore_obstructions()
	_camera.current = false
	if player != null and player.camera != null:
		player.camera.current = true
	state_changed.emit()

func exit_build_mode() -> void:
	if is_active:
		GameEvents.build_mode_closed.emit()

func set_tool(tool_idx: int) -> void:
	current_tool = tool_idx
	selected_cable_start = ""
	hover_tooltip = ""
	if tool_idx != Tool.INSTALL:
		selected_install_item = null
	if active_rig != null and is_instance_valid(active_rig):
		active_rig.clear_install_preview()
		active_rig.clear_slot_highlights()
		_sync_rig_pick_mode()
	state_changed.emit()

func select_install_item(item: HardwareItem) -> void:
	current_tool = Tool.INSTALL
	selected_install_item = item
	if active_rig != null and is_instance_valid(active_rig):
		_sync_rig_pick_mode()
		if item != null:
			active_rig.show_install_preview(item)
		else:
			active_rig.clear_install_preview()
	state_changed.emit()

func set_view_preset(preset_name: String, snap: bool = false) -> void:
	if active_rig == null:
		return
	var rig_yaw := active_rig.global_rotation.y
	match preset_name:
		"interior":
			_yaw = rig_yaw - PI * 0.36
			_pitch = 0.22
			_distance = 0.78
		"rear":
			_yaw = rig_yaw + PI
			_pitch = 0.14
			_distance = 0.72
		"front":
			_yaw = rig_yaw
			_pitch = 0.14
			_distance = 0.72
		"top":
			_yaw = rig_yaw - PI * 0.5
			_pitch = 0.92
			_distance = 0.86
	if snap:
		_update_camera_transform(true)

func _sync_rig_pick_mode() -> void:
	if active_rig == null:
		return
	match current_tool:
		Tool.CABLES: active_rig.set_build_pick_mode("CABLES")
		Tool.REMOVE: active_rig.set_build_pick_mode("REMOVE")
		Tool.PASTE: active_rig.set_build_pick_mode("PASTE")
		_: active_rig.set_build_pick_mode("INSTALL")

func _hide_nearby_obstructions() -> void:
	_restore_obstructions()
	if active_rig == null:
		return
	var world := active_rig.get_parent()
	if world == null:
		return
	var mon := world.find_child("DeskMonitor", true, false) as Node3D
	if mon != null and mon.visible and mon.global_position.distance_to(active_rig.global_position) < 1.25:
		mon.visible = false
		_hidden_obstructions.append(mon)

func _restore_obstructions() -> void:
	for n in _hidden_obstructions:
		if is_instance_valid(n):
			n.visible = true
	_hidden_obstructions.clear()

func _process(delta: float) -> void:
	if not is_active or active_rig == null or not is_instance_valid(active_rig):
		return
	var kb_yaw := Input.get_axis("move_left", "move_right")
	var kb_pitch := Input.get_axis("move_forward", "move_back")
	if absf(kb_yaw) > 0.01 or absf(kb_pitch) > 0.01:
		_yaw += kb_yaw * delta * 2.2
		_pitch = clampf(_pitch + kb_pitch * delta * 1.6, deg_to_rad(-15.0), deg_to_rad(65.0))
	_update_camera_transform(false, delta)
	_update_hover_pick()

func _update_camera_transform(snap: bool, delta: float = 0.0) -> void:
	if active_rig == null:
		return
	var pivot := active_rig.global_position + Vector3(0.0, 0.24, 0.0)
	var horiz := cos(_pitch) * _distance
	var offset := Vector3(
		sin(_yaw) * horiz,
		sin(_pitch) * _distance,
		cos(_yaw) * horiz
	)
	var target_pos := pivot + offset
	if snap:
		_camera.global_position = target_pos
	else:
		_camera.global_position = _camera.global_position.lerp(target_pos, clampf(delta * 14.0, 0.0, 1.0))
	_camera.look_at(pivot, Vector3.UP)

func _raycast_build_scene(mask: int) -> Dictionary:
	if not is_inside_tree() or _camera == null:
		return {}
	var mouse_pos := get_viewport().get_mouse_position()
	var origin := _camera.project_ray_origin(mouse_pos)
	var dir := _camera.project_ray_normal(mouse_pos)
	var query := PhysicsRayQueryParameters3D.create(origin, origin + dir * 4.0, mask)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	return _camera.get_world_3d().direct_space_state.intersect_ray(query)

func _update_hover_pick() -> void:
	if active_rig == null:
		hover_tooltip = ""
		return

	if current_tool == Tool.INSTALL:
		if selected_install_item != null and is_instance_valid(selected_install_item):
			if not active_rig.side_panel_open and int(selected_install_item.spec.get("slot_type", -1)) != PartCatalog.SlotType.CASE:
				active_rig.clear_install_preview()
				active_rig.set_slot_highlight("SIDE_PANEL", Color(0.25, 0.88, 1.0))
				hover_tooltip = "[Left-Click] Unscrew & Remove Side Panel First"
				return
			active_rig.clear_slot_highlights()
			active_rig.show_install_preview(selected_install_item)
			var hit := _raycast_build_scene(8 | 2)
			if not hit.is_empty():
				var check := active_rig.can_install(selected_install_item)
				if bool(check.get("ok", false)):
					hover_tooltip = "[Left-Click] Install %s into %s" % [str(selected_install_item.spec.get("name", "")), str(check.get("slot_name", ""))]
				else:
					hover_tooltip = str(check.get("reason", "Cannot install"))
			else:
				hover_tooltip = "Click on the PC to install %s" % str(selected_install_item.spec.get("name", ""))
		else:
			active_rig.clear_install_preview()
			var hit8 := _raycast_build_scene(8)
			if not hit8.is_empty() and str(hit8["collider"].get_meta("build_target", "")) == "SIDE_PANEL":
				active_rig.set_slot_highlight("SIDE_PANEL", Color(0.25, 0.88, 1.0))
				hover_tooltip = "[Left-Click] Remove Side Panel"
			else:
				active_rig.clear_slot_highlights()
				hover_tooltip = "Select a part below to install"
	elif current_tool == Tool.REMOVE:
		var hit8 := _raycast_build_scene(8)
		if not hit8.is_empty() and hit8["collider"].has_meta("build_target"):
			var target := str(hit8["collider"].get_meta("build_target"))
			active_rig.set_slot_highlight(target, Color(1.0, 0.35, 0.25))
			if target == "SIDE_PANEL":
				hover_tooltip = "[Left-Click] Remove Side Panel"
			elif active_rig.installed_parts.has(target):
				var pname := str(active_rig.installed_parts[target].get("spec", {}).get("name", target))
				hover_tooltip = "[Left-Click] Remove %s (%s)" % [pname, target]
			else:
				hover_tooltip = ""
		else:
			active_rig.clear_slot_highlights()
			hover_tooltip = "Hover a PC component and Left-Click to remove"
	elif current_tool == Tool.PASTE:
		if active_rig.installed_parts.has("CPU"):
			active_rig.set_slot_highlight("CPU", Color(0.25, 0.90, 1.0))
		var hit8 := _raycast_build_scene(8)
		if not hit8.is_empty() and str(hit8["collider"].get_meta("build_target", "")) == "CPU":
			if active_rig.has_thermal_paste:
				hover_tooltip = "Thermal Paste already applied"
			else:
				hover_tooltip = "[Left-Click] Apply Thermal Paste to CPU"
		else:
			hover_tooltip = "Click on the CPU to apply Thermal Paste"
	elif current_tool == Tool.CABLES:
		active_rig.clear_slot_highlights()
		var hit8 := _raycast_build_scene(8)
		if not hit8.is_empty() and hit8["collider"].has_meta("build_cable_plug"):
			var plug_key := str(hit8["collider"].get_meta("build_cable_plug"))
			var plug_lbl := str(hit8["collider"].get_meta("build_plug_label", plug_key))
			if selected_cable_start == "":
				if plug_key != "psu_out" and bool(active_rig.internal_cables.get(plug_key, false)):
					hover_tooltip = "[Left-Click] Unplug %s" % plug_lbl
				else:
					hover_tooltip = "[Left-Click] Connect %s" % plug_lbl
			else:
				hover_tooltip = "[Left-Click] Plug into %s" % plug_lbl
		else:
			hover_tooltip = "Click a glowing orange header to connect internal PSU cable"

func _handle_left_click_3d() -> void:
	if active_rig == null:
		return

	if current_tool == Tool.INSTALL:
		if selected_install_item != null and is_instance_valid(selected_install_item):
			if not active_rig.side_panel_open and int(selected_install_item.spec.get("slot_type", -1)) != PartCatalog.SlotType.CASE:
				var hit_sp := _raycast_build_scene(8)
				if not hit_sp.is_empty() and str(hit_sp["collider"].get_meta("build_target", "")) == "SIDE_PANEL":
					active_rig.toggle_side_panel(true)
					_sync_rig_pick_mode()
					state_changed.emit()
					return
			var was_held := (player != null and player.held_item == selected_install_item)
			var installed_ok := active_rig.install_part(selected_install_item)
			if installed_ok:
				if was_held:
					player.held_item = null
				selected_install_item = null
				state_changed.emit()
		else:
			var hit8 := _raycast_build_scene(8)
			if not hit8.is_empty() and str(hit8["collider"].get_meta("build_target", "")) == "SIDE_PANEL":
				active_rig.toggle_side_panel(true)
				state_changed.emit()
	elif current_tool == Tool.REMOVE:
		var hit8 := _raycast_build_scene(8)
		if not hit8.is_empty() and hit8["collider"].has_meta("build_target"):
			var target := str(hit8["collider"].get_meta("build_target"))
			var res := active_rig.remove_part_in_slot(target)
			var msg := str(res.get("message", ""))
			if msg != "":
				GameEvents.notification_pushed.emit(msg, "info" if bool(res.get("ok", false)) else "warning")
			state_changed.emit()
	elif current_tool == Tool.PASTE:
		var hit8 := _raycast_build_scene(8)
		if not hit8.is_empty() and str(hit8["collider"].get_meta("build_target", "")) == "CPU":
			var res := active_rig.apply_thermal_paste()
			GameEvents.notification_pushed.emit(str(res.get("message", "")), "success" if bool(res.get("ok", false)) else "warning")
			state_changed.emit()
	elif current_tool == Tool.CABLES:
		var hit8 := _raycast_build_scene(8)
		if not hit8.is_empty() and hit8["collider"].has_meta("build_cable_plug"):
			var plug_key := str(hit8["collider"].get_meta("build_cable_plug"))
			if plug_key == "psu_out":
				selected_cable_start = "psu_out"
				GameEvents.notification_pushed.emit("Click a motherboard/CPU/GPU header to route PSU cable!", "info")
			elif bool(active_rig.internal_cables.get(plug_key, false)):
				active_rig.disconnect_internal_cable(plug_key)
				_sync_rig_pick_mode()
				state_changed.emit()
			else:
				var res := active_rig.connect_internal_cable(plug_key)
				GameEvents.notification_pushed.emit(str(res.get("message", "")), "success" if bool(res.get("ok", false)) else "warning")
				selected_cable_start = ""
				_sync_rig_pick_mode()
				state_changed.emit()

func _input(event: InputEvent) -> void:
	if not is_active:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if (mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE) and not mb.pressed:
			_dragging = false

func _unhandled_input(event: InputEvent) -> void:
	if not is_active:
		return

	if event.is_action_pressed("build_mode") or event.is_action_pressed("ui_cancel"):
		exit_build_mode()
		get_viewport().set_input_as_handled()
		return

	if event is InputEventKey and (event as InputEventKey).pressed:
		match (event as InputEventKey).keycode:
			KEY_1:
				set_tool(Tool.INSTALL)
				get_viewport().set_input_as_handled()
				return
			KEY_2:
				set_tool(Tool.REMOVE)
				get_viewport().set_input_as_handled()
				return
			KEY_3:
				set_tool(Tool.PASTE)
				get_viewport().set_input_as_handled()
				return
			KEY_4:
				set_tool(Tool.CABLES)
				get_viewport().set_input_as_handled()
				return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE:
			_dragging = mb.pressed
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			_handle_left_click_3d()
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_distance = clampf(_distance - 0.08, MIN_ZOOM, MAX_ZOOM)
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_distance = clampf(_distance + 0.08, MIN_ZOOM, MAX_ZOOM)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		_yaw -= mm.relative.x * ORBIT_SENSITIVITY
		_pitch = clampf(_pitch + mm.relative.y * ORBIT_SENSITIVITY, deg_to_rad(-15.0), deg_to_rad(65.0))
		get_viewport().set_input_as_handled()
