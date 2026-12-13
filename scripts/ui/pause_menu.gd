class_name PauseMenu
extends CanvasLayer

signal closed()
signal replay_tutorial_requested()

const SCENE_PATH: String = "res://scenes/ui/pause_menu.tscn"

var _feel: FeelConfig = null
var _settings: PlayerSettings = null
var _callbacks: Dictionary = {}

var _title_lbl: Label = null
var _close_btn: Button = null
var _tab_game: Button = null
var _tab_options: Button = null
var _tab_controls: Button = null

var _game_page: VBoxContainer = null
var _options_page: VBoxContainer = null
var _controls_page: VBoxContainer = null

var _btn_resume: Button = null
var _btn_diag: Button = null
var _btn_save: Button = null
var _btn_load: Button = null
var _btn_reset: Button = null
var _btn_replay_tut: Button = null
var _btn_vs: Button = null
var _btn_cl: Button = null
var _btn_dp: Button = null

var _sens_lbl: Label = null
var _sens_slider: HSlider = null
var _qual_lbl: Label = null
var _qual_opt: OptionButton = null
var _vol_lbl: Label = null
var _vol_slider: HSlider = null
var _lang_lbl: Label = null

var _controls_list: VBoxContainer = null
var _btn_reset_ctrl: Button = null
var _listening_action: StringName = &""
var _listening_button: Button = null
var _active_tab: String = "game"


static func create_instance() -> PauseMenu:
	var packed := ResourceLoader.load(SCENE_PATH) as PackedScene
	if packed != null:
		var inst := packed.instantiate()
		if inst is PauseMenu:
			return inst as PauseMenu
	return PauseMenu.new()


func _ready() -> void:
	layer = 30
	visible = false
	Loc.ensure_loaded()
	_bind_nodes()
	_wire_signals()
	_refresh_labels()
	if GameEvents != null and not GameEvents.input_bindings_changed.is_connected(_populate_controls):
		GameEvents.input_bindings_changed.connect(_populate_controls)


func setup(p_feel: FeelConfig, p_settings: PlayerSettings, p_callbacks: Dictionary) -> void:
	_feel = p_feel
	_settings = p_settings
	_callbacks = p_callbacks
	_sync_options_from_settings()
	_populate_controls()


func open_menu() -> void:
	_listening_action = &""
	_listening_button = null
	visible = true
	_sync_options_from_settings()
	_populate_controls()
	_switch_tab(_active_tab)


func close_menu() -> void:
	_listening_action = &""
	_listening_button = null
	visible = false
	closed.emit()


func toggle_menu() -> bool:
	if visible:
		close_menu()
	else:
		open_menu()
	return visible


func _input(event: InputEvent) -> void:
	if not visible or _listening_action == &"":
		return
	if event is InputEventKey:
		var ek := event as InputEventKey
		if not ek.pressed or ek.echo:
			return
		var kc := ek.physical_keycode if ek.physical_keycode != KEY_NONE else ek.keycode
		if kc == KEY_CTRL or kc == KEY_SHIFT or kc == KEY_ALT or kc == KEY_META:
			return
		get_viewport().set_input_as_handled()
		if kc == KEY_ESCAPE:
			_listening_action = &""
			_listening_button = null
			_populate_controls()
			return
		BuildInput.rebind_action_key(_listening_action, kc, ek.ctrl_pressed, ek.shift_pressed, ek.alt_pressed)
		_listening_action = &""
		_listening_button = null
		_populate_controls()


