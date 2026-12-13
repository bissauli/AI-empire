class_name VSDebugOverlay
extends CanvasLayer

var feel: FeelConfig = null
var controller: VSBuildController = null
var rack_actor: VSPartActor = null

var _panel: PanelContainer = null
var _stats_lbl: Label = null
var _sliders: Dictionary = {}
var _toggles: Dictionary = {}
var _curve_opt: OptionButton = null

var _on_save: Callable = Callable()
var _on_load: Callable = Callable()
var _on_reset_room: Callable = Callable()


func _ready() -> void:
	layer = 30
	visible = false
	_build_ui()


func setup(
	p_feel: FeelConfig,
	p_controller: VSBuildController,
	p_rack_actor: VSPartActor,
	p_on_save: Callable,
	p_on_load: Callable,
	p_on_reset: Callable
) -> void:
	feel = p_feel
	controller = p_controller
	rack_actor = p_rack_actor
	_on_save = p_on_save
	_on_load = p_on_load
	_on_reset_room = p_on_reset
	_sync_from_feel()


func set_rack_actor(p_rack: VSPartActor) -> void:
	rack_actor = p_rack


func toggle_overlay() -> void:
	visible = not visible
	if controller != null:
		controller.set_debug_overlay_open(visible)
	if visible:
		_sync_from_feel()


func _process(_delta: float) -> void:
	if not visible or _stats_lbl == null:
		return
	var fps := Engine.get_frames_per_second()
	var state_str := String(InteractionStateMachine.state_name(controller.ism.current_state)) if controller != null else "-"
	var undo_n := controller.history.get_undo_count() if controller != null else 0
	var redo_n := controller.history.get_redo_count() if controller != null else 0
	var used_u := rack_actor.model.get_used_u_count() if rack_actor != null and rack_actor.model != null else 0
	var watts := rack_actor.model.get_total_power_draw_w() if rack_actor != null and rack_actor.model != null else 0.0
	_stats_lbl.text = "FPS: %d  |  State: %s\nUndo: %d  Redo: %d  |  Rack: %d/42U (%.0fW)" % [
		fps, state_str, undo_n, redo_n, used_u, watts
	]


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_panel = PanelContainer.new()
	_panel.anchor_left = 1.0
	_panel.anchor_right = 1.0
	_panel.anchor_top = 0.0
	_panel.anchor_bottom = 1.0
	_panel.offset_left = -355.0
	_panel.offset_right = -12.0
	_panel.offset_top = 96.0
	_panel.offset_bottom = -112.0

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.08, 0.12, 0.92)
	sb.border_color = Color(0.28, 0.72, 1.0, 0.85)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(10)
	_panel.add_theme_stylebox_override("panel", sb)
	root.add_child(_panel)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_panel.add_child(scroll)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 6)
	scroll.add_child(vbox)

	var hdr := HBoxContainer.new()
	vbox.add_child(hdr)
	var title := Label.new()
	title.text = "FEEL & BUILD TUNER [F3]"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_color_override("font_color", Color(0.32, 0.94, 1.0))
	title.add_theme_font_size_override("font_size", 14)
	hdr.add_child(title)

	var close_b := Button.new()
	close_b.text = "X"
	close_b.pressed.connect(toggle_overlay)
	hdr.add_child(close_b)

	_stats_lbl = Label.new()
	_stats_lbl.add_theme_font_size_override("font_size", 12)
	_stats_lbl.add_theme_color_override("font_color", Color(0.75, 0.92, 0.78))
	vbox.add_child(_stats_lbl)

	vbox.add_child(HSeparator.new())

	_add_slider(vbox, "snap_pull_radius_small_m", "Pull Radius (Small)", 0.05, 0.60, 0.01, "%.2fm")
	_add_slider(vbox, "snap_pull_radius_rack_m", "Pull Radius (Rack)", 0.05, 0.80, 0.01, "%.2fm")
	_add_slider(vbox, "inspect_snap_screen_px", "Magnet Cone (px)", 12.0, 120.0, 2.0, "%.0fpx")
	_add_slider(vbox, "snap_slide_duration_s", "Snap Slide Time", 0.05, 0.25, 0.005, "%.3fs")
	_add_slider(vbox, "snap_settle_duration_s", "Settle Time", 0.01, 0.10, 0.005, "%.3fs")
	_add_slider(vbox, "rotation_assist_strength", "Magnet Pull Strength", 0.0, 1.0, 0.05, "%.2f")
	_add_slider(vbox, "camera_blend_duration_s", "Camera Blend Time", 0.10, 0.50, 0.01, "%.2fs")
	_add_slider(vbox, "room_mouse_sensitivity", "Room Mouse Sens", 0.0005, 0.006, 0.0001, "%.4f")
	_add_slider(vbox, "inspect_orbit_sensitivity", "Orbit Sens", 0.001, 0.015, 0.0005, "%.4f")

	vbox.add_child(HSeparator.new())
	_add_toggle(vbox, "vfx_enabled", "VFX Particles & Pulses")
	_add_slider(vbox, "vfx_intensity", "VFX Intensity", 0.0, 2.0, 0.05, "%.2f")
	_add_toggle(vbox, "camera_feedback_enabled", "Camera Kick Feedback")
	_add_slider(vbox, "camera_kick_strength", "Camera Kick Strength", 0.0, 0.04, 0.002, "%.3fm")
	_add_slider(vbox, "pickup_lift_duration_s", "Pickup Lift Time", 0.03, 0.25, 0.01, "%.2fs")
	_add_slider(vbox, "place_settle_duration_s", "Place Settle Time", 0.04, 0.25, 0.01, "%.2fs")
	_add_slider(vbox, "glow_intensity", "LED Glow Intensity", 0.0, 1.2, 0.05, "%.2f")

	vbox.add_child(HSeparator.new())
	_add_toggle(vbox, "cable_assisted_mode", "Assisted Cable Alignment")
	_add_slider(vbox, "cable_overstretch_unplug_margin_m", "Overstretch Unplug Margin", 0.05, 0.50, 0.01, "%.2fm")
	_add_slider(vbox, "rack_channel_clearance_m", Loc.t("CHANNEL_CLEARANCE"), 0.01, 0.12, 0.01, "%.2fm")
	_add_slider(vbox, "cable_max_active_sims", "Max Active Cable Sims", 1.0, 20.0, 1.0, "%.0f")
	_add_toggle(vbox, "cable_web_quality_mode", "Web Cable Quality Mode")
	_add_toggle(vbox, "cable_bend_warning_enabled", "Cable Bend Radius Warning")

	var curve_row := HBoxContainer.new()
	vbox.add_child(curve_row)
	var clbl := Label.new()
	clbl.text = "Snap Curve:"
	clbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clbl.add_theme_font_size_override("font_size", 12)
	curve_row.add_child(clbl)

	_curve_opt = OptionButton.new()
	_curve_opt.add_item("Cubic (Smooth)", FeelConfig.EaseCurve.CUBIC)
	_curve_opt.add_item("Back (Bounce)", FeelConfig.EaseCurve.BACK)
	_curve_opt.add_item("Quint (Snappy)", FeelConfig.EaseCurve.QUINT)
	_curve_opt.add_item("Expo (Fast)", FeelConfig.EaseCurve.EXPO)
	_curve_opt.item_selected.connect(func(idx: int) -> void:
		if feel != null:
			feel.snap_ease_curve = _curve_opt.get_item_id(idx) as FeelConfig.EaseCurve
	)
	curve_row.add_child(_curve_opt)

	vbox.add_child(HSeparator.new())

	var btn_grid := GridContainer.new()
	btn_grid.columns = 2
	btn_grid.add_theme_constant_override("h_separation", 6)
	btn_grid.add_theme_constant_override("v_separation", 6)
	vbox.add_child(btn_grid)

	var reset_feel_b := Button.new()
	reset_feel_b.text = "Reset Feel Defaults"
	reset_feel_b.pressed.connect(_reset_feel_defaults)
	btn_grid.add_child(reset_feel_b)

	var reset_room_b := Button.new()
	reset_room_b.text = "Reset Room [F1]"
	reset_room_b.pressed.connect(func() -> void:
		if _on_reset_room.is_valid():
			_on_reset_room.call()
	)
	btn_grid.add_child(reset_room_b)

	var save_b := Button.new()
	save_b.text = "Save Rack [F5]"
	save_b.pressed.connect(func() -> void:
		if _on_save.is_valid():
			_on_save.call()
	)
	btn_grid.add_child(save_b)

	var load_b := Button.new()
	load_b.text = "Load Rack [F9]"
	load_b.pressed.connect(func() -> void:
		if _on_load.is_valid():
			_on_load.call()
	)
	btn_grid.add_child(load_b)


