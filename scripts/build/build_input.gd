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
	&"toggle_tray",
	&"toggle_debug",
	&"move_forward",
	&"move_back",
	&"move_left",
	&"move_right",
	&"sprint",
	&"toggle_help"
]


static func ensure_default_actions() -> void:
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
	_ensure_key(&"toggle_tray", KEY_TAB)
	_ensure_key(&"toggle_debug", KEY_F3)
	_ensure_key(&"move_forward", KEY_W)
	_ensure_key(&"move_back", KEY_S)
	_ensure_key(&"move_left", KEY_A)
	_ensure_key(&"move_right", KEY_D)
	_ensure_key(&"sprint", KEY_SHIFT)
	_ensure_key(&"toggle_help", KEY_H)


static func _ensure_key(
	action: StringName,
	keycode: Key,
	ctrl: bool = false,
	shift: bool = false
) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for existing in InputMap.action_get_events(action):
		if existing is InputEventKey:
			var ek := existing as InputEventKey
			if ek.physical_keycode == keycode and ek.ctrl_pressed == ctrl and ek.shift_pressed == shift:
				return
	var ev := InputEventKey.new()
	ev.device = -1
	ev.physical_keycode = keycode
	ev.ctrl_pressed = ctrl
	ev.shift_pressed = shift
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
