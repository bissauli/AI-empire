class_name PCBuildOverlay
extends CanvasLayer

const NEARBY_RADIUS := 4.5

var active_rig: PCRig = null
var player: PlayerController = null
var workbench_mode: PCWorkbenchMode = null

var _root: Control
var _view_btns: Dictionary = {}
var _status_lbl: Label
var _boot_btn: Button
var _hover_pill: PanelContainer
var _hover_lbl: Label

var _tool_btns: Dictionary = {}
var _side_panel_btn: Button
var _context_strip: HBoxContainer
var _context_scroll: ScrollContainer
var _progress_lbl: Label

func _ready() -> void:
	layer = 20
	_build_ui()
	visible = false

	GameEvents.build_mode_requested.connect(_on_build_mode_requested)
	GameEvents.build_mode_closed.connect(_on_build_mode_closed)
	GameEvents.rig_updated.connect(_on_rig_updated)

func setup(p_player: PlayerController, p_wb_mode: PCWorkbenchMode = null) -> void:
	player = p_player
	workbench_mode = p_wb_mode
	if workbench_mode != null and not workbench_mode.state_changed.is_connected(refresh):
		workbench_mode.state_changed.connect(refresh)

func _get_wb_mode() -> PCWorkbenchMode:
	if workbench_mode != null and is_instance_valid(workbench_mode):
		return workbench_mode
	var found := get_tree().get_root().find_child("PCWorkbenchMode", true, false)
	if found is PCWorkbenchMode:
		workbench_mode = found as PCWorkbenchMode
		if not workbench_mode.state_changed.is_connected(refresh):
			workbench_mode.state_changed.connect(refresh)
	return workbench_mode

func _get_player() -> PlayerController:
	if player != null and is_instance_valid(player):
		return player
	var found := get_tree().get_root().find_child("PlayerController", true, false)
	if found is PlayerController:
		player = found as PlayerController
	return player

func _on_build_mode_requested(rig_node: Node) -> void:
	if not (rig_node is PCRig):
		return
	active_rig = rig_node as PCRig
	visible = true
	_get_wb_mode()
	refresh()

func _on_build_mode_closed() -> void:
	visible = false
	active_rig = null
	if _hover_pill != null:
		_hover_pill.visible = false

func _on_rig_updated(rig_id: String, _stats: Dictionary) -> void:
	if not visible or active_rig == null:
		return
	if active_rig.rig_id == rig_id:
		refresh()

func _process(_delta: float) -> void:
	if not visible:
		return
	var wb := _get_wb_mode()
	if wb == null or wb.hover_tooltip == "":
		_hover_pill.visible = false
	else:
		_hover_lbl.text = wb.hover_tooltip
		_hover_pill.visible = true
		var mp := get_viewport().get_mouse_position()
		_hover_pill.position = Vector2(mp.x + 18.0, mp.y - 16.0)

