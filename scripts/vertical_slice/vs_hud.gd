class_name VSHUD
extends CanvasLayer

var _crosshair_box: Control = null
var _crosshair_dot: ColorRect = null
var _room_prompt_lbl: Label = null
var _room_warn_lbl: Label = null
var _cable_bar_lbl: Label = null
var _held_lbl: Label = null

var _inspect_top_bar: PanelContainer = null
var _inspect_title_lbl: Label = null
var _panel_btn: Button = null
var _power_btn: Button = null
var _inspect_bottom_bar: PanelContainer = null
var _inspect_tray_box: HBoxContainer = null
var _cursor_pill: PanelContainer = null
var _cursor_pill_lbl: Label = null

var _checklist_panel: PanelContainer = null
var _checklist_body: VBoxContainer = null
var _step_labels: Array[Label] = []
var _toast_box: VBoxContainer = null
var _capture_hint: PanelContainer = null

var _is_inspecting: bool = false
var _cursor_text: String = ""
var _cursor_is_error: bool = false
var _checklist_visible: bool = true

var _on_view_preset: Callable = Callable()
var _on_undo: Callable = Callable()
var _on_redo: Callable = Callable()
var _on_back: Callable = Callable()
var _on_select_bench_part: Callable = Callable()
var _on_toggle_panel: Callable = Callable()
var _on_toggle_power: Callable = Callable()


func _ready() -> void:
	layer = 15
	_build_ui()
	GameEvents.notification_pushed.connect(_on_notification_pushed)


func bind_callbacks(
	p_view_preset: Callable,
	p_undo: Callable,
	p_redo: Callable,
	p_back: Callable,
	p_select_part: Callable
) -> void:
	_on_view_preset = p_view_preset
	_on_undo = p_undo
	_on_redo = p_redo
	_on_back = p_back
	_on_select_bench_part = p_select_part


func bind_inspect_actions(p_toggle_panel: Callable, p_toggle_power: Callable) -> void:
	_on_toggle_panel = p_toggle_panel
	_on_toggle_power = p_toggle_power


func update_inspect_controls(has_panel: bool, panel_open: bool, can_power: bool, is_powered: bool) -> void:
	if _panel_btn != null:
		_panel_btn.visible = has_panel
		_panel_btn.text = "Close Lid" if panel_open else "Open Lid"
	if _power_btn != null:
		_power_btn.visible = can_power
		_power_btn.text = "Power Off" if is_powered else "Power On"


func _process(_delta: float) -> void:
	if _is_inspecting and _cursor_pill != null:
		if _cursor_text.is_empty():
			_cursor_pill.visible = false
		else:
			_cursor_pill.visible = true
			_cursor_pill_lbl.text = _cursor_text
			_cursor_pill_lbl.add_theme_color_override(
				"font_color",
				Color(1.0, 0.36, 0.36) if _cursor_is_error else Color(0.32, 0.96, 1.0)
			)
			var mp := get_viewport().get_mouse_position()
			_cursor_pill.position = Vector2(mp.x + 18.0, mp.y - 14.0)
	elif _cursor_pill != null:
		_cursor_pill.visible = false


func set_inspect_mode(active: bool, title: String = "") -> void:
	_is_inspecting = active
	if _crosshair_box != null:
		_crosshair_box.visible = not active
	if _inspect_top_bar != null:
		_inspect_top_bar.visible = active
	if _inspect_bottom_bar != null:
		_inspect_bottom_bar.visible = active
	if _inspect_title_lbl != null and not title.is_empty():
		_inspect_title_lbl.text = "INSPECT: " + title


