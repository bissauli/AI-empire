extends Node3D
## Wires the simulation to the garage, player and UI.

const AUTOSAVE_SECONDS := 20.0
const LOCK_SECONDS := 0.7 ## How long a browser gets to grant the mouse capture.
const CLICK_PIXELS := 8.0 ## In free look, moving further than this is a drag, not a click.
const KEYS := {
	"blubi": KEY_E, "quiet": KEY_B, "scold": KEY_R, "tasks": KEY_T, "debug": KEY_F2, "move_forward": KEY_W, "move_back": KEY_S, "move_left": KEY_A, "move_right": KEY_D, "sprint": KEY_SHIFT,
}

var save_path := "user://save.json"
var sim: GameSim
var garage: Garage
var player := Player.new()
var hud := Hud.new()
var terminal: Terminal
var pause := PauseMenu.new()
var orders := Orders.new()
var notebook := Notebook.new()
var panel := PanelSheet.new() ## Of the breakers and the cooling.
var debug: DebugMenu ## Only in debug builds.
var quality := Quality.new()
var chatter := Chatter.new()
var sitting := Sitting.new()
var interview := Interview.new()
var card := MovingCard.new() ## Over everything while one drives to the new home.
var blubi: Blubi
var _focus: Hotspot
var _focus_node: Node3D
var _autosave := AUTOSAVE_SECONDS
const CAN_REST := Vector3(0.1, -0.17, -0.02)
const CAN_TILT := Vector3(-0.35, -PI * 0.5, 0.35)
const CAN_AIM := Vector3(-0.04, -0.15, -0.09)
var _spraying := false
var _can: Node3D ## The duster in the hand.
var _held_shown := ""
var _dirty := false
var _landing := {} ## Where what is in the hands would be put down.
var _quiet := false
var _task := ""
var _lock_wait := 0.0
var _was_locked := false


func _ready() -> void:
	_register_keys()
	add_child(player)
	add_child(hud)
	add_child(orders)
	add_child(notebook)
	notebook.closed.connect(_capture)
	var above := CanvasLayer.new()
	above.layer = notebook.layer
	add_child(above)
	above.add_child(panel)
	panel.closed.connect(_capture)
	notebook.claimed.connect(func(id: String) -> void:
		act(sim.claim_task.bind(id))
		Sfx.play("success"))
	if Cheats.available():
		debug = DebugMenu.new()
		add_child(debug)
		debug.closed.connect(_capture)
		debug.picked.connect(func(id: String) -> void: act(Cheats.run.bind(id, sim)))
	add_child(pause)
	add_child(quality)
	add_child(Sfx.new())
	add_child(chatter)
	add_child(sitting)
	add_child(interview)
	add_child(card)
	card.over.connect(_capture)
	interview.closed.connect(func() -> void:
		hud.set_overlay_hidden(false)
		_capture()
		save())
	interview.failed.connect(func(reason: String) -> void:
		hud.toast(reason)
		Sfx.play("error"))
	interview.said.connect(chatter.say)
	sitting.arrived.connect(func() -> void: terminal.open())
	sitting.left.connect(_on_stood_up)
	pause.language_changed.connect(_set_language)
	pause.quiet_changed.connect(func(quiet: bool) -> void:
		if quiet != sim.mascot.quiet:
			_toggle_quiet())
	orders.picked.connect(_order)
	orders.closed.connect(_capture)
	pause.resumed.connect(_capture)
	pause.new_game_requested.connect(_new_game)
	pause.sensitivity_changed.connect(func(value: float) -> void: player.sensitivity = value)
	pause.zoom_changed.connect(func(value: float) -> void: player.zoom_speed = value)
	pause.volume_changed.connect(func(value: float) -> void: Sfx.volume = value)
	pause.quality_changed.connect(quality.choose)
	var data: Variant = SaveStore.read(save_path)
	var loaded := GameSim.from_dict(data)
	# English until the player picks another one. The old key "language" was copied from the system, so it is not read.
	Lang.use(str(data.get("chosen_language", "en")) if data is Dictionary else "en")
	if loaded != null:
		player.sensitivity = clampf(float(data.get("sensitivity", 1.0)), 0.2, 3.0)
	var options: Dictionary = data if loaded != null else {}
	player.zoom_speed = clampf(float(options.get("zoom_speed", 1.0)), 0.4, 2.5)
	Sfx.volume = clampf(float(options.get("volume", 1.0)), 0.0, 1.0)
	pause.zoom.set_value_no_signal(player.zoom_speed)
	pause.volume.set_value_no_signal(Sfx.volume)
	pause.set_quality(int(options.get("quality", -1)))
	quality.choose(pause.quality)
	_start(loaded if loaded != null else GameSim.new())
	Build3D.warm_up(garage, player.camera, sim.inventory)
	if loaded == null and FileAccess.file_exists(save_path):
		# Keep the unreadable file for recovery instead of overwriting it.
		DirAccess.rename_absolute(save_path, save_path + ".bad")
		hud.toast(Lang.t("The save could not be read. It was kept as save.json.bad."))
	pause.slider.set_value_no_signal(player.sensitivity)


