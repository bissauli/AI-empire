extends Node3D
## Wires the simulation to the garage, player and UI.

const AUTOSAVE_SECONDS := 20.0
const KEYS := {
	"move_forward": KEY_W, "move_back": KEY_S, "move_left": KEY_A, "move_right": KEY_D, "sprint": KEY_SHIFT,
}

var save_path := "user://save.json"
var sim: GameSim
var garage: Garage
var player := Player.new()
var hud := Hud.new()
var terminal: Terminal
var pause := PauseMenu.new()
var _autosave := AUTOSAVE_SECONDS
var _held_shown := ""
var _dirty := false


func _ready() -> void:
	_register_keys()
	add_child(player)
	add_child(hud)
	add_child(pause)
	pause.resumed.connect(_capture)
	pause.new_game_requested.connect(_new_game)
	pause.sensitivity_changed.connect(func(value: float) -> void: player.sensitivity = value)
	var data: Variant = SaveStore.read(save_path)
	var loaded := GameSim.from_dict(data)
	if loaded != null:
		player.sensitivity = clampf(float(data.get("sensitivity", 1.0)), 0.2, 3.0)
	_start(loaded if loaded != null else GameSim.new())
	if loaded == null and FileAccess.file_exists(save_path):
		# Keep the unreadable file for recovery instead of overwriting it.
		DirAccess.rename_absolute(save_path, save_path + ".bad")
		hud.toast("The save could not be read. It was kept as save.json.bad.")
	pause.slider.set_value_no_signal(player.sensitivity)


func _start(p_sim: GameSim) -> void:
	for node: Node in [garage, terminal]:
		if node != null:
			remove_child(node)
			node.queue_free()
	sim = p_sim
	garage = Garage.new()
	add_child(garage)
	garage.setup(sim)
	terminal = Terminal.new()
	add_child(terminal)
	terminal.setup(sim)
	terminal.closed.connect(_on_terminal_closed)
	terminal.failed.connect(hud.toast)
	garage.terminal_requested.connect(_open_terminal)
	sim.changed.connect(func() -> void: _dirty = true)
	player.position = Vector3(0, 0.02, -0.4)
	player.rotation = Vector3.ZERO
	player.camera.rotation = Vector3(-0.45, 0, 0)
	_held_shown = ""
	for child in player.hand.get_children():
		child.queue_free()
	_refresh()


func _process(delta: float) -> void:
	if pause.visible:
		return
	sim.tick(delta)
	if _dirty:
		_refresh()
	var spot := player.aimed() if player.enabled else null
	var prompt: String = spot.describe.call() if spot != null else ""
	hud.update(sim, prompt, Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or terminal.visible)
	_autosave -= delta
	if _autosave <= 0.0:
		save()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if terminal.visible:
			terminal.close()
		elif pause.visible:
			pause.close()
		else:
			player.enabled = false
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			pause.open()
			save()
		get_viewport().set_input_as_handled()
		return
	if pause.visible or terminal.visible or not event is InputEventMouseButton or not event.pressed:
		return
	# Browsers only grant pointer lock from a click.
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_capture()
	elif event.button_index == MOUSE_BUTTON_LEFT:
		use_aimed()
	elif event.button_index == MOUSE_BUTTON_RIGHT and sim.held != "":
		act(sim.shelve())


func use_aimed() -> void:
	var spot := player.aimed()
	if spot != null:
		act(spot.use.call())


func act(reason: String) -> void:
	if reason != "":
		hud.toast(reason)


func save() -> void:
	_autosave = AUTOSAVE_SECONDS
	if not SaveStore.write(save_path, sim, player.sensitivity):
		hud.toast("Could not save the game.")


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and sim != null:
		save()


func _refresh() -> void:
	_dirty = false
	garage.refresh()
	terminal.refresh()
	if _held_shown != sim.held:
		_held_shown = sim.held
		for child in player.hand.get_children():
			child.queue_free()
		if sim.held != "":
			var node := Build3D.part(player.hand, sim.held)
			node.scale = Vector3.ONE * (0.6 if PartDB.category(sim.held) in ["mobo", "gpu"] else 1.2)
			node.rotation_degrees = Vector3(20, 60, 0)


func _capture() -> void:
	player.enabled = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _open_terminal() -> void:
	player.enabled = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.set_overlay_hidden(true)
	terminal.open()


func _on_terminal_closed() -> void:
	hud.set_overlay_hidden(false)
	_capture()
	save()


func _new_game() -> void:
	_start(GameSim.new())
	pause.close()
	save()


func _register_keys() -> void:
	for action: String in KEYS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
			var event := InputEventKey.new()
			event.physical_keycode = KEYS[action]
			InputMap.action_add_event(action, event)
