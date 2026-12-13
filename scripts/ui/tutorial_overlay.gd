class_name TutorialOverlay
extends CanvasLayer

const SCENE_PATH: String = "res://scenes/ui/tutorial_overlay.tscn"
const TOTAL_STEPS: int = 5

var _settings: PlayerSettings = null
var _title_lbl: Label = null
var _body_lbl: Label = null
var _skip_btn: Button = null

var _step: int = 0
var _active: bool = false
var _completed: bool = false


static func create_instance() -> TutorialOverlay:
	var packed := ResourceLoader.load(SCENE_PATH) as PackedScene
	if packed != null:
		var inst := packed.instantiate()
		if inst is TutorialOverlay:
			return inst as TutorialOverlay
	return TutorialOverlay.new()


func _ready() -> void:
	layer = 20
	visible = false
	Loc.ensure_loaded()
	_title_lbl = get_node_or_null("Root/TopCenter/VBox/Header/TitleLabel") as Label
	_skip_btn = get_node_or_null("Root/TopCenter/VBox/Header/BtnSkip") as Button
	_body_lbl = get_node_or_null("Root/TopCenter/VBox/BodyLabel") as Label
	if _skip_btn != null:
		_skip_btn.pressed.connect(skip_tutorial)
	_connect_events()


func bind_settings(p_settings: PlayerSettings) -> void:
	_settings = p_settings
	if _settings != null:
		_completed = _settings.tutorial_completed


func start_tutorial(force_restart: bool = false) -> void:
	if DisplayServer.get_name() == "headless" and not force_restart:
		return
	if _completed and not force_restart:
		return
	_completed = false
	_step = 0
	_active = true
	visible = true
	_refresh_step_ui()


func replay_tutorial() -> void:
	if _settings != null:
		_settings.tutorial_completed = false
		_settings.save_settings()
	start_tutorial(true)


func skip_tutorial() -> void:
	_active = false
	_completed = true
	visible = false
	if _settings != null:
		_settings.tutorial_completed = true
		_settings.save_settings()


func get_current_step() -> int:
	return _step


func is_completed() -> bool:
	return _completed


func _connect_events() -> void:
	if GameEvents == null:
		return
	if not GameEvents.part_picked_up.is_connected(_on_part_picked_up):
		GameEvents.part_picked_up.connect(_on_part_picked_up)
	if not GameEvents.interaction_state_changed.is_connected(_on_state_changed):
		GameEvents.interaction_state_changed.connect(_on_state_changed)
	if not GameEvents.slot_part_attached.is_connected(_on_slot_attached):
		GameEvents.slot_part_attached.connect(_on_slot_attached)
	if not GameEvents.cable_connected.is_connected(_on_cable_connected):
		GameEvents.cable_connected.connect(_on_cable_connected)
	if not GameEvents.container_power_changed.is_connected(_on_power_changed):
		GameEvents.container_power_changed.connect(_on_power_changed)
	if not GameEvents.input_bindings_changed.is_connected(_refresh_step_ui):
		GameEvents.input_bindings_changed.connect(_refresh_step_ui)


func _on_part_picked_up(_part_id: String, _instance_id: String) -> void:
	if _active and _step == 0:
		_advance_to(1)


func _on_state_changed(_prev: StringName, new_state: StringName) -> void:
	if _active and (_step == 0 or _step == 1) and new_state == &"Inspecting":
		_advance_to(2)


func _on_slot_attached(_cid: String, _sid: String, _pid: String) -> void:
	if _active and _step <= 2:
		_advance_to(3)


func _on_cable_connected(_cab: String, _from_p: String, _to_p: String) -> void:
	if _active and _step <= 3:
		_advance_to(4)


func _on_power_changed(_cid: String, powered: bool) -> void:
	if _active and _step <= 4 and powered:
		_finish_tutorial()


func _advance_to(next_step: int) -> void:
	_step = next_step
	_refresh_step_ui()


func _finish_tutorial() -> void:
	_step = TOTAL_STEPS
	_active = false
	_completed = true
	if _settings != null:
		_settings.tutorial_completed = true
		_settings.save_settings()
	if _title_lbl != null:
		_title_lbl.text = Loc.t("TUT_TITLE", [TOTAL_STEPS, TOTAL_STEPS])
	if _body_lbl != null:
		_body_lbl.text = Loc.t("TUT_DONE")
	if is_inside_tree():
		var tw := create_tween()
		tw.tween_interval(2.4)
		tw.tween_callback(func() -> void: visible = false)


func _refresh_step_ui() -> void:
	if not _active:
		return
	if _skip_btn != null:
		_skip_btn.text = Loc.t("TUT_SKIP")
	if _title_lbl != null:
		_title_lbl.text = Loc.t("TUT_TITLE", [mini(_step + 1, TOTAL_STEPS), TOTAL_STEPS])
	if _body_lbl == null:
		return
	var k_prim := BuildInput.get_action_key_label(&"build_primary")
	var k_insp := BuildInput.get_action_key_label(&"build_inspect")
	match _step:
		0:
			_body_lbl.text = Loc.t("TUT_STEP_0", [k_prim, k_insp])
		1:
			_body_lbl.text = Loc.t("TUT_STEP_1", [k_insp])
		2:
			_body_lbl.text = Loc.t("TUT_STEP_2", [k_prim])
		3:
			_body_lbl.text = Loc.t("TUT_STEP_3", [k_prim])
		4:
			_body_lbl.text = Loc.t("TUT_STEP_4", [k_prim])