func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	# 1. Top Compact Bar (Camera Views + Status + Test Boot + Exit)
	var top_bar := _make_panel(Color(0.07, 0.09, 0.13, 0.88))
	top_bar.anchor_left = 0.02
	top_bar.anchor_top = 0.02
	top_bar.anchor_right = 0.98
	top_bar.anchor_bottom = 0.02
	top_bar.offset_bottom = 48.0
	_root.add_child(top_bar)

	var top_hbox := HBoxContainer.new()
	top_hbox.add_theme_constant_override("separation", 8)
	top_bar.add_child(top_hbox)

	var cam_lbl := Label.new()
	cam_lbl.text = "VIEW:"
	cam_lbl.add_theme_color_override("font_color", Color(0.55, 0.78, 0.98))
	top_hbox.add_child(cam_lbl)

	for preset in [["interior", "Interior"], ["rear", "Rear I/O"], ["front", "Front"], ["top", "Top"]]:
		var btn := Button.new()
		btn.text = preset[1]
		var pid: String = preset[0]
		btn.pressed.connect(func():
			var wb := _get_wb_mode()
			if wb != null:
				wb.set_view_preset(pid, false)
		)
		top_hbox.add_child(btn)
		_view_btns[pid] = btn

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_hbox.add_child(spacer)

	_status_lbl = Label.new()
	_status_lbl.text = "Status"
	top_hbox.add_child(_status_lbl)

	_boot_btn = Button.new()
	_boot_btn.text = "Test Boot"
	_boot_btn.pressed.connect(_on_test_boot)
	top_hbox.add_child(_boot_btn)

	var exit_btn := Button.new()
	exit_btn.text = "Exit [F / Esc]"
	exit_btn.pressed.connect(func():
		var wb := _get_wb_mode()
		if wb != null:
			wb.exit_build_mode()
	)
	top_hbox.add_child(exit_btn)

	# 2. Bottom PCBS Dock (Tools + Contextual Parts / Cables Strip)
	var bottom_dock := _make_panel(Color(0.07, 0.09, 0.13, 0.90))
	bottom_dock.anchor_left = 0.04
	bottom_dock.anchor_top = 1.0
	bottom_dock.anchor_right = 0.96
	bottom_dock.anchor_bottom = 1.0
	bottom_dock.offset_top = -126.0
	bottom_dock.offset_bottom = -14.0
	_root.add_child(bottom_dock)

	var dock_vbox := VBoxContainer.new()
	dock_vbox.add_theme_constant_override("separation", 8)
	bottom_dock.add_child(dock_vbox)

	var tool_row := HBoxContainer.new()
	tool_row.add_theme_constant_override("separation", 8)
	dock_vbox.add_child(tool_row)

	var tools := [
		[PCWorkbenchMode.Tool.INSTALL, "[1] Install Part"],
		[PCWorkbenchMode.Tool.REMOVE, "[2] Remove Part"],
		[PCWorkbenchMode.Tool.PASTE, "[3] Thermal Paste"],
		[PCWorkbenchMode.Tool.CABLES, "[4] Internal Cables"]
	]
	for t in tools:
		var t_idx: int = t[0]
		var btn := Button.new()
		btn.text = t[1]
		btn.pressed.connect(func():
			var wb := _get_wb_mode()
			if wb != null:
				wb.set_tool(t_idx)
		)
		tool_row.add_child(btn)
		_tool_btns[t_idx] = btn

	_side_panel_btn = Button.new()
	_side_panel_btn.text = "Side Panel: Closed"
	_side_panel_btn.pressed.connect(_on_toggle_side_panel)
	tool_row.add_child(_side_panel_btn)

	var hint_lbl := Label.new()
	hint_lbl.text = "Right-Drag / WASD: Orbit  |  Scroll: Zoom  |  Left-Click 3D PC: Interact"
	hint_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint_lbl.add_theme_color_override("font_color", Color(0.70, 0.78, 0.88))
	hint_lbl.add_theme_font_size_override("font_size", 12)
	tool_row.add_child(hint_lbl)

	_context_scroll = ScrollContainer.new()
	_context_scroll.custom_minimum_size = Vector2(0, 46)
	_context_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	dock_vbox.add_child(_context_scroll)

	_context_strip = HBoxContainer.new()
	_context_strip.add_theme_constant_override("separation", 8)
	_context_scroll.add_child(_context_strip)

	_progress_lbl = Label.new()
	_progress_lbl.add_theme_font_size_override("font_size", 11)
	_progress_lbl.add_theme_color_override("font_color", Color(0.65, 0.78, 0.90))
	dock_vbox.add_child(_progress_lbl)

	# 3. Floating 3D Cursor Hover Tooltip
	_hover_pill = _make_panel(Color(0.05, 0.07, 0.11, 0.92))
	_hover_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hover_pill.visible = false
	_root.add_child(_hover_pill)

	_hover_lbl = Label.new()
	_hover_lbl.add_theme_color_override("font_color", Color(0.32, 0.95, 1.0))
	_hover_lbl.add_theme_font_size_override("font_size", 13)
	_hover_pill.add_child(_hover_lbl)

func _make_panel(bg: Color) -> PanelContainer:
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = Color(0.24, 0.52, 0.78, 0.78)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", sb)
	return panel

