class_name AIEmpireOS
extends CanvasLayer

const GEN_SPECS: Array[Dictionary] = [
	{"id": "gen1_autocomplete", "name": "Gen 1: Autocomplete", "ram_gb": 4},
	{"id": "gen2_vision", "name": "Gen 2: Vision MLP", "ram_gb": 8},
	{"id": "gen3_rl_bot", "name": "Gen 3: RL Maze Bot", "ram_gb": 16}
]

var ai_manager: Node = null
var ollama_bridge: Node = null
var active_rig_node: Node = null

var _ui_built: bool = false
var _root_panel: PanelContainer
var _tab_container: TabContainer

# Top Bar Labels
var _cash_lbl: Label
var _income_lbl: Label
var _temp_lbl: Label
var _throttle_badge: Label
var _circuit_lbl: Label
var _rig_lbl: Label

# Tab 1: AI Trainer
var _model_buttons: Dictionary = {}
var _train_toggle_btn: Button
var _train_status_lbl: Label
var _smarts_bar: ProgressBar
var _smarts_pct_lbl: Label
var _loss_graph: LossGraph
var _sandbox_panel: AISandboxPanel

# Tab 2: Exams & Leaderboard
var _run_exam_btn: Button
var _grade_badge: Label
var _exam_questions_box: VBoxContainer
var _leaderboard_box: VBoxContainer

# Tab 3: Rigstock Shop
var _shop_box: VBoxContainer
var _shop_buttons: Dictionary = {}

# Tab 4: Diagnostics & Local LLM
var _diag_list_box: VBoxContainer
var _diag_psu_lbl: Label
var _diag_cooling_lbl: Label
var _ollama_enable_chk: CheckButton
var _ollama_url_edit: LineEdit
var _ollama_model_edit: LineEdit
var _ollama_test_btn: Button
var _ollama_status_lbl: Label
var _ollama_prompt_edit: LineEdit
var _ollama_send_btn: Button
var _ollama_response_lbl: RichTextLabel


func _ready() -> void:
	layer = 20
	visible = false
	_build_ui()
	_connect_signals()
	_refresh_all()


func setup(p_ai_manager: Node, p_ollama_bridge: Node) -> void:
	ai_manager = p_ai_manager
	ollama_bridge = p_ollama_bridge
	if _sandbox_panel != null:
		_sandbox_panel.ai_manager = ai_manager
	_connect_bridge_signals()
	_refresh_all()


func open_os(rig_node: Node = null) -> void:
	if rig_node != null:
		active_rig_node = rig_node
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_refresh_all()


func close_os() -> void:
	if not visible:
		return
	visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	GameEvents.os_focus_closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event is InputEventKey:
		var key_ev := event as InputEventKey
		if key_ev.pressed and not key_ev.echo and key_ev.keycode == KEY_ESCAPE:
			close_os()
			get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if not visible:
		return
	_refresh_trainer_tab()


func _connect_signals() -> void:
	if not GameEvents.os_focus_requested.is_connected(_on_os_focus_requested):
		GameEvents.os_focus_requested.connect(_on_os_focus_requested)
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


func _connect_bridge_signals() -> void:
	if ollama_bridge == null:
		return
	if ollama_bridge.has_signal("connection_tested") and not ollama_bridge.is_connected("connection_tested", _on_ollama_tested):
		ollama_bridge.connect("connection_tested", _on_ollama_tested)
	if ollama_bridge.has_signal("response_received") and not ollama_bridge.is_connected("response_received", _on_ollama_response):
		ollama_bridge.connect("response_received", _on_ollama_response)