func _start(p_sim: GameSim) -> void:
	sitting.reset()
	interview.reset()
	for node: Node in [garage, terminal, blubi]:
		if node != null:
			remove_child(node)
			node.queue_free()
	sim = p_sim
	sim.delivery.enabled = true
	sim.delivery.boxed = true
	sim.moving.enabled = true
	sim.market.enabled = true
	sim.events.enabled = true
	_focus = null
	_focus_node = null
	garage = Garage.new()
	add_child(garage)
	garage.setup(sim)
	garage.toys.load_drawing(save_path.get_basename() + "_board.png")
	garage.toys.said.connect(func(text: String) -> void: hud.toast(text))
	_build_moving()
	terminal = Terminal.new()
	add_child(terminal)
	terminal.setup(sim)
	terminal.closed.connect(sitting.stand)
	terminal.failed.connect(func(reason: String) -> void:
		hud.toast(reason)
		Sfx.play("error"))
	garage.terminal_requested.connect(_open_terminal)
	garage.panel_asked.connect(func() -> void: _open_menu.call_deferred(panel))
	garage.crew.interviewed.connect(_open_interview)
	blubi = Blubi.new()
	add_child(blubi)
	blubi.setup(garage, player)
	chatter.setup(sim, garage, blubi)
	blubi.called.connect(_open_orders)
	sim.happened.connect(_on_happened)
	sim.changed.connect(func() -> void: _dirty = true)
	_arrive()
	_quiet = sim.mascot.quiet
	_task = sim.mascot.task
	_refresh()


func _build_moving() -> void:
	var view := MovingView.new()
	garage.moving = view
	garage.add_child(view)
	view.setup(garage)
	view.boarding.connect(_board)


## The player gets in the truck: the rest happens behind the card.
func _board() -> void:
	if card.busy():
		return
	player.enabled = false
	player.velocity = Vector3.ZERO
	card.play(_place_name(sim.moving.from), _place_name(sim.moving.to), func() -> void:
		var reason := sim.moving.board(sim)
		if reason != "":
			hud.toast(reason))


func _place_name(id: String) -> String:
	return Lang.t(str(Places.LIST[id].name))


## The player appears inside, where a game starts.
func _arrive() -> void:
	player.position = Vector3(0, 0.02, -0.4)
	player.rotation = Vector3.ZERO
	player.camera.rotation = Vector3(-0.45, 0, 0)
	player.velocity = Vector3.ZERO
	_held_shown = ""
	for child in player.hand.get_children():
		child.queue_free()


