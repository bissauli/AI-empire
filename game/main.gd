extends Node3D
## Wires the simulation to the garage, player and UI.

const AUTOSAVE_SECONDS := 20.0
const LOCK_SECONDS := 0.7 ## How long a browser gets to grant the mouse capture.
const CLICK_PIXELS := 8.0 ## In free look, moving further than this is a drag, not a click.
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
var card := DemoCard.new()
var quality := Quality.new()
var _focus: Hotspot
var _focus_node: Node3D
var _card_shown := false
var _autosave := AUTOSAVE_SECONDS
var _held_shown := ""
var _dirty := false
var _lock_wait := 0.0
var _was_locked := false


func _ready() -> void:
	_register_keys()
	add_child(player)
	add_child(hud)
	add_child(pause)
	add_child(card)
	add_child(quality)
	add_child(Sfx.new())
	card.resumed.connect(_capture)
	card.restarted.connect(_new_game)
	pause.resumed.connect(_capture)
	pause.new_game_requested.connect(_new_game)
	pause.sensitivity_changed.connect(func(value: float) -> void: player.sensitivity = value)
	if Edition.is_demo():
		# The demo is a few minutes long and always starts fresh.
		_start(GameSim.new_demo())
		Build3D.warm_up(garage, player.camera, sim.inventory)
		pause.slider.set_value_no_signal(player.sensitivity)
		return
	var data: Variant = SaveStore.read(save_path)
	var loaded := GameSim.from_dict(data)
	if loaded != null:
		player.sensitivity = clampf(float(data.get("sensitivity", 1.0)), 0.2, 3.0)
	_start(loaded if loaded != null else GameSim.new())
	Build3D.warm_up(garage, player.camera, sim.inventory)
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
	_focus = null
	_focus_node = null
	_card_shown = false
	garage = Garage.new()
	add_child(garage)
	garage.setup(sim)
	terminal = Terminal.new()
	add_child(terminal)
	terminal.setup(sim)
	terminal.closed.connect(_on_terminal_closed)
	terminal.failed.connect(func(reason: String) -> void:
		hud.toast(reason)
		Sfx.play("error"))
	garage.terminal_requested.connect(_open_terminal)
	sim.changed.connect(func() -> void: _dirty = true)
	# The demo opens at the bench, with every part in view.
	player.position = Vector3(0, 0.02, -1.35 if sim.demo else -0.4)
	player.rotation = Vector3.ZERO
	player.camera.rotation = Vector3(-0.72 if sim.demo else -0.45, 0, 0)
	_held_shown = ""
	for child in player.hand.get_children():
		child.queue_free()
	_refresh()


func _process(delta: float) -> void:
	if pause.visible or card.visible:
		return
	sim.tick(delta)
	_check_lock(delta)
	if _dirty:
		_refresh()
	var spot := player.aimed() if player.enabled else null
	var prompt: String = spot.describe.call() if spot != null else ""
	_set_focus(spot if prompt != "" else null)
	hud.update(sim, prompt, _playing() or terminal.visible, player.aim_point())
	hud.point_at(player.camera, garage.marker.target, player.enabled)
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
	if pause.visible or terminal.visible or card.visible or not event is InputEventMouseButton:
		return
	if player.free_look and event.button_index == MOUSE_BUTTON_LEFT:
		# The button also turns the view, so a click counts when it is released in place.
		if event.pressed:
			player.dragged = 0.0
		elif player.dragged < CLICK_PIXELS:
			use_aimed()
		return
	if not event.pressed:
		return
	# Browsers only grant pointer lock from a click.
	if not _playing():
		_capture()
	elif event.button_index == MOUSE_BUTTON_LEFT:
		use_aimed()
	elif event.button_index == MOUSE_BUTTON_RIGHT and sim.held != "":
		act(sim.shelve)


func use_aimed() -> void:
	var spot := player.aimed_now()
	var prompt: String = spot.describe.call() if spot != null else ""
	if prompt.begins_with("!"):
		act(func() -> String: return prompt.trim_prefix("!"))
	elif prompt != "":
		act(spot.use)