func _build_ui() -> void:
	if _ui_built:
		return
	_ui_built = true

	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.02, 0.03, 0.05, 0.86)
	add_child(backdrop)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 22)
	margin.add_theme_constant_override("margin_bottom", 22)
	add_child(margin)

	_root_panel = PanelContainer.new()
	var panel_sb := StyleBoxFlat.new()
	panel_sb.bg_color = Color(0.06, 0.08, 0.12, 0.98)
	panel_sb.border_color = Color(0.18, 0.68, 0.92, 0.85)
	panel_sb.set_border_width_all(2)
	panel_sb.set_corner_radius_all(8)
	panel_sb.set_content_margin_all(14)
	_root_panel.add_theme_stylebox_override("panel", panel_sb)
	margin.add_child(_root_panel)

	var main_vbox := VBoxContainer.new()
	main_vbox.add_theme_constant_override("separation", 10)
	_root_panel.add_child(main_vbox)

	_build_top_bar(main_vbox)

	_tab_container = TabContainer.new()
	_tab_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tab_container.tab_changed.connect(func(_idx: int) -> void: _refresh_all())
	main_vbox.add_child(_tab_container)

	_build_trainer_tab()
	_build_exams_tab()
	_build_shop_tab()
	_build_diagnostics_tab()


func _build_top_bar(parent: VBoxContainer) -> void:
	var bar_panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.12, 0.18, 1.0)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(10)
	bar_panel.add_theme_stylebox_override("panel", sb)
	parent.add_child(bar_panel)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 18)
	bar_panel.add_child(hbox)

	var title := Label.new()
	title.text = "AI EMPIRE OS"
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", Color(0.24, 0.90, 1.0))
	hbox.add_child(title)

	_cash_lbl = _make_stat_label(hbox, "$180.00", Color(0.32, 0.96, 0.62))
	_income_lbl = _make_stat_label(hbox, "$0.0/min", Color(0.55, 0.88, 1.0))
	_temp_lbl = _make_stat_label(hbox, "20.0°C", Color(0.85, 0.90, 0.96))

	_throttle_badge = Label.new()
	_throttle_badge.text = "100% CLK"
	_throttle_badge.add_theme_font_size_override("font_size", 12)
	_throttle_badge.add_theme_color_override("font_color", Color(0.30, 0.92, 0.60))
	hbox.add_child(_throttle_badge)

	_circuit_lbl = _make_stat_label(hbox, "0 / 650 W", Color(0.95, 0.80, 0.35))
	_rig_lbl = _make_stat_label(hbox, "0.0 TF / 0 GB", Color(0.75, 0.82, 0.94))

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(spacer)

	var close_btn := Button.new()
	close_btn.text = "Close [ESC]"
	close_btn.pressed.connect(close_os)
	hbox.add_child(close_btn)


func _make_stat_label(parent: Control, initial: String, col: Color) -> Label:
	var lbl := Label.new()
	lbl.text = initial
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", col)
	parent.add_child(lbl)
	return lbl


func _build_trainer_tab() -> void:
	var tab := VBoxContainer.new()
	tab.name = "AI Trainer"
	tab.add_theme_constant_override("separation", 10)
	_tab_container.add_child(tab)

	var top_controls := HBoxContainer.new()
	top_controls.add_theme_constant_override("separation", 8)
	tab.add_child(top_controls)

	_model_buttons.clear()
	for spec in GEN_SPECS:
		var gen_id: String = spec["id"]
		var btn := Button.new()
		btn.text = spec["name"]
		btn.pressed.connect(func() -> void: _on_select_model(gen_id))
		top_controls.add_child(btn)
		_model_buttons[gen_id] = btn

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_controls.add_child(spacer)

	_train_toggle_btn = Button.new()
	_train_toggle_btn.text = "Start Training"
	_train_toggle_btn.custom_minimum_size = Vector2(150, 34)
	_train_toggle_btn.pressed.connect(_on_toggle_training_pressed)
	top_controls.add_child(_train_toggle_btn)

	# Smarts progress bar row
	var smarts_row := HBoxContainer.new()
	smarts_row.add_theme_constant_override("separation", 10)
	tab.add_child(smarts_row)

	_train_status_lbl = Label.new()
	_train_status_lbl.text = "Model Smarts:"
	_train_status_lbl.custom_minimum_size = Vector2(120, 0)
	smarts_row.add_child(_train_status_lbl)

	_smarts_bar = ProgressBar.new()
	_smarts_bar.min_value = 0.0
	_smarts_bar.max_value = 100.0
	_smarts_bar.value = 0.0
	_smarts_bar.show_percentage = false
	_smarts_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_smarts_bar.custom_minimum_size = Vector2(0, 22)
	smarts_row.add_child(_smarts_bar)

	_smarts_pct_lbl = Label.new()
	_smarts_pct_lbl.text = "0%"
	_smarts_pct_lbl.custom_minimum_size = Vector2(54, 0)
	_smarts_pct_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	smarts_row.add_child(_smarts_pct_lbl)

	# Middle split: LossGraph + AISandboxPanel
	var body_split := HSplitContainer.new()
	body_split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tab.add_child(body_split)

	var left_card := _make_card(body_split)
	left_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_loss_graph = LossGraph.new()
	_loss_graph.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_loss_graph.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_card.add_child(_loss_graph)

	var right_card := _make_card(body_split)
	right_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sandbox_panel = AISandboxPanel.new()
	_sandbox_panel.ai_manager = ai_manager
	_sandbox_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sandbox_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_card.add_child(_sandbox_panel)


