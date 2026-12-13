class_name PlayerHUD
extends CanvasLayer

var player: Node = null

var _ui_built: bool = false
var _os_open: bool = false

# Center Crosshair & Prompts
var _crosshair_container: Control
var _crosshair_dot: ColorRect
var _prompt_lbl: Label
var _cable_bar_lbl: Label
var _held_lbl: Label

# Top-Left Status Panel
var _cash_lbl: Label
var _income_lbl: Label
var _temp_lbl: Label
var _circuit_lbl: Label
var _breaker_banner: PanelContainer
var _breaker_flash_time: float = 0.0

# Top-Right Onboarding Checklist
var _checklist_panel: PanelContainer
var _checklist_body: VBoxContainer
var _checklist_collapsed: bool = false
var _step_labels: Array[Label] = []

var _step_build_done: bool = false
var _step_power_done: bool = false
var _step_net_done: bool = false
var _step_boot_done: bool = false
var _step_exam_done: bool = false
var _step_loft_done: bool = false

# Bottom-Right Toasts
var _toast_box: VBoxContainer


func _ready() -> void:
	layer = 10
	_build_ui()
	_connect_signals()
	_refresh_status()
	_refresh_checklist()


func setup(p_player: Node) -> void:
	player = p_player


func _process(delta: float) -> void:
	_update_player_prompts()
	_update_breaker_banner(delta)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_help"):
		_checklist_collapsed = not _checklist_collapsed
		_checklist_body.visible = not _checklist_collapsed
		get_viewport().set_input_as_handled()


func _connect_signals() -> void:
	if not GameEvents.money_changed.is_connected(_on_money_changed):
		GameEvents.money_changed.connect(_on_money_changed)
	if not GameEvents.income_rate_changed.is_connected(_on_income_changed):
		GameEvents.income_rate_changed.connect(_on_income_changed)
	if not GameEvents.room_temp_changed.is_connected(_on_temp_changed):
		GameEvents.room_temp_changed.connect(_on_temp_changed)
	if not GameEvents.breaker_state_changed.is_connected(_on_breaker_changed):
		GameEvents.breaker_state_changed.connect(_on_breaker_changed)
	if not GameEvents.rig_updated.is_connected(_on_rig_updated):
		GameEvents.rig_updated.connect(_on_rig_updated)
	if not GameEvents.model_graded.is_connected(_on_model_graded):
		GameEvents.model_graded.connect(_on_model_graded)
	if not GameEvents.notification_pushed.is_connected(_on_notification_pushed):
		GameEvents.notification_pushed.connect(_on_notification_pushed)
	if not GameEvents.os_focus_requested.is_connected(_on_os_opened):
		GameEvents.os_focus_requested.connect(_on_os_opened)
	if not GameEvents.os_focus_closed.is_connected(_on_os_closed):
		GameEvents.os_focus_closed.connect(_on_os_closed)


