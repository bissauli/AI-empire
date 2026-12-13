class_name VSHUD
extends CanvasLayer

const SCENE_PATH: String = "res://scenes/ui/vs_hud.tscn"

var _crosshair_box: Control = null
var _crosshair_dot: ColorRect = null
var _room_prompt_lbl: Label = null
var _room_warn_lbl: Label = null

var _cable_meter_panel: PanelContainer = null
var _cable_title_lbl: Label = null
var _cable_len_lbl: Label = null
var _cable_tension_bar: ProgressBar = null
var _cable_bend_lbl: Label = null

var _tooltip_panel: PanelContainer = null
var _tip_title_lbl: Label = null
var _tip_meta_lbl: Label = null
var _tip_state_lbl: Label = null
var _tip_error_lbl: Label = null

var _held_lbl: Label = null

var _inspect_top_bar: PanelContainer = null
var _inspect_title_lbl: Label = null
var _btn_front: Button = null
var _btn_interior: Button = null
var _btn_rear: Button = null
var _btn_top: Button = null
var _panel_btn: Button = null
var _power_btn: Button = null
var _diag_btn: Button = null
var _undo_btn: Button = null
var _redo_btn: Button = null
var _back_btn: Button = null

var _inspect_bottom_bar: PanelContainer = null
var _bench_title_lbl: Label = null
var _search_edit: LineEdit = null
var _cat_buttons: Dictionary = {}
var _compat_toggle: CheckButton = null
var _orbit_hint_lbl: Label = null
var _inspect_tray_box: HBoxContainer = null

var _cursor_pill: PanelContainer = null
var _cursor_pill_lbl: Label = null

var _checklist_header_lbl: Label = null
var _checklist_body: VBoxContainer = null
var _step_labels: Array[Label] = []
var _hotkey_hint_lbl: Label = null
var _toast_box: VBoxContainer = null
var _capture_hint: PanelContainer = null
var _capture_hint_lbl: Label = null

var _is_inspecting: bool = false
var _cursor_text: String = ""
var _cursor_is_error: bool = false
var _checklist_visible: bool = true
var _checklist_flags: Array[bool] = [false, false, false, false, false]
var _panel_open: bool = false
var _is_powered: bool = false

var _cached_bench_cables: Array[CLCableActor] = []
var _cached_held_cable: CLCableActor = null
var _cached_bench_actors: Array[VSPartActor] = []
var _cached_selected_actor: VSPartActor = null
var _cached_inspect_target: VSPartActor = null
var _tray_search: String = ""
var _tray_category: String = "all"
var _tray_compatible_only: bool = false

var _last_toast_msg: String = ""
var _last_toast_msec: int = 0

var _on_view_preset: Callable = Callable()
var _on_undo: Callable = Callable()
var _on_redo: Callable = Callable()
var _on_back: Callable = Callable()
var _on_select_bench_part: Callable = Callable()
var _on_toggle_panel: Callable = Callable()
var _on_toggle_power: Callable = Callable()
var _on_open_diagnostics: Callable = Callable()


static func create_instance() -> VSHUD:
	var packed := ResourceLoader.load(SCENE_PATH) as PackedScene
	if packed != null:
		var inst := packed.instantiate()
		if inst is VSHUD:
			return inst as VSHUD
	return VSHUD.new()


func _ready() -> void:
	layer = 15
	Loc.ensure_loaded()
	if get_node_or_null("Root") == null:
		var packed := ResourceLoader.load(SCENE_PATH) as PackedScene
		if packed != null:
			var inst := packed.instantiate()
			var root_node := inst.get_node_or_null("Root")
			if root_node != null:
				inst.remove_child(root_node)
				add_child(root_node)
			inst.queue_free()

	_bind_scene_nodes()
	_wire_ui_signals()
	_refresh_localized_labels()
	if GameEvents != null:
		if not GameEvents.notification_pushed.is_connected(_on_notification_pushed):
			GameEvents.notification_pushed.connect(_on_notification_pushed)
		if not GameEvents.input_bindings_changed.is_connected(_refresh_localized_labels):
			GameEvents.input_bindings_changed.connect(_refresh_localized_labels)