func _build_exams_tab() -> void:
	var tab := VBoxContainer.new()
	tab.name = "Exams & Leaderboard"
	tab.add_theme_constant_override("separation", 10)
	_tab_container.add_child(tab)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	tab.add_child(header)

	_run_exam_btn = Button.new()
	_run_exam_btn.text = "Run 5-Question Exam"
	_run_exam_btn.custom_minimum_size = Vector2(200, 38)
	_run_exam_btn.pressed.connect(_on_run_exam_pressed)
	header.add_child(_run_exam_btn)

	_grade_badge = Label.new()
	_grade_badge.text = "GRADE: —"
	_grade_badge.add_theme_font_size_override("font_size", 22)
	_grade_badge.add_theme_color_override("font_color", Color(0.95, 0.85, 0.30))
	header.add_child(_grade_badge)

	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tab.add_child(split)

	var exam_card := _make_card(split)
	exam_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var exam_scroll := ScrollContainer.new()
	exam_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	exam_card.add_child(exam_scroll)
	_exam_questions_box = VBoxContainer.new()
	_exam_questions_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_exam_questions_box.add_theme_constant_override("separation", 6)
	exam_scroll.add_child(_exam_questions_box)

	var lb_card := _make_card(split)
	lb_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var lb_title := Label.new()
	lb_title.text = "TOP MODELS LEADERBOARD"
	lb_title.add_theme_font_size_override("font_size", 14)
	lb_title.add_theme_color_override("font_color", Color(0.35, 0.88, 1.0))
	lb_card.add_child(lb_title)

	_leaderboard_box = VBoxContainer.new()
	_leaderboard_box.add_theme_constant_override("separation", 6)
	lb_card.add_child(_leaderboard_box)


func _build_shop_tab() -> void:
	var tab := VBoxContainer.new()
	tab.name = "Rigstock Shop"
	tab.add_theme_constant_override("separation", 8)
	_tab_container.add_child(tab)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tab.add_child(scroll)

	_shop_box = VBoxContainer.new()
	_shop_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_shop_box.add_theme_constant_override("separation", 8)
	scroll.add_child(_shop_box)

	_populate_shop()