## Moving day: the same game, with the room, the town and whoever is in them set up around the new address.
func _move_house() -> void:
	if terminal.visible:
		terminal.close()
	sitting.reset()
	interview.reset()
	_set_focus(null)
	for node: Node in [garage, blubi]:
		remove_child(node)
		node.queue_free()
	garage = Garage.new()
	add_child(garage)
	garage.setup(sim)
	garage.toys.load_drawing(save_path.get_basename() + "_board.png")
	garage.toys.said.connect(func(text: String) -> void: hud.toast(text))
	_build_moving()
	garage.terminal_requested.connect(_open_terminal)
	garage.panel_asked.connect(func() -> void: _open_menu.call_deferred(panel))
	garage.crew.interviewed.connect(_open_interview)
	blubi = Blubi.new()
	add_child(blubi)
	blubi.setup(garage, player)
	chatter.setup(sim, garage, blubi)
	blubi.called.connect(_open_orders)
	terminal.rebuild()
	_arrive()
	if sim.moving.busy(): # Out of the truck, in front of the open door.
		player.position = Vector3(-0.95, 0.02, 4.45)
		player.camera.rotation = Vector3(-0.05, 0, 0)
		garage._move_door(1.0)
	_refresh()
	hud.set_overlay_hidden(false)
	if card.busy():
		player.enabled = false
	else:
		_capture()
	if not sim.moving.busy():
		hud.toast(Lang.t("Moved in: %s. Plug your machines back in.", [_place_name(sim.home)]), true)
	save()


func _process(delta: float) -> void:
	if pause.visible:
		return
	if not card.busy():
		sim.tick(delta)
	_check_lock(delta)
	chatter.update(delta, _playing() or _at_computer() or _menu() != null, _at_computer())
	if _dirty:
		_refresh()
	var spot := player.aimed() if player.enabled else null
	var prompt: String = spot.describe.call() if spot != null else ""
	_spray(delta)
	player.haste = Toys.BOOST if garage.toys.awake > 0.0 else 1.0
	_set_focus(spot if prompt != "" else null)
	var title: String = spot.title.call() if prompt != "" and spot.title.is_valid() else ""
	_landing = garage.loose.aim(player)
	if prompt != "":
		garage.loose.hide_ghost()
	elif not _landing.is_empty():
		prompt = Lang.t("Put it down  ·  R: turn")
	if prompt == "" and sim.tool == "duster" and garage.dust.aimed(player.camera.global_position, player.camera.project_ray_normal(player.aim_point())):
		prompt = Lang.t("Hold to blow the dust")
	if _spraying:
		prompt = ""
	var held := _playing() and not pause.visible and not terminal.visible
	var toy := garage.toys.hold(player, held and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT), held and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT), delta)
	if garage.toys.claims(player):
		prompt = toy
		title = ""
	hud.update(sim, prompt, _playing() or _at_computer() or _menu() != null, player.aim_point(), title)
	hud.point_at(player.camera, garage.marker.target, player.enabled)
	_autosave -= delta
	if _autosave <= 0.0:
		save()