func _build_ui() -> void:
	if _ui_built:
		return
	_ui_built = true

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# 1. Center Crosshair + Prompts
	_crosshair_container = Control.new()
	_crosshair_container.set_anchors_preset(Control.PRESET_CENTER)
	_crosshair_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_crosshair_container)

	_crosshair_dot = ColorRect.new()
	_crosshair_dot.color = Color(0.92, 0.95, 1.0, 0.85)
	_crosshair_dot.size = Vector2(5, 5)
	_crosshair_dot.position = Vector2(-2.5, -2.5)
	_crosshair_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair_container.add_child(_crosshair_dot)

	_prompt_lbl = Label.new()
	_prompt_lbl.position = Vector2(-180, 18)
	_prompt_lbl.custom_minimum_size = Vector2(360, 26)
	_prompt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_lbl.add_theme_font_size_override("font_size", 14)
	_prompt_lbl.add_theme_color_override("font_color", Color(0.28, 0.94, 1.0))
	_prompt_lbl.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
	_prompt_lbl.add_theme_constant_override("outline_size", 3)
	_prompt_lbl.visible = false
	_crosshair_container.add_child(_prompt_lbl)

	_cable_bar_lbl = Label.new()
	_cable_bar_lbl.position = Vector2(-240, -46)
	_cable_bar_lbl.custom_minimum_size = Vector2(480, 24)
	_cable_bar_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cable_bar_lbl.add_theme_font_size_override("font_size", 13)
	_cable_bar_lbl.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.95))
	_cable_bar_lbl.add_theme_constant_override("outline_size", 3)
	_cable_bar_lbl.visible = false
	_crosshair_container.add_child(_cable_bar_lbl)

	_held_lbl = Label.new()
	_held_lbl.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_held_lbl.position = Vector2(-220, -48)
	_held_lbl.custom_minimum_size = Vector2(440, 26)
	_held_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_held_lbl.add_theme_font_size_override("font_size", 13)
	_held_lbl.add_theme_color_override("font_color", Color(0.95, 0.88, 0.45))
	_held_lbl.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
	_held_lbl.add_theme_constant_override("outline_size", 3)
	_held_lbl.visible = false
	root.add_child(_held_lbl)

	# 2. Top-Left Compact Status Panel
	var tl_margin := MarginContainer.new()
	tl_margin.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tl_margin.add_theme_constant_override("margin_left", 14)
	tl_margin.add_theme_constant_override("margin_top", 14)
	tl_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(tl_margin)

	var tl_stack := VBoxContainer.new()
	tl_stack.add_theme_constant_override("separation", 6)
	tl_margin.add_child(tl_stack)

	var status_panel := PanelContainer.new()
	status_panel.add_theme_stylebox_override("panel", _make_hud_stylebox(Color(0.06, 0.08, 0.12, 0.84), Color(0.18, 0.55, 0.78, 0.65)))
	tl_stack.add_child(status_panel)

	var status_vbox := VBoxContainer.new()
	status_vbox.add_theme_constant_override("separation", 2)
	status_panel.add_child(status_vbox)

	_cash_lbl = _make_hud_label(status_vbox, "$180.00", Color(0.32, 0.96, 0.62), 16)
	_income_lbl = _make_hud_label(status_vbox, "$0.0/min", Color(0.50, 0.86, 1.0), 12)
	_temp_lbl = _make_hud_label(status_vbox, "Room: 20.0°C", Color(0.84, 0.90, 0.96), 12)
	_circuit_lbl = _make_hud_label(status_vbox, "Circuit: 0 / 650 W", Color(0.95, 0.80, 0.35), 12)

	_breaker_banner = PanelContainer.new()
	_breaker_banner.add_theme_stylebox_override("panel", _make_hud_stylebox(Color(0.55, 0.08, 0.08, 0.92), Color(1.0, 0.25, 0.25, 1.0)))
	_breaker_banner.visible = false
	tl_stack.add_child(_breaker_banner)

	var breaker_lbl := Label.new()
	breaker_lbl.text = "BREAKER TRIPPED — Flip wall breaker!"
	breaker_lbl.add_theme_font_size_override("font_size", 13)
	breaker_lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.92))
	_breaker_banner.add_child(breaker_lbl)

	# 3. Top-Right Collapsible Onboarding Checklist
	var tr_margin := MarginContainer.new()
	tr_margin.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tr_margin.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	tr_margin.add_theme_constant_override("margin_right", 14)
	tr_margin.add_theme_constant_override("margin_top", 14)
	tr_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(tr_margin)

	_checklist_panel = PanelContainer.new()
	_checklist_panel.add_theme_stylebox_override("panel", _make_hud_stylebox(Color(0.06, 0.08, 0.12, 0.84), Color(0.18, 0.55, 0.78, 0.65)))
	tr_margin.add_child(_checklist_panel)

	var cl_root := VBoxContainer.new()
	cl_root.add_theme_constant_override("separation", 4)
	_checklist_panel.add_child(cl_root)

	var cl_header := Label.new()
	cl_header.text = "GARAGE CHECKLIST  [H] Toggle"
	cl_header.add_theme_font_size_override("font_size", 12)
	cl_header.add_theme_color_override("font_color", Color(0.35, 0.88, 1.0))
	cl_root.add_child(cl_header)

	_checklist_body = VBoxContainer.new()
	_checklist_body.add_theme_constant_override("separation", 2)
	cl_root.add_child(_checklist_body)

	_step_labels.clear()
	for _i in range(6):
		var s_lbl := Label.new()
		s_lbl.add_theme_font_size_override("font_size", 12)
		_checklist_body.add_child(s_lbl)
		_step_labels.append(s_lbl)

	# 4. Bottom-Right Stacked Toast Notifications
	var br_margin := MarginContainer.new()
	br_margin.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	br_margin.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	br_margin.grow_vertical = Control.GROW_DIRECTION_BEGIN
	br_margin.add_theme_constant_override("margin_right", 14)
	br_margin.add_theme_constant_override("margin_bottom", 14)
	br_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(br_margin)

	_toast_box = VBoxContainer.new()
	_toast_box.add_theme_constant_override("separation", 6)
	_toast_box.alignment = BoxContainer.ALIGNMENT_END
	_toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	br_margin.add_child(_toast_box)