func _populate_shop() -> void:
	for child in _shop_box.get_children():
		child.queue_free()
	_shop_buttons.clear()

	var current_cat := -1
	for part in PartCatalog.get_shop_parts():
		var st := int(part["slot_type"])
		if st != current_cat:
			current_cat = st
			var cat_lbl := Label.new()
			cat_lbl.text = PartCatalog.slot_type_name(st).to_upper()
			cat_lbl.add_theme_font_size_override("font_size", 13)
			cat_lbl.add_theme_color_override("font_color", Color(0.32, 0.86, 1.0))
			_shop_box.add_child(cat_lbl)

		var row_panel := PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.09, 0.12, 0.17, 0.95)
		sb.set_corner_radius_all(5)
		sb.set_content_margin_all(8)
		row_panel.add_theme_stylebox_override("panel", sb)
		_shop_box.add_child(row_panel)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		row_panel.add_child(row)

		var badge := Label.new()
		badge.text = "[%s]" % PartCatalog.slot_type_name(st)
		badge.custom_minimum_size = Vector2(110, 0)
		badge.add_theme_color_override("font_color", part.get("accent_color", Color(0.5, 0.8, 1.0)))
		row.add_child(badge)

		var info_col := VBoxContainer.new()
		info_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info_col)

		var name_lbl := Label.new()
		name_lbl.text = str(part["name"])
		name_lbl.add_theme_font_size_override("font_size", 14)
		info_col.add_child(name_lbl)

		var spec_parts: Array[String] = []
		if float(part["compute_tf"]) > 0.0:
			spec_parts.append("%.1f TF" % float(part["compute_tf"]))
		if int(part["ram_gb"]) > 0:
			spec_parts.append("%d GB RAM" % int(part["ram_gb"]))
		if int(part["psu_capacity_w"]) > 0:
			spec_parts.append("%d W Cap" % int(part["psu_capacity_w"]))
		if int(part["watts"]) > 0:
			spec_parts.append("%d W Draw" % int(part["watts"]))
		if float(part["cooling_power"]) > 0.0:
			spec_parts.append("+%.0f Cooling" % float(part["cooling_power"]))
		var spec_str := " | ".join(spec_parts)
		if spec_str != "":
			spec_str += " — "
		spec_str += str(part["description"])

		var desc_lbl := Label.new()
		desc_lbl.text = spec_str
		desc_lbl.add_theme_font_size_override("font_size", 11)
		desc_lbl.add_theme_color_override("font_color", Color(0.68, 0.76, 0.86))
		info_col.add_child(desc_lbl)

		var part_id: String = part["id"]
		var price: float = float(part["price"])
		var buy_btn := Button.new()
		buy_btn.text = "Buy $%d" % int(price)
		buy_btn.custom_minimum_size = Vector2(115, 32)
		buy_btn.pressed.connect(func() -> void: _on_buy_part_pressed(part_id, price))
		row.add_child(buy_btn)
		_shop_buttons[part_id] = buy_btn