func _unhandled_input(event: InputEvent) -> void:
	if card.busy():
		return
	if event.is_action_pressed("ui_cancel"):
		if terminal.visible:
			terminal.close()
		elif sitting.busy():
			sitting.stand()
		elif _menu() != null:
			_menu().call("close")
		elif pause.visible:
			pause.close()
		else:
			player.enabled = false
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			pause.open()
			save()
		get_viewport().set_input_as_handled()
		return
	if interview.visible:
		if interview.moving() and event is InputEventMouseButton and event.pressed:
			interview.skip()
		return
	if event.is_action_pressed("debug") and debug != null and not pause.visible and not _at_computer():
		if debug.visible:
			debug.close()
		else:
			_open_menu(debug)
		return
	if event.is_action_pressed("tasks") and not pause.visible and not _at_computer():
		if notebook.visible:
			notebook.close()
		else:
			_open_menu(notebook)
		return
	if sitting.busy() and not terminal.visible:
		if event is InputEventMouseButton and event.pressed:
			sitting.skip()
		return
	if notebook.visible or panel.visible or (debug != null and debug.visible):
		return
	if orders.visible:
		if orders.press(event):
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("blubi"):
			orders.close()
		return
	if event.is_action_pressed("blubi") and not pause.visible and not _at_computer():
		_open_orders()
		return
	if event.is_action_pressed("quiet") and not pause.visible and not _at_computer():
		_toggle_quiet()
	if event.is_action_pressed("scold") and not pause.visible and not _at_computer() and _playing():
		if sim.tool != "":
			act(sim.stow_tool)
		elif sim.hands_full():
			garage.loose.turn = wrapf(garage.loose.turn + PI * 0.25, 0.0, TAU)
		else:
			use_other()
	if pause.visible or terminal.visible or not event is InputEventMouseButton:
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
	elif garage.toys.claims(player):
		return # Held down, not clicked: `Toys.hold` has it.
	elif event.button_index == MOUSE_BUTTON_LEFT:
		use_aimed()
	elif event.button_index == MOUSE_BUTTON_RIGHT and sim.tool != "":
		throw_tool()
	elif event.button_index == MOUSE_BUTTON_RIGHT and sim.held != "":
		act(sim.shelve)
	elif event.button_index == MOUSE_BUTTON_RIGHT:
		use_other()


## The second thing that can be done with what is aimed at, such as scolding one of the crew.
func use_other() -> void:
	var spot := player.aimed_now()
	if spot != null and spot.other.is_valid() and spot.describe.call() != "":
		act(spot.other)


func throw_tool() -> void:
	var name := sim.tool
	var from := player.hand.global_position
	var at := garage.loose.landing(player)
	if name.begins_with("mess"):
		var spot := int(name.trim_prefix("mess"))
		if player.aimed_now() == garage.loose.bin_spot: # Aimed at the bin, it goes in.
			at = LooseView.BIN_AT
		for child in player.hand.get_children():
			child.visible = false
		garage.loose.toss_mess(spot, garage.mess_spots[spot].get_parent() as Node3D, from, Vector3(at.x, 0.0, at.z))
		return
	act(sim.drop_tool.bind(at, player.rotation.y))
	_refresh()
	garage.loose.toss(name, from)


## Holding the button with the duster in hand blows where the player looks.
func _spray(delta: float) -> void:
	var on := sim.tool == "duster" and _playing() and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	if on and player.free_look:
		on = player.dragged < CLICK_PIXELS
	var from := player.camera.global_position
	var way := player.camera.project_ray_normal(player.aim_point())
	if on and not _spraying:
		Sfx.play("slide_out", -12.0)
	_spraying = on
	_hold_can(on, from + way * 1.1, delta)
	if on:
		garage.dust.blow(from, way, delta)


## The air cannot be seen: the can leans in, points its straw at the spot and shakes.
func _hold_can(spraying: bool, at: Vector3, delta: float) -> void:
	if _can == null:
		return
	var place := CAN_REST
	var turn := Quaternion.from_euler(CAN_TILT)
	if spraying:
		place = CAN_AIM + Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * 0.0016
		var way := player.hand.to_local(at) - (CAN_AIM + Vector3(0, 0.12, 0))
		turn = Basis.looking_at(way, Vector3.UP, true).get_rotation_quaternion()
	var ease := 1.0 - exp(-16.0 * delta)
	_can.position = _can.position.lerp(place, ease)
	_can.quaternion = _can.quaternion.slerp(turn, ease)


func use_aimed() -> void:
	var spot := player.aimed_now()
	var prompt: String = spot.describe.call() if spot != null else ""
	if prompt.begins_with("!"):
		act(func() -> String: return prompt.trim_prefix("!"))
	elif prompt != "":
		act(spot.use)
	else:
		put_down()


