class_name BuildInput
extends RefCounted

const BINDINGS_PATH: String = "user://input_bindings.cfg"

const ALL_ACTIONS: Array[StringName] = [
	&"build_primary",
	&"build_inspect",
	&"build_remove",
	&"build_rotate",
	&"build_cancel",
	&"cam_orbit",
	&"cam_zoom_in",
	&"cam_zoom_out",
	&"build_undo",
	&"build_redo",
	&"view_preset_1",
	&"view_preset_2",
	&"view_preset_3",
	&"view_preset_4",
	&"route_pin",
	&"route_clear",
	&"route_rack",
	&"toggle_tray",
	&"toggle_debug",
	&"move_forward",
	&"move_back",
	&"move_left",
	&"move_right",
	&"sprint",
	&"toggle_help",
	&"toggle_diagnostics",
	&"toggle_pause"
]

const REBINDABLE_ACTIONS: Array[StringName] = [
	&"move_forward",
	&"move_back",
	&"move_left",
	&"move_right",
	&"sprint",
	&"build_inspect",
	&"build_remove",
	&"build_rotate",
	&"build_undo",
	&"build_redo",
	&"view_preset_1",
	&"view_preset_2",
	&"view_preset_3",
	&"view_preset_4",
	&"route_pin",
	&"route_clear",
	&"route_rack",
	&"toggle_tray",
	&"toggle_diagnostics",
	&"toggle_help",
	&"toggle_debug",
	&"toggle_pause"
]

static var _loaded_user_bindings: bool = false


static func ensure_default_actions() -> void:
	_apply_default_events()
	if not _loaded_user_bindings:
		_loaded_user_bindings = true
		load_user_bindings(BINDINGS_PATH)


static func _apply_default_events() -> void:
	_ensure_mouse(&"build_primary", MOUSE_BUTTON_LEFT)
	_ensure_key(&"build_inspect", KEY_F)
	_ensure_key(&"build_remove", KEY_X)
	_ensure_key(&"build_rotate", KEY_R)
	_ensure_mouse(&"build_cancel", MOUSE_BUTTON_RIGHT)
	_ensure_key(&"build_cancel", KEY_ESCAPE)
	_ensure_mouse(&"cam_orbit", MOUSE_BUTTON_RIGHT)
	_ensure_mouse(&"cam_orbit", MOUSE_BUTTON_MIDDLE)
	_ensure_mouse(&"cam_zoom_in", MOUSE_BUTTON_WHEEL_UP)
	_ensure_mouse(&"cam_zoom_out", MOUSE_BUTTON_WHEEL_DOWN)
	_ensure_key(&"build_undo", KEY_Z, true)
	_ensure_key(&"build_redo", KEY_Y, true)
	_ensure_key(&"build_redo", KEY_Z, true, true)
	_ensure_key(&"view_preset_1", KEY_1)
	_ensure_key(&"view_preset_2", KEY_2)
	_ensure_key(&"view_preset_3", KEY_3)
	_ensure_key(&"view_preset_4", KEY_4)
	_ensure_key(&"route_pin", KEY_V)
	_ensure_key(&"route_clear", KEY_BACKSPACE)
	_ensure_key(&"route_rack", KEY_G)
	_ensure_key(&"toggle_tray", KEY_TAB)
	_ensure_key(&"toggle_debug", KEY_F3)
	_ensure_key(&"move_forward", KEY_W)
	_ensure_key(&"move_back", KEY_S)
	_ensure_key(&"move_left", KEY_A)
	_ensure_key(&"move_right", KEY_D)
	_ensure_key(&"sprint", KEY_SHIFT)
	_ensure_key(&"toggle_help", KEY_H)
	_ensure_key(&"toggle_diagnostics", KEY_I)
	_ensure_key(&"toggle_pause", KEY_P)


static func rebind_action_key(
	action: StringName,
	keycode: Key,
	ctrl: bool = false,
	shift: bool = false,
	alt: bool = false,
	path: String = BINDINGS_PATH
) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var preserved_mouse: Array[InputEvent] = []
	for ev in InputMap.action_get_events(action):
		if not (ev is InputEventKey):
			preserved_mouse.append(ev)
	InputMap.action_erase_events(action)
	for mev in preserved_mouse:
		InputMap.action_add_event(action, mev)
	var kev := InputEventKey.new()
	kev.device = -1
	kev.physical_keycode = keycode
	kev.ctrl_pressed = ctrl
	kev.shift_pressed = shift
	kev.alt_pressed = alt
	InputMap.action_add_event(action, kev)
	save_user_bindings(path)
	if GameEvents != null:
		GameEvents.input_bindings_changed.emit()