func _build_diagnostics_tab() -> void:
	var tab := HSplitContainer.new()
	tab.name = "Diagnostics & Local LLM"
	_tab_container.add_child(tab)

	# Left: Rig Diagnostics
	var diag_card := _make_card(tab)
	diag_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var diag_title := Label.new()
	diag_title.text = "RIG BOOT DIAGNOSTICS"
	diag_title.add_theme_font_size_override("font_size", 14)
	diag_title.add_theme_color_override("font_color", Color(0.32, 0.88, 1.0))
	diag_card.add_child(diag_title)

	_diag_list_box = VBoxContainer.new()
	_diag_list_box.add_theme_constant_override("separation", 5)
	diag_card.add_child(_diag_list_box)

	_diag_psu_lbl = Label.new()
	_diag_psu_lbl.add_theme_color_override("font_color", Color(0.95, 0.82, 0.35))
	diag_card.add_child(_diag_psu_lbl)

	_diag_cooling_lbl = Label.new()
	_diag_cooling_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_diag_cooling_lbl.add_theme_color_override("font_color", Color(0.65, 0.82, 0.94))
	diag_card.add_child(_diag_cooling_lbl)

	# Right: Local Ollama Bridge
	var llm_card := _make_card(tab)
	llm_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var llm_title := Label.new()
	llm_title.text = "LOCAL OLLAMA BRIDGE"
	llm_title.add_theme_font_size_override("font_size", 14)
	llm_title.add_theme_color_override("font_color", Color(0.30, 0.95, 0.68))
	llm_card.add_child(llm_title)

	_ollama_enable_chk = CheckButton.new()
	_ollama_enable_chk.text = "Enable Local Ollama Bridge"
	_ollama_enable_chk.button_pressed = GameState.ollama_enabled
	_ollama_enable_chk.toggled.connect(func(on: bool) -> void:
		GameState.ollama_enabled = on
		if ollama_bridge != null and ollama_bridge.has_method("set_enabled"):
			ollama_bridge.call("set_enabled", on)
	)
	llm_card.add_child(_ollama_enable_chk)

	var url_row := HBoxContainer.new()
	llm_card.add_child(url_row)
	var url_lbl := Label.new()
	url_lbl.text = "URL:"
	url_lbl.custom_minimum_size = Vector2(64, 0)
	url_row.add_child(url_lbl)
	_ollama_url_edit = LineEdit.new()
	_ollama_url_edit.text = GameState.ollama_url
	_ollama_url_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ollama_url_edit.text_changed.connect(func(t: String) -> void: GameState.ollama_url = t.strip_edges())
	url_row.add_child(_ollama_url_edit)

	var model_row := HBoxContainer.new()
	llm_card.add_child(model_row)
	var mod_lbl := Label.new()
	mod_lbl.text = "Model:"
	mod_lbl.custom_minimum_size = Vector2(64, 0)
	model_row.add_child(mod_lbl)
	_ollama_model_edit = LineEdit.new()
	_ollama_model_edit.text = GameState.ollama_model
	_ollama_model_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ollama_model_edit.text_changed.connect(func(t: String) -> void: GameState.ollama_model = t.strip_edges())
	model_row.add_child(_ollama_model_edit)

	var test_row := HBoxContainer.new()
	llm_card.add_child(test_row)
	_ollama_test_btn = Button.new()
	_ollama_test_btn.text = "Test Connection"
	_ollama_test_btn.pressed.connect(_on_ollama_test_pressed)
	test_row.add_child(_ollama_test_btn)

	_ollama_status_lbl = Label.new()
	_ollama_status_lbl.text = "Status: Not tested"
	_ollama_status_lbl.add_theme_color_override("font_color", Color(0.70, 0.78, 0.88))
	test_row.add_child(_ollama_status_lbl)

	var prompt_row := HBoxContainer.new()
	llm_card.add_child(prompt_row)
	_ollama_prompt_edit = LineEdit.new()
	_ollama_prompt_edit.placeholder_text = "Send prompt to local Ollama..."
	_ollama_prompt_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prompt_row.add_child(_ollama_prompt_edit)

	_ollama_send_btn = Button.new()
	_ollama_send_btn.text = "Send Prompt"
	_ollama_send_btn.pressed.connect(_on_ollama_send_pressed)
	prompt_row.add_child(_ollama_send_btn)

	_ollama_response_lbl = RichTextLabel.new()
	_ollama_response_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_ollama_response_lbl.custom_minimum_size = Vector2(0, 120)
	_ollama_response_lbl.text = "Ollama responses will appear here."
	llm_card.add_child(_ollama_response_lbl)


func _make_card(parent: Control) -> VBoxContainer:
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.10, 0.15, 0.96)
	sb.border_color = Color(0.16, 0.24, 0.34, 1.0)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", sb)
	parent.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	panel.add_child(vbox)
	return vbox


func _refresh_all() -> void:
	if not _ui_built:
		return
	_refresh_top_bar()
	_refresh_trainer_tab()
	_refresh_leaderboard()
	_refresh_shop_buttons()
	_refresh_diagnostics_tab()


func _refresh_top_bar() -> void:
	_cash_lbl.text = "$%.2f" % GameState.money
	_income_lbl.text = "$%.1f/min" % GameState.passive_income_per_min
	_temp_lbl.text = "%.1f°C" % GameState.room_temp_c
	var pct := int(round(GameState.throttle_factor * 100.0))
	_throttle_badge.text = "%d%% CLK" % pct
	_throttle_badge.add_theme_color_override(
		"font_color",
		Color(0.95, 0.35, 0.30) if pct < 90 else Color(0.30, 0.92, 0.60)
	)
	_circuit_lbl.text = "%d / %d W" % [int(GameState.circuit_current_watts), int(GameState.circuit_max_watts)]
	_circuit_lbl.add_theme_color_override(
		"font_color",
		Color(1.0, 0.30, 0.28) if GameState.breaker_tripped else Color(0.95, 0.80, 0.35)
	)
	_rig_lbl.text = "%.1f TF / %d GB" % [GameState.active_rig_tf, GameState.active_rig_ram_gb]