func set_room_prompt(prompt: String, warning_text: String = "") -> void:
	if _room_prompt_lbl == null:
		return
	if prompt.is_empty():
		_room_prompt_lbl.visible = false
		_crosshair_dot.color = Color(0.92, 0.95, 1.0, 0.80)
		_crosshair_dot.size = Vector2(5, 5)
		_crosshair_dot.position = Vector2(-2.5, -2.5)
	else:
		_room_prompt_lbl.text = prompt
		_room_prompt_lbl.visible = true
		_crosshair_dot.color = Color(0.26, 0.94, 1.0, 0.98)
		_crosshair_dot.size = Vector2(8, 8)
		_crosshair_dot.position = Vector2(-4, -4)

	if _room_warn_lbl != null:
		_room_warn_lbl.visible = not warning_text.is_empty()
		_room_warn_lbl.text = warning_text


func set_cursor_tooltip(text: String, is_error: bool = false) -> void:
	_cursor_text = text
	_cursor_is_error = is_error


func set_cable_meter(active: bool, dist: float = 0.0, max_len: float = 2.6, locked: bool = false) -> void:
	if _cable_bar_lbl == null:
		return
	if not active:
		_cable_bar_lbl.visible = false
		return
	var over := dist > max_len
	_cable_bar_lbl.visible = true
	_cable_bar_lbl.text = "POWER CABLE  %.1fm / %.1fm  %s" % [
		dist,
		max_len,
		"(TOO FAR!)" if over else ("(READY — [LMB] Plug)" if locked else "([RMB / Esc] Cancel)")
	]
	_cable_bar_lbl.add_theme_color_override(
		"font_color",
		Color(1.0, 0.30, 0.30) if over else (Color(0.30, 1.0, 0.55) if locked else Color(1.0, 0.84, 0.30))
	)


func set_held_text(text: String) -> void:
	if _held_lbl == null:
		return
	_held_lbl.visible = not text.is_empty()
	_held_lbl.text = text


func set_bench_parts(actors: Array[VSPartActor], selected_actor: VSPartActor) -> void:
	if _inspect_tray_box == null:
		return
	for c in _inspect_tray_box.get_children():
		c.queue_free()
	if actors.is_empty():
		var lbl := Label.new()
		lbl.text = "No loose parts on workbench."
		lbl.add_theme_color_override("font_color", Color(0.68, 0.74, 0.82))
		_inspect_tray_box.add_child(lbl)
		return
	for act in actors:
		if act == null or not is_instance_valid(act) or act.part_data == null:
			continue
		var btn := Button.new()
		var is_sel := act == selected_actor
		btn.text = ("%s%s" % ["▶ " if is_sel else "", act.part_data.display_name])
		if is_sel:
			btn.add_theme_color_override("font_color", Color(0.30, 0.98, 0.55))
		var target_act := act
		btn.pressed.connect(func() -> void:
			if _on_select_bench_part.is_valid():
				_on_select_bench_part.call(target_act)
		)
		_inspect_tray_box.add_child(btn)


func update_checklist(steps_done: Array[bool]) -> void:
	var labels := [
		"Mount 4U Server in Rack ([F] Rack)",
		"Open Lid & Install GPU ([F] Server)",
		"Plug AC Power (Wall → Rack → Server)",
		"Power On Server ([LMB] Button)",
		"Remove Part & Undo ([LMB] / [Ctrl+Z])"
	]
	for i in range(mini(_step_labels.size(), labels.size())):
		var done := i < steps_done.size() and steps_done[i]
		_step_labels[i].text = "%s %s" % ["[x]" if done else "[ ]", labels[i]]
		_step_labels[i].add_theme_color_override(
			"font_color",
			Color(0.32, 0.95, 0.62) if done else Color(0.86, 0.90, 0.96)
		)


func toggle_checklist() -> void:
	_checklist_visible = not _checklist_visible
	if _checklist_body != null:
		_checklist_body.visible = _checklist_visible