func _make_hud_stylebox(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(8)
	return sb


func _make_hud_label(parent: Control, text: String, col: Color, font_size: int) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", col)
	parent.add_child(lbl)
	return lbl


func _update_player_prompts() -> void:
	_crosshair_container.visible = not _os_open
	if _os_open or player == null:
		_held_lbl.visible = false
		return

	var prompt := ""
	if player.get("current_prompt") != null:
		prompt = str(player.get("current_prompt"))

	if prompt != "":
		_crosshair_dot.color = Color(0.24, 0.94, 1.0, 0.98)
		_crosshair_dot.size = Vector2(8, 8)
		_crosshair_dot.position = Vector2(-4, -4)
		_prompt_lbl.text = prompt
		_prompt_lbl.visible = true
	else:
		_crosshair_dot.color = Color(0.92, 0.95, 1.0, 0.80)
		_crosshair_dot.size = Vector2(5, 5)
		_crosshair_dot.position = Vector2(-2.5, -2.5)
		_prompt_lbl.visible = false

	var cinfo: Variant = player.get("active_cable_info")
	if cinfo is Dictionary and bool((cinfo as Dictionary).get("active", false)):
		var d: Dictionary = cinfo
		var kind_str := str(d.get("kind", "power")).to_upper()
		var dist := float(d.get("dist", 0.0))
		var max_l := float(d.get("max_len", 2.6))
		var over := bool(d.get("overstretched", false))
		var snapped := bool(d.get("snapped", false))
		_cable_bar_lbl.text = "%s CABLE  %.1fm / %.1fm  %s" % [
			kind_str,
			dist,
			max_l,
			"(TOO FAR!)" if over else ("(LOCKED — [E] Plug!)" if snapped else "([Right-Click] Cancel)")
		]
		_cable_bar_lbl.add_theme_color_override(
			"font_color",
			Color(1.0, 0.28, 0.28) if over else (Color(0.28, 1.0, 0.52) if snapped else Color(1.0, 0.82, 0.28))
		)
		_cable_bar_lbl.visible = true
	else:
		_cable_bar_lbl.visible = false

	var held_name := ""
	if player.has_method("get_held_item_name"):
		held_name = str(player.call("get_held_item_name"))
	elif player.get("held_item") != null:
		var item: Variant = player.get("held_item")
		if item is Node and (item as Node).get("part_name") != null:
			held_name = str((item as Node).get("part_name"))
		elif item is Node:
			held_name = (item as Node).name
		else:
			held_name = str(item)
	elif player.get("held_part_name") != null:
		held_name = str(player.get("held_part_name"))

	if held_name != "":
		_held_lbl.text = "Holding: %s | [Q] Drop [R] Rotate" % held_name
		_held_lbl.visible = true
	else:
		_held_lbl.visible = false


func _update_breaker_banner(delta: float) -> void:
	_breaker_banner.visible = GameState.breaker_tripped
	if GameState.breaker_tripped:
		_breaker_flash_time += delta * 5.0
		_breaker_banner.modulate.a = 0.65 + 0.35 * sin(_breaker_flash_time)


func _refresh_status() -> void:
	_cash_lbl.text = "$%.2f" % GameState.money
	_income_lbl.text = "$%.1f/min" % GameState.passive_income_per_min
	_temp_lbl.text = "Room: %.1f°C" % GameState.room_temp_c
	_circuit_lbl.text = "Circuit: %d / %d W" % [int(GameState.circuit_current_watts), int(GameState.circuit_max_watts)]
	_circuit_lbl.add_theme_color_override(
		"font_color",
		Color(1.0, 0.32, 0.30) if GameState.breaker_tripped else Color(0.95, 0.80, 0.35)
	)


func _refresh_checklist() -> void:
	if GameState.active_rig_tf >= 1.0:
		_step_build_done = true
		_step_net_done = true
	if GameState.active_rig_powered:
		_step_power_done = true
		_step_boot_done = true
	if not GameState.best_grades.is_empty() or GameState.passive_income_per_min > 0.0:
		_step_exam_done = true
	if GameState.loft_unlocked or GameState.money >= 25000.0:
		_step_loft_done = true

	var items: Array[Dictionary] = [
		{"done": _step_build_done, "text": "Build PC (Mobo/CPU/RAM/SSD/PSU/GPU)"},
		{"done": _step_power_done, "text": "Plug Black Power Cable -> Outlet"},
		{"done": _step_net_done, "text": "Plug Blue Network Cable -> Router"},
		{"done": _step_boot_done, "text": "Boot PC ([E] on Tower)"},
		{"done": _step_exam_done, "text": "Train AI & Pass Exam (Monitor)"},
		{"done": _step_loft_done, "text": "Reach City Loft ($25,000)"}
	]
	for i in range(mini(_step_labels.size(), items.size())):
		var done := bool(items[i]["done"])
		_step_labels[i].text = "%s %s" % ["[x]" if done else "[ ]", str(items[i]["text"])]
		_step_labels[i].add_theme_color_override(
			"font_color",
			Color(0.32, 0.94, 0.64) if done else Color(0.84, 0.88, 0.94)
		)


func _on_money_changed(_new_amount: float) -> void:
	_refresh_status()
	_refresh_checklist()


func _on_income_changed(_rate: float) -> void:
	_refresh_status()
	_refresh_checklist()


func _on_temp_changed(_temp: float, _throttle: float) -> void:
	_refresh_status()


func _on_breaker_changed(_tripped: bool, _cur: float, _max_w: float) -> void:
	_refresh_status()


func _on_rig_updated(_rig_id: String, stats: Dictionary) -> void:
	if bool(stats.get("has_mobo", false)) and bool(stats.get("has_cpu", false)) and bool(stats.get("has_ram", false)) and bool(stats.get("has_storage", false)) and bool(stats.get("has_psu", false)) and bool(stats.get("has_gpu", false)):
		_step_build_done = true
	if bool(stats.get("has_power", false)):
		_step_power_done = true
	if bool(stats.get("has_network", false)):
		_step_net_done = true
	_refresh_status()
	_refresh_checklist()


func _on_model_graded(_gen_id: String, _score: int, _total: int, _grade: String, _income_rate: float) -> void:
	_step_exam_done = true
	_refresh_checklist()


func _on_notification_pushed(message: String, severity: String) -> void:
	var border_col := Color(0.24, 0.84, 1.0, 0.9)
	if severity == "success":
		border_col = Color(0.25, 0.94, 0.62, 0.95)
	elif severity == "warning":
		border_col = Color(0.98, 0.78, 0.24, 0.95)
	elif severity == "error" or severity == "danger":
		border_col = Color(1.0, 0.30, 0.30, 0.95)

	var toast := PanelContainer.new()
	toast.add_theme_stylebox_override("panel", _make_hud_stylebox(Color(0.06, 0.08, 0.13, 0.92), border_col))
	toast.custom_minimum_size = Vector2(280, 0)
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_box.add_child(toast)

	var lbl := Label.new()
	lbl.text = message
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", Color(0.92, 0.95, 1.0))
	toast.add_child(lbl)

	# Cap max visible toasts to 5
	while _toast_box.get_child_count() > 5:
		var oldest := _toast_box.get_child(0)
		_toast_box.remove_child(oldest)
		oldest.queue_free()

	var tween := create_tween()
	tween.tween_interval(3.6)
	tween.tween_property(toast, "modulate:a", 0.0, 0.45)
	tween.tween_callback(toast.queue_free)


func _on_os_opened(_rig_node: Node) -> void:
	_os_open = true


func _on_os_closed() -> void:
	_os_open = false