func _refresh_trainer_tab() -> void:
	var active_id := ""
	var is_training := false
	var active_model: RefCounted = null

	if ai_manager != null:
		if ai_manager.get("active_gen_id") != null:
			active_id = str(ai_manager.get("active_gen_id"))
		if ai_manager.get("is_training") != null:
			is_training = bool(ai_manager.get("is_training"))
		if ai_manager.has_method("get_active_model"):
			active_model = ai_manager.call("get_active_model")

	for spec in GEN_SPECS:
		var gid: String = spec["id"]
		var req_ram: int = spec["ram_gb"]
		var btn: Button = _model_buttons.get(gid)
		if btn == null:
			continue
		var unlocked := GameState.unlocked_generations.has(gid)
		var enough_ram := GameState.active_rig_ram_gb >= req_ram
		if not unlocked:
			btn.text = "%s [LOCKED]" % spec["name"]
			btn.disabled = true
		elif not enough_ram:
			btn.text = "%s [Need %dGB]" % [spec["name"], req_ram]
			btn.disabled = true
		else:
			btn.text = ("%s%s" % ["▶ " if gid == active_id else "", spec["name"]])
			btn.disabled = false

	if _train_toggle_btn == null:
		return
	_train_toggle_btn.text = "Pause Training" if is_training else "Start Training"

	var smarts := 0.0
	var losses := PackedFloat32Array()
	if active_model != null:
		if active_model.has_method("get_smarts_percent"):
			smarts = float(active_model.call("get_smarts_percent"))
		elif active_model.get("smarts") != null:
			smarts = float(active_model.get("smarts"))
		if active_model.get("loss_history") != null:
			var lh: Variant = active_model.get("loss_history")
			if lh is PackedFloat32Array:
				losses = lh
			elif lh is Array:
				for v in lh:
					losses.append(float(v))
	elif ai_manager != null and ai_manager.get("loss_history") != null:
		var lh2: Variant = ai_manager.get("loss_history")
		if lh2 is PackedFloat32Array:
			losses = lh2

	_smarts_bar.value = clampf(smarts, 0.0, 100.0)
	_smarts_pct_lbl.text = "%d%%" % int(round(smarts))
	_loss_graph.set_loss_data(losses)

	if active_id != "":
		_sandbox_panel.active_gen_id = active_id
	_sandbox_panel.refresh(active_model)


func _refresh_leaderboard() -> void:
	if _leaderboard_box == null:
		return
	for child in _leaderboard_box.get_children():
		child.queue_free()

	for i in range(GameState.leaderboard.size()):
		var entry: Dictionary = GameState.leaderboard[i]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		_leaderboard_box.add_child(row)

		var is_player := bool(entry.get("is_player", false))
		var col := Color(0.32, 0.96, 0.68) if is_player else Color(0.84, 0.88, 0.94)

		var rank_lbl := Label.new()
		rank_lbl.text = "#%d" % (i + 1)
		rank_lbl.custom_minimum_size = Vector2(28, 0)
		rank_lbl.add_theme_color_override("font_color", col)
		row.add_child(rank_lbl)

		var name_lbl := Label.new()
		name_lbl.text = str(entry.get("name", "Model"))
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.add_theme_color_override("font_color", col)
		row.add_child(name_lbl)

		var gen_lbl := Label.new()
		gen_lbl.text = str(entry.get("gen", "-"))
		gen_lbl.custom_minimum_size = Vector2(100, 0)
		gen_lbl.add_theme_color_override("font_color", col)
		row.add_child(gen_lbl)

		var grade_lbl := Label.new()
		grade_lbl.text = str(entry.get("grade", "-"))
		grade_lbl.custom_minimum_size = Vector2(34, 0)
		grade_lbl.add_theme_color_override("font_color", Color(0.95, 0.85, 0.30))
		row.add_child(grade_lbl)

		var inc_lbl := Label.new()
		inc_lbl.text = "$%.0f/m" % float(entry.get("income", 0.0))
		inc_lbl.custom_minimum_size = Vector2(76, 0)
		inc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		inc_lbl.add_theme_color_override("font_color", col)
		row.add_child(inc_lbl)