func set_capture_hint_visible(show: bool) -> void:
	if _capture_hint != null:
		_capture_hint.visible = show


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# 1. Room Crosshair & Prompts
	_crosshair_box = Control.new()
	_crosshair_box.set_anchors_preset(Control.PRESET_CENTER)
	_crosshair_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_crosshair_box)

	_crosshair_dot = ColorRect.new()
	_crosshair_dot.color = Color(0.92, 0.95, 1.0, 0.85)
	_crosshair_dot.size = Vector2(5, 5)
	_crosshair_dot.position = Vector2(-2.5, -2.5)
	_crosshair_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair_box.add_child(_crosshair_dot)

	_room_prompt_lbl = Label.new()
	_room_prompt_lbl.position = Vector2(-240, 18)
	_room_prompt_lbl.custom_minimum_size = Vector2(480, 26)
	_room_prompt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_room_prompt_lbl.add_theme_font_size_override("font_size", 14)
	_room_prompt_lbl.add_theme_color_override("font_color", Color(0.30, 0.95, 1.0))
	_room_prompt_lbl.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.92))
	_room_prompt_lbl.add_theme_constant_override("outline_size", 3)
	_room_prompt_lbl.visible = false
	_crosshair_box.add_child(_room_prompt_lbl)

	_room_warn_lbl = Label.new()
	_room_warn_lbl.position = Vector2(-260, 44)
	_room_warn_lbl.custom_minimum_size = Vector2(520, 22)
	_room_warn_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_room_warn_lbl.add_theme_font_size_override("font_size", 12)
	_room_warn_lbl.add_theme_color_override("font_color", Color(1.0, 0.34, 0.34))
	_room_warn_lbl.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.95))
	_room_warn_lbl.add_theme_constant_override("outline_size", 3)
	_room_warn_lbl.visible = false
	_crosshair_box.add_child(_room_warn_lbl)

	_cable_bar_lbl = Label.new()
	_cable_bar_lbl.set_anchors_preset(Control.PRESET_CENTER)
	_cable_bar_lbl.position = Vector2(-240, -48)
	_cable_bar_lbl.custom_minimum_size = Vector2(480, 24)
	_cable_bar_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cable_bar_lbl.add_theme_font_size_override("font_size", 13)
	_cable_bar_lbl.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.95))
	_cable_bar_lbl.add_theme_constant_override("outline_size", 3)
	_cable_bar_lbl.visible = false
	root.add_child(_cable_bar_lbl)

	# 2. Held Item Pill
	_held_lbl = Label.new()
	_held_lbl.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_held_lbl.position = Vector2(-280, -42)
	_held_lbl.custom_minimum_size = Vector2(560, 26)
	_held_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_held_lbl.add_theme_font_size_override("font_size", 14)
	_held_lbl.add_theme_color_override("font_color", Color(0.96, 0.88, 0.45))
	_held_lbl.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.92))
	_held_lbl.add_theme_constant_override("outline_size", 3)
	_held_lbl.visible = false
	root.add_child(_held_lbl)

	# 3. Inspect Top Bar
	_inspect_top_bar = _make_panel(Color(0.07, 0.09, 0.13, 0.88))
	_inspect_top_bar.anchor_left = 0.02
	_inspect_top_bar.anchor_top = 0.02
	_inspect_top_bar.anchor_right = 0.98
	_inspect_top_bar.anchor_bottom = 0.02
	_inspect_top_bar.offset_bottom = 48.0
	_inspect_top_bar.visible = false
	root.add_child(_inspect_top_bar)

	var top_h := HBoxContainer.new()
	top_h.add_theme_constant_override("separation", 8)
	_inspect_top_bar.add_child(top_h)

	_inspect_title_lbl = Label.new()
	_inspect_title_lbl.text = "INSPECT"
	_inspect_title_lbl.add_theme_color_override("font_color", Color(0.32, 0.90, 1.0))
	top_h.add_child(_inspect_title_lbl)

	for p in [["front", "[1] Front"], ["interior", "[2] Interior"], ["rear", "[3] Rear"], ["top", "[4] Top"]]:
		var b := Button.new()
		b.text = p[1]
		var pname: String = p[0]
		b.pressed.connect(func() -> void:
			if _on_view_preset.is_valid():
				_on_view_preset.call(pname)
		)
		top_h.add_child(b)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_h.add_child(sp)

	_panel_btn = Button.new()
	_panel_btn.text = "Open Lid"
	_panel_btn.visible = false
	_panel_btn.pressed.connect(func() -> void:
		if _on_toggle_panel.is_valid():
			_on_toggle_panel.call()
	)
	top_h.add_child(_panel_btn)

	_power_btn = Button.new()
	_power_btn.text = "Power On"
	_power_btn.visible = false
	_power_btn.pressed.connect(func() -> void:
		if _on_toggle_power.is_valid():
			_on_toggle_power.call()
	)
	top_h.add_child(_power_btn)

	var undo_btn := Button.new()
	undo_btn.text = "Undo [Ctrl+Z]"
	undo_btn.pressed.connect(func() -> void:
		if _on_undo.is_valid():
			_on_undo.call()
	)
	top_h.add_child(undo_btn)

	var redo_btn := Button.new()
	redo_btn.text = "Redo [Ctrl+Y]"
	redo_btn.pressed.connect(func() -> void:
		if _on_redo.is_valid():
			_on_redo.call()
	)
	top_h.add_child(redo_btn)

	var back_btn := Button.new()
	back_btn.text = "Back [Esc / F]"
	back_btn.pressed.connect(func() -> void:
		if _on_back.is_valid():
			_on_back.call()
	)
	top_h.add_child(back_btn)

	# 4. Inspect Bottom Bench Strip
	_inspect_bottom_bar = _make_panel(Color(0.07, 0.09, 0.13, 0.88))
	_inspect_bottom_bar.anchor_left = 0.06
	_inspect_bottom_bar.anchor_top = 1.0
	_inspect_bottom_bar.anchor_right = 0.94
	_inspect_bottom_bar.anchor_bottom = 1.0
	_inspect_bottom_bar.offset_top = -104.0
	_inspect_bottom_bar.offset_bottom = -48.0
	_inspect_bottom_bar.visible = false
	root.add_child(_inspect_bottom_bar)

	var bh := HBoxContainer.new()
	bh.add_theme_constant_override("separation", 10)
	_inspect_bottom_bar.add_child(bh)

	var blbl := Label.new()
	blbl.text = "BENCH PARTS:"
	blbl.add_theme_color_override("font_color", Color(0.55, 0.82, 0.98))
	bh.add_child(blbl)

	_inspect_tray_box = HBoxContainer.new()
	_inspect_tray_box.add_theme_constant_override("separation", 8)
	_inspect_tray_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bh.add_child(_inspect_tray_box)

	var orbit_hint := Label.new()
	orbit_hint.text = "RMB-Drag: Orbit | W/S: Height | Scroll: Zoom"
	orbit_hint.add_theme_color_override("font_color", Color(0.70, 0.78, 0.88))
	orbit_hint.add_theme_font_size_override("font_size", 12)
	bh.add_child(orbit_hint)

	# 5. Cursor Tooltip Pill
	_cursor_pill = _make_panel(Color(0.05, 0.07, 0.11, 0.92))
	_cursor_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cursor_pill.visible = false
	root.add_child(_cursor_pill)

	_cursor_pill_lbl = Label.new()
	_cursor_pill_lbl.add_theme_font_size_override("font_size", 13)
	_cursor_pill.add_child(_cursor_pill_lbl)

	# 6. Top-Left Checklist
	var tl := MarginContainer.new()
	tl.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tl.add_theme_constant_override("margin_left", 14)
	tl.add_theme_constant_override("margin_top", 60)
	tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(tl)

	_checklist_panel = _make_panel(Color(0.06, 0.08, 0.12, 0.84))
	_checklist_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tl.add_child(_checklist_panel)

	var cl_v := VBoxContainer.new()
	cl_v.add_theme_constant_override("separation", 4)
	_checklist_panel.add_child(cl_v)

	var ch := Label.new()
	ch.text = "VERTICAL SLICE LOOP  [H] Toggle"
	ch.add_theme_font_size_override("font_size", 12)
	ch.add_theme_color_override("font_color", Color(0.35, 0.88, 1.0))
	cl_v.add_child(ch)

	_checklist_body = VBoxContainer.new()
	_checklist_body.add_theme_constant_override("separation", 2)
	cl_v.add_child(_checklist_body)

	_step_labels.clear()
	for _i in range(5):
		var sl := Label.new()
		sl.add_theme_font_size_override("font_size", 12)
		_checklist_body.add_child(sl)
		_step_labels.append(sl)
	update_checklist([false, false, false, false, false])

	# 7. Bottom-Right Toasts
	var br := MarginContainer.new()
	br.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	br.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	br.grow_vertical = Control.GROW_DIRECTION_BEGIN
	br.add_theme_constant_override("margin_right", 14)
	br.add_theme_constant_override("margin_bottom", 14)
	br.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(br)

	_toast_box = VBoxContainer.new()
	_toast_box.add_theme_constant_override("separation", 6)
	_toast_box.alignment = BoxContainer.ALIGNMENT_END
	_toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	br.add_child(_toast_box)

	# 8. Subtle Top-Right Hotkey Hint
	var tr := MarginContainer.new()
	tr.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tr.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	tr.add_theme_constant_override("margin_right", 14)
	tr.add_theme_constant_override("margin_top", 60)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(tr)

	var hint_pill := _make_panel(Color(0.06, 0.08, 0.12, 0.72))
	hint_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.add_child(hint_pill)

	var hint_lbl := Label.new()
	hint_lbl.text = "[F3] Tune Feel  |  [F5] Save  |  [F9] Load  |  [F1] Reset"
	hint_lbl.add_theme_font_size_override("font_size", 11)
	hint_lbl.add_theme_color_override("font_color", Color(0.65, 0.78, 0.90))
	hint_pill.add_child(hint_lbl)

	# 9. Browser / uncaptured mouse pointer-lock hint
	_capture_hint = _make_panel(Color(0.05, 0.08, 0.13, 0.88))
	_capture_hint.set_anchors_preset(Control.PRESET_CENTER)
	_capture_hint.position = Vector2(-150, -92)
	_capture_hint.custom_minimum_size = Vector2(300, 0)
	_capture_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_capture_hint.visible = false
	root.add_child(_capture_hint)

	var cap_lbl := Label.new()
	cap_lbl.text = "Click anywhere to look around & build"
	cap_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap_lbl.add_theme_font_size_override("font_size", 13)
	cap_lbl.add_theme_color_override("font_color", Color(0.32, 0.94, 1.0))
	cap_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_capture_hint.add_child(cap_lbl)