func _bind_scene_nodes() -> void:
	var r := get_node_or_null("Root")
	if r == null:
		return
	_crosshair_box = r.get_node_or_null("CrosshairBox") as Control
	_crosshair_dot = r.get_node_or_null("CrosshairBox/CrosshairDot") as ColorRect
	_room_prompt_lbl = r.get_node_or_null("CrosshairBox/RoomPromptLabel") as Label
	_room_warn_lbl = r.get_node_or_null("CrosshairBox/RoomWarnLabel") as Label

	_cable_meter_panel = r.get_node_or_null("CableMeterPanel") as PanelContainer
	_cable_title_lbl = r.get_node_or_null("CableMeterPanel/VBox/CableTitleLabel") as Label
	_cable_len_lbl = r.get_node_or_null("CableMeterPanel/VBox/CableLengthLabel") as Label
	_cable_tension_bar = r.get_node_or_null("CableMeterPanel/VBox/CableTensionBar") as ProgressBar
	_cable_bend_lbl = r.get_node_or_null("CableMeterPanel/VBox/CableBendLabel") as Label

	_tooltip_panel = r.get_node_or_null("HoverTooltipPanel") as PanelContainer
	_tip_title_lbl = r.get_node_or_null("HoverTooltipPanel/VBox/TipTitleLabel") as Label
	_tip_meta_lbl = r.get_node_or_null("HoverTooltipPanel/VBox/TipMetaLabel") as Label
	_tip_state_lbl = r.get_node_or_null("HoverTooltipPanel/VBox/TipStateLabel") as Label
	_tip_error_lbl = r.get_node_or_null("HoverTooltipPanel/VBox/TipErrorLabel") as Label

	_held_lbl = r.get_node_or_null("HeldLabel") as Label

	_inspect_top_bar = r.get_node_or_null("InspectTopBar") as PanelContainer
	_inspect_title_lbl = r.get_node_or_null("InspectTopBar/HBox/InspectTitleLabel") as Label
	_btn_front = r.get_node_or_null("InspectTopBar/HBox/BtnFront") as Button
	_btn_interior = r.get_node_or_null("InspectTopBar/HBox/BtnInterior") as Button
	_btn_rear = r.get_node_or_null("InspectTopBar/HBox/BtnRear") as Button
	_btn_top = r.get_node_or_null("InspectTopBar/HBox/BtnTop") as Button
	_panel_btn = r.get_node_or_null("InspectTopBar/HBox/BtnPanel") as Button
	_power_btn = r.get_node_or_null("InspectTopBar/HBox/BtnPower") as Button
	_diag_btn = r.get_node_or_null("InspectTopBar/HBox/BtnDiagnostics") as Button
	_undo_btn = r.get_node_or_null("InspectTopBar/HBox/BtnUndo") as Button
	_redo_btn = r.get_node_or_null("InspectTopBar/HBox/BtnRedo") as Button
	_back_btn = r.get_node_or_null("InspectTopBar/HBox/BtnBack") as Button

	_inspect_bottom_bar = r.get_node_or_null("InspectBottomBar") as PanelContainer
	_bench_title_lbl = r.get_node_or_null("InspectBottomBar/VBox/FilterRow/BenchTitleLabel") as Label
	_search_edit = r.get_node_or_null("InspectBottomBar/VBox/FilterRow/SearchEdit") as LineEdit
	_cat_buttons = {
		"all": r.get_node_or_null("InspectBottomBar/VBox/FilterRow/CatAll") as Button,
		"chassis": r.get_node_or_null("InspectBottomBar/VBox/FilterRow/CatChassis") as Button,
		"gpu": r.get_node_or_null("InspectBottomBar/VBox/FilterRow/CatGpu") as Button,
		"cooling": r.get_node_or_null("InspectBottomBar/VBox/FilterRow/CatCooling") as Button,
		"cable": r.get_node_or_null("InspectBottomBar/VBox/FilterRow/CatCable") as Button
	}
	_compat_toggle = r.get_node_or_null("InspectBottomBar/VBox/FilterRow/CompatibleToggle") as CheckButton
	_orbit_hint_lbl = r.get_node_or_null("InspectBottomBar/VBox/FilterRow/OrbitHintLabel") as Label
	_inspect_tray_box = r.get_node_or_null("InspectBottomBar/VBox/Scroll/InspectTrayBox") as HBoxContainer

	_cursor_pill = r.get_node_or_null("CursorPill") as PanelContainer
	_cursor_pill_lbl = r.get_node_or_null("CursorPill/CursorPillLabel") as Label

	_checklist_header_lbl = r.get_node_or_null("ChecklistMargin/ChecklistPanel/VBox/ChecklistHeader") as Label
	_checklist_body = r.get_node_or_null("ChecklistMargin/ChecklistPanel/VBox/ChecklistBody") as VBoxContainer
	_step_labels.clear()
	for i in range(5):
		var sl := r.get_node_or_null("ChecklistMargin/ChecklistPanel/VBox/ChecklistBody/Step%d" % i) as Label
		if sl != null:
			_step_labels.append(sl)

	_hotkey_hint_lbl = r.get_node_or_null("HotkeyHintMargin/HotkeyHintPanel/HotkeyHintLabel") as Label
	_toast_box = r.get_node_or_null("ToastMargin/ToastBox") as VBoxContainer
	_capture_hint = r.get_node_or_null("CaptureHint") as PanelContainer
	_capture_hint_lbl = r.get_node_or_null("CaptureHint/CaptureHintLabel") as Label