func _refresh_shop_buttons() -> void:
	for part_id in _shop_buttons.keys():
		var btn: Button = _shop_buttons[part_id]
		var part := PartCatalog.get_part(part_id)
		var price := float(part.get("price", 0))
		if part_id == "upgrade_electrician_240v" and GameState.electrician_240v_installed:
			btn.text = "Installed"
			btn.disabled = true
		elif part_id == "upgrade_loft_preview" and GameState.loft_unlocked:
			btn.text = "Unlocked!"
			btn.disabled = true
		else:
			btn.text = "Buy $%d" % int(price)
			btn.disabled = GameState.money < price


func _refresh_diagnostics_tab() -> void:
	if _diag_list_box == null:
		return
	for child in _diag_list_box.get_children():
		child.queue_free()

	if active_rig_node != null and active_rig_node.has_method("diagnose_boot"):
		var checks: Variant = active_rig_node.call("diagnose_boot")
		if checks is Array:
			for item in checks:
				var lbl := Label.new()
				if item is Dictionary:
					var ok := bool(item.get("ok", false))
					lbl.text = "%s %s" % ["[OK]" if ok else "[MISSING]", str(item.get("label", item.get("message", "")))]
					lbl.add_theme_color_override("font_color", Color(0.30, 0.94, 0.62) if ok else Color(1.0, 0.38, 0.35))
				else:
					lbl.text = str(item)
				_diag_list_box.add_child(lbl)
	else:
		var lbl := Label.new()
		lbl.text = "No active rig detected. Interact with a PC case in the garage."
		lbl.add_theme_color_override("font_color", Color(0.75, 0.80, 0.88))
		_diag_list_box.add_child(lbl)

	var psu_cap := 0
	var rig_watts := 0
	var net_ok := false
	if active_rig_node != null and active_rig_node.has_method("get_stats"):
		var st: Dictionary = active_rig_node.call("get_stats")
		psu_cap = int(st.get("psu_capacity_w", 0))
		rig_watts = int(st.get("total_watts", 0))
		net_ok = bool(st.get("has_network", false))
	_diag_psu_lbl.text = "PSU Cap: %d W | Rig Load: %d W | Network: %s | Cluster TF: %.1f | Circuit: %d/%d W" % [
		psu_cap, rig_watts, "ONLINE" if net_ok else "DISCONNECTED", GameState.active_rig_tf, int(GameState.circuit_current_watts), int(GameState.circuit_max_watts)
	]

	var tip := "Cooling Tip: Room is %.1f°C." % GameState.room_temp_c
	if GameState.room_temp_c > 35.0:
		tip += " Thermal throttling active! Open the garage door or buy a Garage Box Fan / Case Fan."
	else:
		tip += " Thermals nominal. Add case fans before installing high-wattage GPUs."
	_diag_cooling_lbl.text = tip


func _on_select_model(gen_id: String) -> void:
	if ai_manager != null and ai_manager.has_method("select_model"):
		ai_manager.call("select_model", gen_id)
	elif ai_manager != null and ai_manager.get("active_gen_id") != null:
		ai_manager.set("active_gen_id", gen_id)
	_refresh_trainer_tab()


func _on_toggle_training_pressed() -> void:
	if ai_manager == null:
		return
	var is_training := bool(ai_manager.get("is_training")) if ai_manager.get("is_training") != null else false
	if is_training and ai_manager.has_method("pause_training"):
		ai_manager.call("pause_training")
	elif not is_training and ai_manager.has_method("start_training"):
		ai_manager.call("start_training")
	elif ai_manager.has_method("toggle_training"):
		ai_manager.call("toggle_training")
	_refresh_trainer_tab()