## Runs a GameSim action and answers it with sound and, when it matters, a message.
func act(action: Callable) -> void:
	var held := sim.held
	var powered := sim.powered
	var plugged := sim.plugged
	var tripped := sim.tripped
	var door := sim.door_open
	var online := sim.rack.online()
	var stored := sim.inventory.size()
	var reason: String = action.call()
	if reason != "":
		hud.toast(reason)
		Sfx.play("breaker" if sim.tripped and not tripped else "error")
	elif sim.powered != powered:
		Sfx.play("power_on" if sim.powered else "power_off", 0.0)
		if sim.powered:
			hud.toast("It boots! %.1f TF of compute, %d GB of memory." % [sim.rig.total("tf"), int(sim.rig.total("ram"))], true)
	elif sim.rack.online() != online:
		Sfx.play("power_on" if sim.rack.online() > online else "power_off", 0.0)
		if sim.rack.online() > online:
			hud.toast("Server online. Now earning $%d/min." % int(sim.earning()), true)
	elif sim.tripped != tripped:
		Sfx.play("breaker")
		hud.toast("Power is back.", true)
	elif sim.door_open != door:
		Sfx.play("door")
	elif sim.held != held:
		Sfx.play("pickup" if sim.inventory.size() < stored else "shelve" if sim.inventory.size() > stored else "remove" if sim.held != "" else "click")
	elif sim.plugged != plugged and not sim.plugged:
		Sfx.play("plug")


func _set_focus(spot: Hotspot) -> void:
	var node: Node3D = spot.visual.call() if spot != null and spot.visual.is_valid() else null
	if is_instance_valid(_focus):
		_focus.hovered = false
	if spot != null:
		spot.hovered = true
	_focus = spot
	if node == _focus_node and is_instance_valid(node):
		return
	if is_instance_valid(_focus_node):
		Build3D.highlight(_focus_node, false)
	_focus_node = node
	if node != null:
		Build3D.highlight(node, true)


func save() -> void:
	_autosave = AUTOSAVE_SECONDS
	if sim.demo:
		return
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
			# Real size, turned to show the fans or label, centred on the hand.
			var box := Build3D.bounds(node)
			node.basis = Basis.from_euler(Vector3(0.45, 0.6, 0.0))
			node.position = -(node.basis * box.get_center())
			if PartDB.category(sim.held) == "node":
				# Too big to hold up: carried level, below the line of sight.
				node.basis = Basis(Vector3.UP, 0.0)
				node.position = Vector3(-0.26, -0.42, 0.1)
			node.scale = Vector3.ONE * 0.6
			node.create_tween().tween_property(node, "scale", Vector3.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _capture() -> void:
	player.enabled = true
	if not player.free_look:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		_lock_wait = LOCK_SECONDS


func _playing() -> bool:
	return Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or player.free_look


## Embedded pages may refuse to capture the mouse. The game then plays with the visible cursor.
func _check_lock(delta: float) -> void:
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_was_locked = true
		_lock_wait = 0.0
	elif _lock_wait > 0.0:
		_lock_wait -= delta
		# A browser that granted it before is only making the player wait after Esc.
		if _lock_wait <= 0.0 and not _was_locked and player.enabled and OS.has_feature("web"):
			player.free_look = true
			hud.toast("Point and click to use things. Drag, or go to the screen edge, to look around.", true)


func _open_terminal() -> void:
	player.enabled = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.set_overlay_hidden(true)
	terminal.open()


func _on_terminal_closed() -> void:
	hud.set_overlay_hidden(false)
	if sim.demo and not _card_shown and int(sim.best.get("autocomplete", 0)) > 0:
		_card_shown = true
		card.visible = true
		Sfx.play("done", 0.0)
		return
	_capture()
	save()


func _new_game() -> void:
	_start(GameSim.new_demo() if Edition.is_demo() else GameSim.new())
	pause.close()
	save()


func _register_keys() -> void:
	for action: String in KEYS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
			var event := InputEventKey.new()
			event.physical_keycode = KEYS[action]
			InputMap.action_add_event(action, event)
	for entry: Array in [["zoom_in", MOUSE_BUTTON_WHEEL_UP], ["zoom_out", MOUSE_BUTTON_WHEEL_DOWN]]:
		if not InputMap.has_action(entry[0]):
			InputMap.add_action(entry[0])
			var wheel := InputEventMouseButton.new()
			wheel.button_index = entry[1]
			InputMap.action_add_event(entry[0], wheel)