func _wire_ui_signals() -> void:
	var preset_map := {
		"front": _btn_front,
		"interior": _btn_interior,
		"rear": _btn_rear,
		"top": _btn_top
	}
	for pname in preset_map.keys():
		var btn := preset_map[pname] as Button
		if btn != null:
			var target_p := str(pname)
			btn.pressed.connect(func() -> void:
				if _on_view_preset.is_valid():
					_on_view_preset.call(target_p)
			)

	if _panel_btn != null:
		_panel_btn.pressed.connect(func() -> void:
			if _on_toggle_panel.is_valid():
				_on_toggle_panel.call()
		)
	if _power_btn != null:
		_power_btn.pressed.connect(func() -> void:
			if _on_toggle_power.is_valid():
				_on_toggle_power.call()
		)
	if _diag_btn != null:
		_diag_btn.pressed.connect(func() -> void:
			if _on_open_diagnostics.is_valid():
				_on_open_diagnostics.call()
		)
	if _undo_btn != null:
		_undo_btn.pressed.connect(func() -> void:
			if _on_undo.is_valid():
				_on_undo.call()
		)
	if _redo_btn != null:
		_redo_btn.pressed.connect(func() -> void:
			if _on_redo.is_valid():
				_on_redo.call()
		)
	if _back_btn != null:
		_back_btn.pressed.connect(func() -> void:
			if _on_back.is_valid():
				_on_back.call()
		)
	if _search_edit != null:
		_search_edit.text_changed.connect(func(new_text: String) -> void:
			_tray_search = new_text.strip_edges().to_lower()
			_rebuild_tray_buttons()
		)
	if _compat_toggle != null:
		_compat_toggle.toggled.connect(func(pressed_val: bool) -> void:
			_tray_compatible_only = pressed_val
			_rebuild_tray_buttons()
		)
	for cat_key in _cat_buttons.keys():
		var cbtn := _cat_buttons[cat_key] as Button
		if cbtn != null:
			var ck := str(cat_key)
			cbtn.pressed.connect(func() -> void:
				_tray_category = ck
				_update_cat_button_highlights()
				_rebuild_tray_buttons()
			)
	_update_cat_button_highlights()


func _refresh_localized_labels() -> void:
	if _btn_front != null:
		_btn_front.text = Loc.t("INSPECT_PRESET_FRONT", [BuildInput.get_action_key_label(&"view_preset_1")])
	if _btn_interior != null:
		_btn_interior.text = Loc.t("INSPECT_PRESET_INTERIOR", [BuildInput.get_action_key_label(&"view_preset_2")])
	if _btn_rear != null:
		_btn_rear.text = Loc.t("INSPECT_PRESET_REAR", [BuildInput.get_action_key_label(&"view_preset_3")])
	if _btn_top != null:
		_btn_top.text = Loc.t("INSPECT_PRESET_TOP", [BuildInput.get_action_key_label(&"view_preset_4")])
	if _diag_btn != null:
		_diag_btn.text = Loc.t("INSPECT_DIAGNOSTICS", [BuildInput.get_action_key_label(&"toggle_diagnostics")])
	if _undo_btn != null:
		_undo_btn.text = Loc.t("INSPECT_UNDO", [BuildInput.get_action_key_label(&"build_undo")])
	if _redo_btn != null:
		_redo_btn.text = Loc.t("INSPECT_REDO", [BuildInput.get_action_key_label(&"build_redo")])
	if _back_btn != null:
		_back_btn.text = Loc.t("INSPECT_BACK", [BuildInput.get_action_key_label(&"build_inspect")])
	if _bench_title_lbl != null:
		_bench_title_lbl.text = Loc.t("TRAY_TITLE")
	if _search_edit != null:
		_search_edit.placeholder_text = Loc.t("TRAY_SEARCH_PLACEHOLDER")
	if _compat_toggle != null:
		_compat_toggle.text = Loc.t("TRAY_COMPATIBLE_ONLY")
	if _orbit_hint_lbl != null:
		_orbit_hint_lbl.text = Loc.t("INSPECT_ORBIT_HINT")
	if _checklist_header_lbl != null:
		_checklist_header_lbl.text = Loc.t("HUD_CHECKLIST_HEADER", [BuildInput.get_action_key_label(&"toggle_help")])
	if _hotkey_hint_lbl != null:
		_hotkey_hint_lbl.text = Loc.t("HUD_HOTKEY_BAR", [
			BuildInput.get_action_key_label(&"toggle_debug"),
			BuildInput.get_action_key_label(&"toggle_diagnostics"),
			BuildInput.get_action_key_label(&"toggle_pause")
		])
	if _capture_hint_lbl != null:
		_capture_hint_lbl.text = Loc.t("HUD_CAPTURE_HINT")
	var cat_keys := {"all": "TRAY_CAT_ALL", "chassis": "TRAY_CAT_CHASSIS", "gpu": "TRAY_CAT_GPU", "cooling": "TRAY_CAT_COOLING", "cable": "TRAY_CAT_CABLE"}
	for ck in cat_keys.keys():
		var cb := _cat_buttons.get(ck) as Button
		if cb != null:
			cb.text = Loc.t(str(cat_keys[ck]))
	update_inspect_controls(_panel_btn != null and _panel_btn.visible, _panel_open, _power_btn != null and _power_btn.visible, _is_powered)
	update_checklist(_checklist_flags)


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