func _on_run_exam_pressed() -> void:
	if ai_manager == null or not ai_manager.has_method("run_full_exam"):
		GameEvents.notification_pushed.emit("AI Manager unavailable for exam.", "warning")
		return

	var result: Variant = ai_manager.call("run_full_exam")
	for child in _exam_questions_box.get_children():
		child.queue_free()

	if result is Dictionary:
		var d: Dictionary = result
		var grade := str(d.get("grade", "-"))
		var score := int(d.get("score", 0))
		var total := int(d.get("total", 5))
		_grade_badge.text = "GRADE: %s (%d/%d)" % [grade, score, total]

		var questions: Variant = d.get("questions", d.get("results", []))
		if questions is Array:
			for i in range((questions as Array).size()):
				var q: Variant = questions[i]
				if q is Dictionary:
					var qd: Dictionary = q
					var passed := bool(qd.get("passed", false))
					var q_panel := PanelContainer.new()
					var sb := StyleBoxFlat.new()
					sb.bg_color = Color(0.10, 0.16, 0.14) if passed else Color(0.18, 0.10, 0.12)
					sb.set_corner_radius_all(4)
					sb.set_content_margin_all(7)
					q_panel.add_theme_stylebox_override("panel", sb)
					_exam_questions_box.add_child(q_panel)

					var lbl := Label.new()
					lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
					lbl.text = "Q%d [%s]: %s\nExpected: %s  |  Actual: %s" % [
						i + 1,
						"PASS" if passed else "FAIL",
						str(qd.get("prompt", qd.get("question", ""))),
						str(qd.get("expected", "")),
						str(qd.get("actual", qd.get("output", "")))
					]
					lbl.add_theme_color_override("font_color", Color(0.35, 0.96, 0.65) if passed else Color(1.0, 0.48, 0.45))
					q_panel.add_child(lbl)

	_refresh_leaderboard()


func _on_buy_part_pressed(part_id: String, price: float) -> void:
	if not GameState.spend_money(price):
		GameEvents.notification_pushed.emit("Not enough cash ($%d needed)." % int(price), "warning")
		return

	if part_id == "upgrade_electrician_240v":
		GameState.upgrade_circuit(2400.0)
	elif part_id == "upgrade_loft_preview":
		GameState.loft_unlocked = true
		GameEvents.notification_pushed.emit("VICTORY MILESTONE: City Loft Lease Secured! Phase 2 Unlocked!", "success")
	else:
		GameEvents.part_ordered.emit(part_id)
		var part := PartCatalog.get_part(part_id)
		GameEvents.notification_pushed.emit("Ordered %s — delivered to garage!" % str(part.get("name", part_id)), "info")

	_refresh_all()


func _on_ollama_test_pressed() -> void:
	if ollama_bridge == null:
		_ollama_status_lbl.text = "Status: Bridge not attached"
		return
	_ollama_status_lbl.text = "Status: Testing..."
	if ollama_bridge.has_method("test_connection"):
		ollama_bridge.call("test_connection")


func _on_ollama_send_pressed() -> void:
	if ollama_bridge == null:
		_ollama_response_lbl.text = "Ollama bridge not attached."
		return
	var prompt := _ollama_prompt_edit.text.strip_edges()
	if prompt == "":
		return
	_ollama_response_lbl.text = "Generating..."
	if ollama_bridge.has_method("send_prompt"):
		ollama_bridge.call("send_prompt", prompt)
	elif ollama_bridge.has_method("generate"):
		ollama_bridge.call("generate", prompt)


func _on_ollama_tested(ok: bool, msg: String = "") -> void:
	_ollama_status_lbl.text = "Status: %s%s" % ["Connected" if ok else "Failed", (" — " + msg) if msg != "" else ""]
	_ollama_status_lbl.add_theme_color_override("font_color", Color(0.30, 0.95, 0.65) if ok else Color(1.0, 0.40, 0.35))


func _on_ollama_response(text: String) -> void:
	_ollama_response_lbl.text = text


func _on_os_focus_requested(rig_node: Node) -> void:
	open_os(rig_node)


func _on_money_changed(_new_amount: float) -> void:
	if visible:
		_refresh_top_bar()
		_refresh_shop_buttons()


func _on_income_changed(_rate: float) -> void:
	if visible:
		_refresh_top_bar()


func _on_temp_changed(_temp: float, _throttle: float) -> void:
	if visible:
		_refresh_top_bar()
		_refresh_diagnostics_tab()


func _on_breaker_changed(_tripped: bool, _cur: float, _max_w: float) -> void:
	if visible:
		_refresh_top_bar()


func _on_rig_updated(_rig_id: String, _stats: Dictionary) -> void:
	if visible:
		_refresh_all()


func _on_model_graded(_gen_id: String, _score: int, _total: int, _grade: String, _income_rate: float) -> void:
	if visible:
		_refresh_leaderboard()
		_refresh_trainer_tab()