func refresh() -> void:
	if active_rig == null:
		return
	var p := _get_player()
	var wb := _get_wb_mode()
	var cur_tool := wb.current_tool if wb != null else PCWorkbenchMode.Tool.INSTALL

	# Side panel button
	_side_panel_btn.text = "Close Side Panel" if active_rig.side_panel_open else "Remove Side Panel"

	# Tool button highlight
	for t_idx in _tool_btns.keys():
		var btn: Button = _tool_btns[t_idx]
		if t_idx == cur_tool:
			btn.add_theme_color_override("font_color", Color(0.28, 0.96, 1.0))
		else:
			btn.remove_theme_color_override("font_color")

	# Status Pill
	var errors: Array[String] = active_rig.diagnose_boot()
	if errors.is_empty():
		_status_lbl.text = "READY TO BOOT"
		_status_lbl.add_theme_color_override("font_color", Color(0.30, 0.96, 0.52))
	else:
		_status_lbl.text = "NEXT: " + errors[0]
		_status_lbl.add_theme_color_override("font_color", Color(1.0, 0.65, 0.30))
	_boot_btn.text = "Power Off" if active_rig.is_powered else "Test Boot"

	# Contextual Bottom Strip
	for c in _context_strip.get_children():
		c.queue_free()

	if cur_tool == PCWorkbenchMode.Tool.INSTALL:
		var candidates := _get_nearby_installable_parts()
		if candidates.is_empty():
			var empty_lbl := Label.new()
			empty_lbl.text = "No loose PC components nearby on workbench."
			empty_lbl.add_theme_color_override("font_color", Color(0.70, 0.75, 0.82))
			_context_strip.add_child(empty_lbl)
		else:
			for hi in candidates:
				var pname := str(hi.spec.get("name", hi.part_id))
				var st_name := PartCatalog.slot_type_name(int(hi.spec.get("slot_type", -1)))
				var btn := Button.new()
				var is_sel := (wb != null and wb.selected_install_item == hi)
				btn.text = ("%s%s [%s]" % ["▶ " if is_sel else "", pname, st_name])
				if is_sel:
					btn.add_theme_color_override("font_color", Color(0.30, 0.98, 0.55))
				btn.pressed.connect(func():
					if wb != null:
						if wb.selected_install_item == hi:
							var was_held := (p != null and p.held_item == hi)
							if active_rig.install_part(hi):
								if was_held:
									p.held_item = null
								wb.selected_install_item = null
								refresh()
						else:
							wb.select_install_item(hi)
				)
				_context_strip.add_child(btn)
	elif cur_tool == PCWorkbenchMode.Tool.REMOVE:
		var lbl := Label.new()
		lbl.text = "REMOVE MODE: Click any highlighted 3D component on the PC to remove it back to the workbench."
		lbl.add_theme_color_override("font_color", Color(1.0, 0.62, 0.48))
		_context_strip.add_child(lbl)
	elif cur_tool == PCWorkbenchMode.Tool.PASTE:
		var lbl := Label.new()
		lbl.text = "THERMAL PASTE: %s" % ("Applied to CPU!" if active_rig.has_thermal_paste else "Click directly on the 3D CPU inside the case to apply paste.")
		lbl.add_theme_color_override("font_color", Color(0.35, 0.95, 0.65) if active_rig.has_thermal_paste else Color(0.35, 0.90, 1.0))
		_context_strip.add_child(lbl)
	elif cur_tool == PCWorkbenchMode.Tool.CABLES:
		for pair in [["atx_24", "24-Pin ATX"], ["cpu_8", "8-Pin CPU"], ["gpu_8", "8-Pin GPU"]]:
			var k: String = pair[0]
			var label: String = pair[1]
			var ok := bool(active_rig.internal_cables.get(k, false))
			var btn := Button.new()
			btn.text = "%s: %s" % [label, "CONNECTED" if ok else "Connect"]
			if ok:
				btn.add_theme_color_override("font_color", Color(0.32, 0.95, 0.55))
			btn.pressed.connect(func():
				if ok:
					active_rig.disconnect_internal_cable(k)
				else:
					var res := active_rig.connect_internal_cable(k)
					GameEvents.notification_pushed.emit(str(res.get("message", "")), "success" if bool(res.get("ok", false)) else "warning")
				if wb != null:
					wb._sync_rig_pick_mode()
				refresh()
			)
			_context_strip.add_child(btn)
		var auto_btn := Button.new()
		auto_btn.text = "Quick Route All"
		auto_btn.pressed.connect(func():
			var cnt := active_rig.connect_all_internal_cables()
			GameEvents.notification_pushed.emit("Routed %d internal cable(s)!" % cnt, "success" if cnt > 0 else "info")
			if wb != null:
				wb._sync_rig_pick_mode()
			refresh()
		)
		_context_strip.add_child(auto_btn)

	if _progress_lbl != null:
		var st := active_rig.get_stats()
		var steps := [
			["Panel", active_rig.side_panel_open],
			["Mobo", bool(st.get("has_mobo", false))],
			["CPU", bool(st.get("has_cpu", false))],
			["Paste", active_rig.has_thermal_paste],
			["Cooler", bool(st.get("has_cooler", false))],
			["RAM", bool(st.get("has_ram", false))],
			["SSD", bool(st.get("has_storage", false))],
			["PSU", bool(st.get("has_psu", false))],
			["GPU", bool(st.get("has_gpu", false))],
			["Cables", bool(active_rig.internal_cables.get("atx_24", false)) and bool(active_rig.internal_cables.get("cpu_8", false)) and bool(active_rig.internal_cables.get("gpu_8", false))]
		]
		var parts_str: Array[String] = []
		for s in steps:
			parts_str.append(("%s %s" % ["[v]" if bool(s[1]) else "[ ]", str(s[0])]))
		_progress_lbl.text = "BUILD: " + "  ->  ".join(parts_str)

func _get_nearby_installable_parts() -> Array[HardwareItem]:
	var out: Array[HardwareItem] = []
	var p := _get_player()
	if p != null and p.held_item is HardwareItem:
		var h := p.held_item as HardwareItem
		if _is_internal_part(h):
			out.append(h)
	for node in get_tree().get_nodes_in_group("hardware_items"):
		if node is HardwareItem and is_instance_valid(node):
			var hi := node as HardwareItem
			if out.has(hi) or not _is_internal_part(hi):
				continue
			if hi.global_position.distance_to(active_rig.global_position) <= NEARBY_RADIUS:
				out.append(hi)
	return out

func _is_internal_part(hi: HardwareItem) -> bool:
	var st := int(hi.spec.get("slot_type", -1))
	return st != PartCatalog.SlotType.CABLE and st != PartCatalog.SlotType.COOLING_PROP and st != PartCatalog.SlotType.INFRA_PROP and st != PartCatalog.SlotType.CASE

func _on_toggle_side_panel() -> void:
	if active_rig == null:
		return
	active_rig.toggle_side_panel(not active_rig.side_panel_open)
	var wb := _get_wb_mode()
	if wb != null:
		wb._sync_rig_pick_mode()
	refresh()

func _on_test_boot() -> void:
	if active_rig == null:
		return
	active_rig.toggle_power()
	refresh()