func bind_extra_actions(p_open_diagnostics: Callable) -> void:
	_on_open_diagnostics = p_open_diagnostics


func update_inspect_controls(has_panel: bool, panel_open: bool, can_power: bool, is_powered: bool) -> void:
	_panel_open = panel_open
	_is_powered = is_powered
	if _panel_btn != null:
		_panel_btn.visible = has_panel
		_panel_btn.text = Loc.t("INSPECT_CLOSE_LID" if panel_open else "INSPECT_OPEN_LID")
	if _power_btn != null:
		_power_btn.visible = can_power
		_power_btn.text = Loc.t("INSPECT_POWER_OFF" if is_powered else "INSPECT_POWER_ON")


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
		_inspect_title_lbl.text = Loc.t("INSPECT_TITLE_FMT", [title])


func set_room_prompt(prompt: String, warning_text: String = "") -> void:
	if _room_prompt_lbl == null or _crosshair_dot == null:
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


func set_hover_tooltip(
	visible_card: bool,
	title: String = "",
	meta_text: String = "",
	state_text: String = "",
	error_text: String = ""
) -> void:
	if _tooltip_panel == null:
		return
	_tooltip_panel.visible = visible_card and not title.is_empty()
	if not _tooltip_panel.visible:
		return
	if _tip_title_lbl != null:
		_tip_title_lbl.text = title
	if _tip_meta_lbl != null:
		_tip_meta_lbl.text = meta_text
		_tip_meta_lbl.visible = not meta_text.is_empty()
	if _tip_state_lbl != null:
		_tip_state_lbl.text = state_text
		_tip_state_lbl.visible = not state_text.is_empty()
	if _tip_error_lbl != null:
		_tip_error_lbl.text = error_text
		_tip_error_lbl.visible = not error_text.is_empty()