func _bind_nodes() -> void:
	var vb := get_node_or_null("Dimmer/Panel/VBox")
	if vb == null:
		return
	_title_lbl = vb.get_node_or_null("Header/TitleLabel") as Label
	_close_btn = vb.get_node_or_null("Header/BtnClose") as Button
	_tab_game = vb.get_node_or_null("Tabs/TabGame") as Button
	_tab_options = vb.get_node_or_null("Tabs/TabOptions") as Button
	_tab_controls = vb.get_node_or_null("Tabs/TabControls") as Button

	_game_page = vb.get_node_or_null("GamePage") as VBoxContainer
	_options_page = vb.get_node_or_null("OptionsPage") as VBoxContainer
	_controls_page = vb.get_node_or_null("ControlsPage") as VBoxContainer

	_btn_resume = vb.get_node_or_null("GamePage/BtnResume") as Button
	_btn_diag = vb.get_node_or_null("GamePage/BtnDiag") as Button
	_btn_save = vb.get_node_or_null("GamePage/SaveLoadRow/BtnSave") as Button
	_btn_load = vb.get_node_or_null("GamePage/SaveLoadRow/BtnLoad") as Button
	_btn_reset = vb.get_node_or_null("GamePage/BtnReset") as Button
	_btn_replay_tut = vb.get_node_or_null("GamePage/BtnReplayTutorial") as Button
	_btn_vs = vb.get_node_or_null("GamePage/SceneRow/BtnVS") as Button
	_btn_cl = vb.get_node_or_null("GamePage/SceneRow/BtnCL") as Button
	_btn_dp = vb.get_node_or_null("GamePage/SceneRow/BtnDP") as Button

	_sens_lbl = vb.get_node_or_null("OptionsPage/SensLabel") as Label
	_sens_slider = vb.get_node_or_null("OptionsPage/SensSlider") as HSlider
	_qual_lbl = vb.get_node_or_null("OptionsPage/QualityLabel") as Label
	_qual_opt = vb.get_node_or_null("OptionsPage/QualityOption") as OptionButton
	_vol_lbl = vb.get_node_or_null("OptionsPage/VolLabel") as Label
	_vol_slider = vb.get_node_or_null("OptionsPage/VolSlider") as HSlider
	_lang_lbl = vb.get_node_or_null("OptionsPage/LangLabel") as Label

	_controls_list = vb.get_node_or_null("ControlsPage/ControlsScroll/ControlsList") as VBoxContainer
	_btn_reset_ctrl = vb.get_node_or_null("ControlsPage/BtnResetControls") as Button


func _wire_signals() -> void:
	if _close_btn != null:
		_close_btn.pressed.connect(close_menu)
	if _btn_resume != null:
		_btn_resume.pressed.connect(close_menu)
	if _tab_game != null:
		_tab_game.pressed.connect(func() -> void: _switch_tab("game"))
	if _tab_options != null:
		_tab_options.pressed.connect(func() -> void: _switch_tab("options"))
	if _tab_controls != null:
		_tab_controls.pressed.connect(func() -> void: _switch_tab("controls"))

	if _btn_diag != null:
		_btn_diag.pressed.connect(func() -> void:
			close_menu()
			_invoke_cb("diagnostics")
		)
	if _btn_save != null:
		_btn_save.pressed.connect(func() -> void: _invoke_cb("save"))
	if _btn_load != null:
		_btn_load.pressed.connect(func() -> void:
			close_menu()
			_invoke_cb("load")
		)
	if _btn_reset != null:
		_btn_reset.pressed.connect(func() -> void:
			close_menu()
			_invoke_cb("reset")
		)
	if _btn_replay_tut != null:
		_btn_replay_tut.pressed.connect(func() -> void:
			close_menu()
			replay_tutorial_requested.emit()
		)
	if _btn_vs != null:
		_btn_vs.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://scenes/vertical_slice.tscn"))
	if _btn_cl != null:
		_btn_cl.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://scenes/cable_lab.tscn"))
	if _btn_dp != null:
		_btn_dp.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://scenes/dev_palace.tscn"))

	if _sens_slider != null:
		_sens_slider.value_changed.connect(func(v: float) -> void:
			if _settings != null:
				_settings.mouse_sensitivity = v
				_settings.save_settings()
				_settings.apply_to_scene(get_tree(), _feel)
		)
	if _qual_opt != null:
		_qual_opt.item_selected.connect(func(idx: int) -> void:
			if _settings != null:
				_settings.graphics_quality = idx
				_settings.save_settings()
				_settings.apply_to_scene(get_tree(), _feel)
		)
	if _vol_slider != null:
		_vol_slider.value_changed.connect(func(v: float) -> void:
			if _settings != null:
				_settings.master_volume = v
				_settings.save_settings()
		)
	if _btn_reset_ctrl != null:
		_btn_reset_ctrl.pressed.connect(func() -> void:
			_listening_action = &""
			_listening_button = null
			BuildInput.reset_to_defaults()
		)