func _add_slider(parent: VBoxContainer, prop: String, label_text: String, min_v: float, max_v: float, step_v: float, fmt: String) -> void:
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 1)
	parent.add_child(row)

	var top := HBoxContainer.new()
	row.add_child(top)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 12)
	top.add_child(lbl)

	var val_lbl := Label.new()
	val_lbl.add_theme_font_size_override("font_size", 12)
	val_lbl.add_theme_color_override("font_color", Color(0.35, 0.94, 1.0))
	top.add_child(val_lbl)

	var s := HSlider.new()
	s.min_value = min_v
	s.max_value = max_v
	s.step = step_v
	s.value_changed.connect(func(v: float) -> void:
		if feel != null:
			feel.set(prop, v)
		val_lbl.text = fmt % v
	)
	row.add_child(s)
	_sliders[prop] = {"slider": s, "label": val_lbl, "fmt": fmt}


func _add_toggle(parent: VBoxContainer, prop: String, label_text: String) -> void:
	var cb := CheckButton.new()
	cb.text = label_text
	cb.add_theme_font_size_override("font_size", 12)
	cb.toggled.connect(func(on: bool) -> void:
		if feel != null:
			feel.set(prop, on)
	)
	parent.add_child(cb)
	_toggles[prop] = cb


func _sync_from_feel() -> void:
	if feel == null:
		return
	for prop_v in _sliders.keys():
		var prop := str(prop_v)
		var entry: Dictionary = _sliders[prop]
		var val := float(feel.get(prop))
		(entry["slider"] as HSlider).set_value_no_signal(val)
		(entry["label"] as Label).text = str(entry["fmt"]) % val
	for prop_v in _toggles.keys():
		var prop := str(prop_v)
		var cb := _toggles[prop] as CheckButton
		if cb != null:
			cb.set_pressed_no_signal(bool(feel.get(prop)))
	if _curve_opt != null:
		for i in range(_curve_opt.item_count):
			if _curve_opt.get_item_id(i) == int(feel.snap_ease_curve):
				_curve_opt.select(i)
				break


func _reset_feel_defaults() -> void:
	if feel == null:
		return
	var def := FeelConfig.new()
	for prop_v in _sliders.keys():
		var prop := str(prop_v)
		feel.set(prop, def.get(prop))
	for prop_v in _toggles.keys():
		var prop := str(prop_v)
		feel.set(prop, def.get(prop))
	feel.snap_ease_curve = def.snap_ease_curve
	_sync_from_feel()
	GameEvents.notification_pushed.emit("Reset feel settings to defaults.", "info")