## Leaves what is in the hands on the surface that is aimed at.
func put_down() -> void:
	_landing = garage.loose.aim(player)
	if not _landing.is_empty():
		act(sim.put_down.bind(_landing.pos, _landing.yaw, _landing.height))


## Runs a GameSim action and answers it with sound and, when it matters, a message.
func act(action: Callable) -> void:
	var held := sim.held
	var powered := sim.powered
	var plugged := sim.plugged
	var tripped := sim.tripped
	var door := sim.door_open
	var online := sim.rack.online()
	var stored := sim.inventory.size()
	var hired := sim.crew.hired.size()
	var cleaned := sim.upkeep.cleaned
	var serviced := sim.upkeep.serviced
	var reconnected := sim.upkeep.reconnected
	var lying := sim.loose.items.size()
	var carried := sim.loose.carried.is_empty()
	var boxes := str(sim.loose.items)
	var reason: String = action.call()
	if reason != "":
		hud.toast(reason)
		Sfx.play("breaker" if sim.tripped and not tripped else "error")
	elif sim.powered != powered:
		Sfx.play("power_on" if sim.powered else "power_off", 0.0)
		if sim.powered:
			hud.toast(Lang.t("It boots! %.1f TF of compute, %d GB of memory.", [sim.rig.total("tf"), int(sim.rig.total("ram"))]), true)
	elif sim.rack.online() != online:
		Sfx.play("power_on" if sim.rack.online() > online else "power_off", 0.0)
		if sim.rack.online() > online:
			hud.toast(Lang.t("Server online. Now earning $%d/min.", [int(sim.earning())]), true)
	elif sim.tripped != tripped:
		Sfx.play("breaker")
		hud.toast(Lang.t("Power is back."), true)
	elif sim.door_open != door:
		Sfx.play("door")
	elif sim.loose.items.size() != lying or sim.loose.carried.is_empty() != carried or str(sim.loose.items) != boxes:
		Sfx.play("shelve" if sim.loose.items.size() > lying or (sim.loose.carried.is_empty() and not carried) else "pickup" if sim.held != held or not sim.loose.carried.is_empty() else "remove")
	elif sim.held != held:
		Sfx.play("pickup" if sim.inventory.size() < stored else "shelve" if sim.inventory.size() > stored else "remove" if sim.held != "" else "click")
	elif sim.plugged != plugged and not sim.plugged:
		Sfx.play("plug")
	elif sim.crew.hired.size() != hired:
		Sfx.play("hire", -3.0)
	elif sim.upkeep.cleaned != cleaned:
		Sfx.play("wipe", -12.0)
	elif sim.upkeep.serviced != serviced or sim.upkeep.reconnected != reconnected:
		Sfx.play("success")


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
	if not SaveStore.write(save_path, sim, _options()):
		hud.toast(Lang.t("Could not save the game."))


func _options() -> Dictionary:
	return {"sensitivity": player.sensitivity, "zoom_speed": player.zoom_speed, "volume": Sfx.volume, "quality": pause.quality, "chosen_language": Lang.code}


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and sim != null:
		save()