func _invoke_cb(key: String) -> void:
	if _callbacks.has(key):
		var cb: Variant = _callbacks[key]
		if cb is Callable and (cb as Callable).is_valid():
			(cb as Callable).call()


func _switch_tab(tab_name: String) -> void:
	_active_tab = tab_name
	if _game_page != null:
		_game_page.visible = tab_name == "game"
	if _options_page != null:
		_options_page.visible = tab_name == "options"
	if _controls_page != null:
		_controls_page.visible = tab_name == "controls"
	for pair in [["game", _tab_game], ["options", _tab_options], ["controls", _tab_controls]]:
		var b := pair[1] as Button
		if b != null:
			b.add_theme_color_override("font_color", Color(0.35, 0.96, 1.0) if pair[0] == tab_name else Color(0.9, 0.95, 1.0))


func _refresh_labels() -> void:
	if _title_lbl != null: _title_lbl.text = Loc.t("MENU_TITLE")
	if _close_btn != null: _close_btn.text = Loc.t("MENU_RESUME")
	if _tab_game != null: _tab_game.text = Loc.t("MENU_TAB_GAME")
	if _tab_options != null: _tab_options.text = Loc.t("MENU_TAB_OPTIONS")
	if _tab_controls != null: _tab_controls.text = Loc.t("MENU_TAB_CONTROLS")
	if _btn_resume != null: _btn_resume.text = Loc.t("MENU_RESUME")
	if _btn_diag != null: _btn_diag.text = Loc.t("MENU_DIAGNOSTICS")
	if _btn_save != null: _btn_save.text = Loc.t("MENU_SAVE")
	if _btn_load != null: _btn_load.text = Loc.t("MENU_LOAD")
	if _btn_reset != null: _btn_reset.text = Loc.t("MENU_RESET")
	if _btn_replay_tut != null: _btn_replay_tut.text = Loc.t("MENU_REPLAY_TUTORIAL")
	if _btn_vs != null: _btn_vs.text = Loc.t("MENU_SWITCH_VS")
	if _btn_cl != null: _btn_cl.text = Loc.t("MENU_SWITCH_CL")
	if _btn_dp != null: _btn_dp.text = Loc.t("MENU_SWITCH_DP")
	if _sens_lbl != null: _sens_lbl.text = Loc.t("OPT_SENSITIVITY")
	if _qual_lbl != null: _qual_lbl.text = Loc.t("OPT_QUALITY")
	if _vol_lbl != null: _vol_lbl.text = Loc.t("OPT_VOLUME")
	if _lang_lbl != null: _lang_lbl.text = Loc.t("OPT_LANGUAGE")
	if _btn_reset_ctrl != null: _btn_reset_ctrl.text = Loc.t("CTRL_RESET_DEFAULTS")
	if _qual_opt != null and _qual_opt.item_count == 0:
		_qual_opt.add_item(Loc.t("OPT_QUALITY_LOW"), 0)
		_qual_opt.add_item(Loc.t("OPT_QUALITY_MED"), 1)
		_qual_opt.add_item(Loc.t("OPT_QUALITY_HIGH"), 2)


func _sync_options_from_settings() -> void:
	if _settings == null:
		return
	if _sens_slider != null:
		_sens_slider.set_value_no_signal(_settings.mouse_sensitivity)
	if _qual_opt != null and _settings.graphics_quality < _qual_opt.item_count:
		_qual_opt.select(_settings.graphics_quality)
	if _vol_slider != null:
		_vol_slider.set_value_no_signal(_settings.master_volume)


func _populate_controls() -> void:
	if _controls_list == null:
		return
	for c in _controls_list.get_children():
		_controls_list.remove_child(c)
		c.queue_free()
	for act in BuildInput.REBINDABLE_ACTIONS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		_controls_list.add_child(row)

		var lbl := Label.new()
		lbl.text = Loc.t("ACT_" + String(act))
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 12)
		row.add_child(lbl)

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(150, 0)
		btn.text = BuildInput.get_action_key_label(act)
		var target_act := act
		btn.pressed.connect(func() -> void:
			_listening_action = target_act
			_listening_button = btn
			btn.text = Loc.t("CTRL_LISTENING")
		)
		row.add_child(btn)