func _make_panel(bg: Color) -> PanelContainer:
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = Color(0.24, 0.52, 0.78, 0.78)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", sb)
	return panel


func _on_notification_pushed(message: String, severity: String) -> void:
	if _toast_box == null:
		return
	var border_col := Color(0.24, 0.84, 1.0, 0.9)
	if severity == "success":
		border_col = Color(0.25, 0.94, 0.62, 0.95)
	elif severity == "warning":
		border_col = Color(0.98, 0.78, 0.24, 0.95)
	elif severity == "error" or severity == "danger":
		border_col = Color(1.0, 0.30, 0.30, 0.95)

	var toast := _make_panel(Color(0.06, 0.08, 0.13, 0.92))
	var sb := toast.get_theme_stylebox("panel").duplicate() as StyleBoxFlat
	sb.border_color = border_col
	toast.add_theme_stylebox_override("panel", sb)
	toast.custom_minimum_size = Vector2(280, 0)
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_box.add_child(toast)

	var lbl := Label.new()
	lbl.text = message
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", Color(0.92, 0.95, 1.0))
	toast.add_child(lbl)

	while _toast_box.get_child_count() > 4:
		var oldest := _toast_box.get_child(0)
		_toast_box.remove_child(oldest)
		oldest.queue_free()

	var tw := create_tween()
	tw.tween_interval(3.0)
	tw.tween_property(toast, "modulate:a", 0.0, 0.4)
	tw.tween_callback(toast.queue_free)