func _refresh() -> void:
	_dirty = false
	garage.refresh()
	terminal.refresh()
	blubi.refresh()
	pause.quiet.set_pressed_no_signal(sim.mascot.quiet)
	orders.refresh()
	notebook.refresh()
	if _quiet != sim.mascot.quiet or _task != sim.mascot.task:
		var woke := _quiet
		_quiet = sim.mascot.quiet
		_task = sim.mascot.task
		chatter.orders_changed(woke)
	var shown := "tool " + sim.tool if sim.tool != "" else sim.held + "+" + sim.extra if sim.loose.carried.is_empty() else "carried %s" % [sim.loose.carried]
	if _held_shown != shown:
		_held_shown = shown
		for child in player.hand.get_children():
			child.queue_free()
		_can = null
		if sim.tool == "duster":
			var can := Garage.dressed(player.hand, "air_duster")
			can.position = CAN_REST
			can.quaternion = Quaternion.from_euler(CAN_TILT)
			_can = can
		elif sim.tool == "paste":
			var tube := Garage.dressed(player.hand, "thermal_paste")
			tube.position = Vector3(0.0, -0.1, -0.05)
			tube.rotation = Vector3(0.5, PI * 0.6, 0.0)
		elif sim.tool.begins_with("mess"):
			var thing := Garage.dressed(player.hand, "mess_" + Garage.MESS[int(sim.tool.trim_prefix("mess"))])
			thing.position = Vector3(0.0, -0.12, -0.05)
		elif sim.held != "":
			var node := Build3D.sharpen(Build3D.part(player.hand, sim.held))
			# As big as on the bench unless it would fill the view, turned to show the fans or label, centred on the hand.
			var box := Build3D.bounds(node)
			var by := Build3D.grown(sim.held, box.get_longest_axis_size(), 0.34) if PartDB.category(sim.held) != "case" else 1.0
			node.basis = Basis.from_euler(Vector3(0.45, 0.6, 0.0))
			node.position = -(node.basis * box.get_center()) * by
			if PartDB.category(sim.held) == "node":
				# Too big to hold up: carried level, below the line of sight.
				node.basis = Basis(Vector3.UP, 0.0)
				node.position = Vector3(-0.26, -0.42, 0.1)
			elif PartDB.category(sim.held) == "case":
				node.basis = Basis(Vector3.UP, 0.9)
				node.position = Vector3(-0.1, -0.52, -0.25)
			if sim.extra != "":
				# The second stick shows just behind the first.
				var second := Build3D.sharpen(Build3D.part(player.hand, sim.extra))
				second.basis = node.basis.scaled(Vector3.ONE * by)
				second.position = node.position + Vector3(-0.05, 0.03, -0.04)
			node.scale = Vector3.ONE * by * 0.6
			node.create_tween().tween_property(node, "scale", Vector3.ONE * by, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		elif not sim.loose.carried.is_empty():
			garage.loose.show_carried(player.hand)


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
			hud.toast(Lang.t("Point and click to use things. Drag, or go to the screen edge, to look around."), true)


func _toggle_quiet() -> void:
	sim.set_quiet(not sim.mascot.quiet)


func _open_orders() -> void:
	_open_menu(orders)


## The menu over the garage, if there is one: Blubi's, the tasks or the shortcuts.
func _menu() -> Node:
	for menu: Node in [orders, notebook, panel, debug, interview]:
		if menu != null and menu.get("visible"):
			return menu
	return null


func _open_menu(menu: Node) -> void:
	for other: Node in [orders, notebook, panel, debug]:
		if other != null and other != menu:
			other.set("visible", false)
	player.enabled = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	menu.call("open", sim)


func _open_interview(_role: String) -> void:
	player.enabled = false
	player.velocity = Vector3.ZERO
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.set_overlay_hidden(true)
	interview.open(sim, garage, player)


func _order(choice: String) -> void:
	match choice:
		"ask": blubi.asked.emit()
		"rest": act(sim.set_quiet.bind(true))
		_: act(sim.set_task.bind(choice))


func _set_language(code: String) -> void:
	Lang.use(code)
	terminal.rebuild()
	_refresh()
	save()


## News that the player should hear even with their back turned.
func _on_happened(kind: String, data: Dictionary) -> void:
	match kind:
		"outage": Sfx.play("error", -4.0)
		"overheated":
			Sfx.play("power_off", 0.0)
			hud.toast(Lang.t("It overheated and shut down."))
		"stage": Sfx.play("done", -3.0)
		# Later, not now: whatever asked for the move is still running.
		"moved":
			if sim.moving.busy() and not card.busy(): # They were asked to hurry.
				card.play(_place_name(sim.moving.from), _place_name(sim.moving.to), Callable(), true)
			_move_house.call_deferred()
		"moving":
			match data.stage:
				"coming": hud.toast(Lang.t("Hiyori is on her way with the truck."), true)
				"loading":
					Sfx.play("done", -3.0)
					hud.toast(Lang.t("The truck is here. Carry the boxes to it."), true)
				"ready":
					Sfx.play("success", -4.0)
					hud.toast(Lang.t("Everything is in the truck. Get in."), true)
		"settled":
			if sim.moving.enabled:
				Sfx.play("success", -2.0)
				hud.toast(Lang.t("Everything is in its place.") if sim.plugged or sim.rig.part_in("psu") == "" else Lang.t("Everything is in its place. Plug the computer in."), true)
				_autosave = minf(_autosave, 1.0)
		"strain": hud.toast(Lang.t("The %s circuit is almost at its limit.", [Lang.t(Power.NAMES[data.circuit])]))
		"circuit":
			Sfx.play("breaker")
			hud.toast(Lang.t("The %s circuit is out: reset it at the panel.", [Lang.t(Power.NAMES[data.circuit])]))
		"generator":
			Sfx.play("power_on")
			hud.toast(Lang.t("The generator started: everything is back on."), true)
		"ordered": hud.toast(Lang.t("Ordered. The courier is on the way."), true)
		"delivery":
			Sfx.play("done", -3.0)
			hud.toast(Lang.t("The courier is at the door. Sign for your delivery."), true)
		"task":
			Sfx.play("success", -2.0)
			hud.toast(Lang.t("Task done: %s. Press T to collect $%d.", [Lang.t(Tasks.find(data.id).text), int(Tasks.find(data.id).prize)]), true)
		"unlocked", "back": Sfx.play("success", -4.0)
		"visit":
			Sfx.play("door", -10.0)
			hud.toast(Lang.t("%s is here for her interview. Sit down with her.", [Crew.ROLES[data.role].name]), true)
		"mail": Sfx.play("click", -4.0)
		"notice":
			Sfx.play("error", -8.0)
			hud.toast(Lang.t(Events.LIST[data.id].notice))
		"event":
			Sfx.play("power_off" if data.id == "blackout" else "done", -3.0)
			hud.toast(Lang.t(Events.LIST[data.id].title))
		"bounty_late":
			Sfx.play("error", -4.0)
			hud.toast(Lang.t("Too late: %s. The client gave up and fined you.", [Lang.t(Bounties.clients()[data.id].contract)]))
		"broke_part":
			Sfx.play("breaker")
			hud.toast(Lang.t("%s died. It is in the dead parts, under More.", [PartDB.display_name(data.id)]))
		"tested": hud.toast(Lang.t("The used %s works.", [PartDB.display_name(data.id)]), true)
		"lab":
			Sfx.play("done", -3.0)
			hud.toast(Lang.t("Exam passed. You earn $%d.", [int(data.pay)]), true)
		"bounty_done":
			Sfx.play("done", -3.0)
			hud.toast(Lang.t("Job done: %s. Collect $%d in Mail.", [Lang.t(Bounties.clients()[data.id].contract), int(data.pay)]), true)
		"prank":
			if data.idea == "door":
				Sfx.play("door", -10.0)


func _open_terminal() -> void:
	player.enabled = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.set_overlay_hidden(true)
	sitting.sit(player, garage)


## The player is on the way to the computer, at it or on the way back.
func _at_computer() -> bool:
	return terminal.visible or sitting.busy()


func _on_stood_up() -> void:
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
	for entry: Array in [["zoom_in", MOUSE_BUTTON_WHEEL_UP], ["zoom_out", MOUSE_BUTTON_WHEEL_DOWN]]:
		if not InputMap.has_action(entry[0]):
			InputMap.add_action(entry[0])
			var wheel := InputEventMouseButton.new()
			wheel.button_index = entry[1]
			InputMap.action_add_event(entry[0], wheel)