func set_cable_meter(
	active: bool,
	dist: float = 0.0,
	max_len: float = 2.6,
	locked: bool = false,
	cable_name: String = "",
	bend_bad: bool = false,
	tension_ratio: float = -1.0
) -> void:
	if _cable_meter_panel == null:
		return
	if not active:
		_cable_meter_panel.visible = false
		return
	_cable_meter_panel.visible = true
	var over := dist > max_len
	var rem := maxf(0.0, max_len - dist)
	var ratio := tension_ratio if tension_ratio >= 0.0 else clampf(dist / maxf(max_len, 0.05), 0.0, 1.25)

	if _cable_title_lbl != null:
		var cname := cable_name if not cable_name.is_empty() else "Cable"
		_cable_title_lbl.text = Loc.t("CABLE_METER_TITLE", [cname])
	if _cable_len_lbl != null:
		_cable_len_lbl.text = Loc.t("CABLE_METER_LEN_FMT", [dist, rem, max_len])
	if _cable_tension_bar != null:
		_cable_tension_bar.value = clampf(ratio * 100.0, 0.0, 100.0)
		var bar_col := Color(0.28, 0.90, 0.56)
		if over or ratio > 0.95:
			bar_col = Color(1.0, 0.30, 0.30)
		elif bend_bad or ratio > 0.78:
			bar_col = Color(1.0, 0.78, 0.24)
		_cable_tension_bar.modulate = bar_col
	if _cable_bend_lbl != null:
		var status_str := ""
		var col := Color(1.0, 0.84, 0.30)
		if over:
			status_str = Loc.t("CABLE_STATUS_TOO_FAR")
			col = Color(1.0, 0.30, 0.30)
		elif bend_bad:
			status_str = Loc.t("CABLE_STATUS_BEND")
			col = Color(1.0, 0.65, 0.22)
		elif locked:
			status_str = Loc.t("CABLE_STATUS_READY", [BuildInput.get_action_key_label(&"build_primary")])
			col = Color(0.30, 1.0, 0.55)
		else:
			status_str = Loc.t("CABLE_STATUS_ROUTING", [BuildInput.get_action_key_label(&"build_cancel")])
		_cable_bend_lbl.text = status_str
		_cable_bend_lbl.add_theme_color_override("font_color", col)


func set_held_text(text: String) -> void:
	if _held_lbl == null:
		return
	_held_lbl.visible = not text.is_empty()
	_held_lbl.text = text


func set_bench_parts(
	actors: Array[VSPartActor],
	selected_actor: VSPartActor,
	inspect_target: VSPartActor = null,
	loose_cables: Array[CLCableActor] = [],
	held_cable: CLCableActor = null
) -> void:
	_cached_bench_actors = actors.duplicate()
	_cached_bench_cables = loose_cables.duplicate()
	_cached_held_cable = held_cable
	if is_instance_valid(held_cable) and not _cached_bench_cables.has(held_cable):
		_cached_bench_cables.push_front(held_cable)
	_cached_selected_actor = selected_actor
	_cached_inspect_target = inspect_target
	_rebuild_tray_buttons()


func set_tray_filter(query: String, category_filter: String = "all", compatible_only: bool = false) -> void:
	_tray_search = query.strip_edges().to_lower()
	_tray_category = category_filter.to_lower()
	_tray_compatible_only = compatible_only
	if _search_edit != null and _search_edit.text != query:
		_search_edit.text = query
	if _compat_toggle != null and _compat_toggle.button_pressed != compatible_only:
		_compat_toggle.button_pressed = compatible_only
	_update_cat_button_highlights()
	_rebuild_tray_buttons()


func get_visible_bench_part_ids() -> Array[String]:
	var ids: Array[String] = []
	if _inspect_tray_box == null:
		return ids
	for c in _inspect_tray_box.get_children():
		if c is Button and c.has_meta("part_id"):
			ids.append(str(c.get_meta("part_id")))
	return ids


func _update_cat_button_highlights() -> void:
	for ck in _cat_buttons.keys():
		var b := _cat_buttons[ck] as Button
		if b != null:
			b.add_theme_color_override(
				"font_color",
				Color(0.35, 0.96, 1.0) if str(ck) == _tray_category else Color(0.88, 0.92, 0.98)
			)


func _matches_category(pd: PartData) -> bool:
	if _tray_category == "all":
		return true
	if _tray_category == "chassis":
		return pd.category == PartData.Category.CHASSIS or pd.category == PartData.Category.RACK
	if _tray_category == "gpu":
		return pd.category == PartData.Category.GPU
	if _tray_category == "cooling":
		return pd.category == PartData.Category.CPU_COOLER or pd.category == PartData.Category.FAN or pd.category == PartData.Category.COOLING_PROP
	if _tray_category == "cable":
		return pd.category == PartData.Category.CABLE
	return true


func _is_compatible_with_target(pd: PartData) -> bool:
	if _cached_inspect_target == null or _cached_inspect_target.model == null:
		return true
	var target_model := _cached_inspect_target.model
	for slot_id in target_model.get_all_slot_ids():
		if target_model.is_slot_occupied(slot_id):
			continue
		var sd := target_model.get_slot_def(slot_id)
		if sd != null and pd.has_any_tag(sd.accepted_tags):
			return true
	return false