static func save_user_bindings(path: String = BINDINGS_PATH) -> Error:
	var cfg := ConfigFile.new()
	for action in REBINDABLE_ACTIONS:
		if not InputMap.has_action(action):
			continue
		for ev in InputMap.action_get_events(action):
			if ev is InputEventKey:
				var ek := ev as InputEventKey
				var sec := String(action)
				cfg.set_value(sec, "physical_keycode", int(ek.physical_keycode))
				cfg.set_value(sec, "ctrl", ek.ctrl_pressed)
				cfg.set_value(sec, "shift", ek.shift_pressed)
				cfg.set_value(sec, "alt", ek.alt_pressed)
				break
	return cfg.save(path)


static func load_user_bindings(path: String = BINDINGS_PATH) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return false
	for action in REBINDABLE_ACTIONS:
		var sec := String(action)
		if not cfg.has_section(sec):
			continue
		var kc_int := int(cfg.get_value(sec, "physical_keycode", 0))
		if kc_int <= 0:
			continue
		var ctrl := bool(cfg.get_value(sec, "ctrl", false))
		var shift := bool(cfg.get_value(sec, "shift", false))
		var alt := bool(cfg.get_value(sec, "alt", false))
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		var preserved: Array[InputEvent] = []
		for ev in InputMap.action_get_events(action):
			if not (ev is InputEventKey):
				preserved.append(ev)
		InputMap.action_erase_events(action)
		for mev in preserved:
			InputMap.action_add_event(action, mev)
		var kev := InputEventKey.new()
		kev.device = -1
		kev.physical_keycode = kc_int as Key
		kev.ctrl_pressed = ctrl
		kev.shift_pressed = shift
		kev.alt_pressed = alt
		InputMap.action_add_event(action, kev)
	return true


static func reset_to_defaults(path: String = BINDINGS_PATH) -> void:
	for action in ALL_ACTIONS:
		if InputMap.has_action(action):
			InputMap.action_erase_events(action)
	_apply_default_events()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if GameEvents != null:
		GameEvents.input_bindings_changed.emit()


static func get_action_key_label(action: StringName) -> String:
	if not InputMap.has_action(action):
		return String(action)
	var events := InputMap.action_get_events(action)
	if events.is_empty():
		return "-"
	var ev := events[0]
	if ev is InputEventMouseButton:
		match (ev as InputEventMouseButton).button_index:
			MOUSE_BUTTON_LEFT:
				return "LMB"
			MOUSE_BUTTON_RIGHT:
				return "RMB"
			MOUSE_BUTTON_MIDDLE:
				return "MMB"
			MOUSE_BUTTON_WHEEL_UP:
				return "WheelUp"
			MOUSE_BUTTON_WHEEL_DOWN:
				return "WheelDn"
			_:
				return "Mouse%d" % (ev as InputEventMouseButton).button_index
	if ev is InputEventKey:
		var ek := ev as InputEventKey
		var parts: PackedStringArray = []
		if ek.ctrl_pressed:
			parts.append("Ctrl")
		if ek.shift_pressed:
			parts.append("Shift")
		if ek.alt_pressed:
			parts.append("Alt")
		var key_code := ek.physical_keycode if ek.physical_keycode != KEY_NONE else ek.keycode
		var key_name := OS.get_keycode_string(key_code)
		if key_name == "Escape":
			key_name = "Esc"
		parts.append(key_name)
		return "+".join(parts)
	return ev.as_text()


static func _ensure_key(
	action: StringName,
	keycode: Key,
	ctrl: bool = false,
	shift: bool = false,
	alt: bool = false
) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for existing in InputMap.action_get_events(action):
		if existing is InputEventKey:
			var ek := existing as InputEventKey
			if ek.physical_keycode == keycode and ek.ctrl_pressed == ctrl and ek.shift_pressed == shift and ek.alt_pressed == alt:
				return
	var ev := InputEventKey.new()
	ev.device = -1
	ev.physical_keycode = keycode
	ev.ctrl_pressed = ctrl
	ev.shift_pressed = shift
	ev.alt_pressed = alt
	InputMap.action_add_event(action, ev)


static func _ensure_mouse(action: StringName, button: MouseButton) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for existing in InputMap.action_get_events(action):
		if existing is InputEventMouseButton and (existing as InputEventMouseButton).button_index == button:
			return
	var ev := InputEventMouseButton.new()
	ev.device = -1
	ev.button_index = button
	InputMap.action_add_event(action, ev)