func _rebuild_tray_buttons() -> void:
	if _inspect_tray_box == null:
		return
	for c in _inspect_tray_box.get_children():
		_inspect_tray_box.remove_child(c)
		c.queue_free()
	if _cached_bench_actors.is_empty() and _cached_bench_cables.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = Loc.t("TRAY_EMPTY")
		empty_lbl.add_theme_color_override("font_color", Color(0.68, 0.74, 0.82))
		_inspect_tray_box.add_child(empty_lbl)
		return

	var shown_count := 0
	for act in _cached_bench_actors:
		if act == null or not is_instance_valid(act) or act.part_data == null:
			continue
		var pd := act.part_data
		if not _tray_search.is_empty():
			var hay := (pd.display_name + " " + pd.id).to_lower()
			if hay.find(_tray_search) == -1:
				continue
		if not _matches_category(pd):
			continue
		if _tray_compatible_only and not _is_compatible_with_target(pd):
			continue

		_add_tray_button(act, pd.id, pd.display_name, act == _cached_selected_actor)
		shown_count += 1

	if _tray_category in ["all", "cable"]:
		for cable in _cached_bench_cables:
			if not is_instance_valid(cable) or cable.is_queued_for_deletion() or cable.cable_data == null:
				continue
			if not cable.is_loose and cable != _cached_held_cable:
				continue
			var data := cable.cable_data
			if not _tray_search.is_empty() and not (data.display_name + " " + data.id).to_lower().contains(_tray_search):
				continue
			if _tray_compatible_only and is_instance_valid(_cached_inspect_target):
				if _cached_inspect_target.get_best_open_port_for_cable(data) == null:
					continue
			_add_tray_button(cable, data.id, data.display_name, cable == _cached_held_cable)
			shown_count += 1

	if shown_count == 0:
		var none_lbl := Label.new()
		none_lbl.text = Loc.t("TRAY_NO_MATCH")
		none_lbl.add_theme_color_override("font_color", Color(0.70, 0.76, 0.84))
		_inspect_tray_box.add_child(none_lbl)


func _add_tray_button(item: Node3D, item_id: String, title: String, selected: bool) -> void:
	var btn := Button.new()
	btn.text = ("▶ " if selected else "") + title
	btn.set_meta("part_id", item_id)
	if selected:
		btn.add_theme_color_override("font_color", Color(0.30, 0.98, 0.55))
	btn.pressed.connect(func() -> void:
		if is_instance_valid(item) and not item.is_queued_for_deletion() and _on_select_bench_part.is_valid():
			_on_select_bench_part.call(item)
	)
	_inspect_tray_box.add_child(btn)


func update_checklist(steps_done: Array[bool]) -> void:
	_checklist_flags = steps_done.duplicate()
	var texts := [
		Loc.t("CHECK_STEP_0", [BuildInput.get_action_key_label(&"build_inspect")]),
		Loc.t("CHECK_STEP_1", [BuildInput.get_action_key_label(&"build_inspect")]),
		Loc.t("CHECK_STEP_2"),
		Loc.t("CHECK_STEP_3", [BuildInput.get_action_key_label(&"build_primary")]),
		Loc.t("CHECK_STEP_4", [BuildInput.get_action_key_label(&"build_primary"), BuildInput.get_action_key_label(&"build_undo")])
	]
	for i in range(mini(_step_labels.size(), texts.size())):
		var done := i < steps_done.size() and steps_done[i]
		_step_labels[i].text = "%s %s" % ["[x]" if done else "[ ]", texts[i]]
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


func get_toast_count() -> int:
	return _toast_box.get_child_count() if _toast_box != null else 0


func _on_notification_pushed(message: String, severity: String) -> void:
	if _toast_box == null:
		return
	var now_ms := Time.get_ticks_msec()
	if message == _last_toast_msg and (now_ms - _last_toast_msec) < 600:
		return
	_last_toast_msg = message
	_last_toast_msec = now_ms

	var border_col := Color(0.24, 0.84, 1.0, 0.92)
	var tag := "[INFO]"
	if severity == "success":
		border_col = Color(0.25, 0.94, 0.62, 0.95)
		tag = "[OK]"
	elif severity == "warning":
		border_col = Color(0.98, 0.78, 0.24, 0.95)
		tag = "[WARN]"
	elif severity == "error" or severity == "danger":
		border_col = Color(1.0, 0.30, 0.30, 0.95)
		tag = "[ERR]"

	var toast := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.08, 0.13, 0.92)
	sb.border_color = border_col
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(8)
	toast.add_theme_stylebox_override("panel", sb)
	toast.custom_minimum_size = Vector2(290, 0)
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_box.add_child(toast)

	var lbl := Label.new()
	lbl.text = "%s %s" % [tag, message]
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_size_override("font_size", 12)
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
