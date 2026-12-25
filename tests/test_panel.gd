extends "res://tests/scene_suite.gd"
## The sheet of the breaker box: its real buttons over a small place and a hall, what it says of each state, and that
## everything fits in 1280x720 in both languages.

const SCREEN := Vector2(1280, 720)

var sim: GameSim
var sheet: PanelSheet
var answers: Array[String] = []


func run_in_tree(p_tree: SceneTree) -> int:
	tree = p_tree
	var code := Lang.code
	Lang.use("en")
	tree.root.size = Vector2i(SCREEN)
	await _small()
	await _hall()
	await _blackout()
	await _closing()
	Lang.use(code)
	return failures


func _open(p_sim: GameSim) -> void:
	sim = p_sim
	answers.clear()
	var layer := CanvasLayer.new()
	tree.root.add_child(layer)
	sheet = PanelSheet.new(sim)
	sheet.acted.connect(func(message: String) -> void: answers.append(message))
	layer.add_child(sheet)
	sheet.open()
	await _frames(3)


func _shut() -> void:
	sheet.get_parent().queue_free()
	await _frames(2)


## Clicks where the button is on the screen, so one covered or outside does not count.
func _press(key: String, label: String) -> void:
	var button: Button = sheet.buttons[key]
	check(button.is_visible_in_tree() and not button.disabled, label + ": its button can be pressed")
	var count := answers.size()
	for down: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.position = button.get_global_rect().get_center()
		click.global_position = click.position
		tree.root.push_input(click, true)
	check(answers.size() == count + 1, label + ": the click reaches it")
	await _frames(2)


func _said(label: Label, text: String, args: Array = []) -> bool:
	return label.is_visible_in_tree() and label.text == Lang.t(text, args)


## Every text and button is inside the sheet, the sheet inside the screen, and nothing lies over something else.
func _fits(where: String) -> void:
	for code: String in ["en", "es"]:
		Lang.use(code)
		sheet.refresh()
		await _frames(3)
		var frame := sheet.folder.get_global_rect()
		check(Rect2(Vector2.ZERO, SCREEN).encloses(frame), "%s, %s: the sheet is inside the screen: %s" % [where, code, frame])
		var pieces: Array[Control] = []
		_collect(sheet.folder, pieces)
		for i in pieces.size():
			var rect := pieces[i].get_global_rect()
			check(frame.encloses(rect), "%s, %s: \"%s\" is inside the sheet" % [where, code, pieces[i].get("text")])
			var need := pieces[i].get_combined_minimum_size()
			check(rect.size.x >= need.x - 0.5 and rect.size.y >= need.y - 0.5, "%s, %s: \"%s\" is not cut" % [where, code, pieces[i].get("text")])
			for k in range(i + 1, pieces.size()):
				var both := rect.intersection(pieces[k].get_global_rect())
				check(both.size.x < 1.0 or both.size.y < 1.0, "%s, %s: \"%s\" and \"%s\" overlap" % [where, code, pieces[i].get("text"), pieces[k].get("text")])
	Lang.use("en")
	sheet.refresh()
	await _frames(2)


func _collect(node: Node, into: Array[Control]) -> void:
	for child in node.get_children():
		if child is Control and child.is_visible_in_tree():
			if (child is Label and child.text != "") or child is Button or child is PanelSheet.Meter or child is Cutout:
				into.append(child)
			_collect(child, into)


func _small() -> void:
	var fresh := GameSim.new()
	fresh.money = 0.0
	await _open(fresh)
	var room: Dictionary = sheet.rows.room
	var cooling: Dictionary = sheet.rows.cooling
	check(room.box.visible and cooling.box.visible and not sheet.rows.row_a.box.visible, "a small place has two circuits")
	check(_said(room.state, "fine") and _said(cooling.state, "not installed"), "it starts with the room fine and no line for the cooling")
	check(sheet.buttons["expand:cooling"].disabled and _said(cooling.why, "you need $%s more", ["400"]), "without money it says how much is missing")
	await _fits("bare garage")
	sim.money = 5000.0
	sim.box_fans = 2
	sim.cooling_unit = true
	sheet.refresh()
	check(room.hangs.text.contains("2 fans") and room.hangs.text.contains("1 cooling unit"), "without a line the fans hang from the room")
	sim._trip()
	sheet.refresh()
	check(_said(sheet.main.state, "out") and _said(room.state, "out"), "the main breaker of a small place is the room's")
	await _fits("tripped garage")
	sim.box_fans = 0
	sim.cooling_unit = false
	await _press("reset", "the main breaker")
	check(answers.back() == "" and not sim.tripped and not sheet.buttons.reset.visible, "it is reset and the button leaves")
	await _press("expand:cooling", "the line")
	check(sim.power.limit("cooling", sim) == 1500.0 and sim.money == 4600.0 and _said(cooling.state, "fine"), "the cooling gets its line")
	sim.box_fans = 2
	sheet.refresh()
	check(cooling.hangs.text == "2 fans" and not room.hangs.text.contains("fans"), "and the fans move there")
	await _press("expand:cooling", "a bigger line")
	check(sim.power.limit("cooling", sim) == 3000.0 and _said(cooling.why, "As big as it gets"), "its last step")
	await _press("expand:room", "rewiring")
	check(sim.circuit_upgraded and sim.money == 3200.0 and _said(room.why, "As big as it gets"), "the room grows by rewiring: $%.0f" % sim.money)
	sim.temperature = 82.0
	await _fits("garage with a line")
	check(_said(sheet.texts.slow, "the machines run at %d%%", [int(sim.throttle() * 100.0)]), "the heat tells what it costs")
	check(sheet.warmth.tint == Paper.RED, "and the thermometer is red")
	sheet.rows.cooling.bar.tell(0.0, Paper.TEAL)
	sim.cooling_unit = true
	Cheats.run("build", sim)
	sheet._wait = 0.0
	await _frames(3)
	check(sheet.rows.cooling.bar.share > 0.0 and room.hangs.text.contains("the PC, on"), "it refreshes by itself")
	await _shut()


func _hall() -> void:
	var full := GameSim.new()
	full.money = 100000.0
	Cheats.run("build", full)
	check(Cheats.run("hall", full) == "", "the hall is filled")
	await _open(full)
	check(sheet.rows.values().all(func(it: Dictionary) -> bool: return it.box.visible), "a hall has four circuits")
	check(_said(sheet.rows.row_b.state, "not installed") and _said(sheet.rows.row_a.state, sheet.STATES[sim.power.state("row_a", sim)]), "the second row is not there yet")
	check(sheet.rows.row_a.hangs.text == "6 racks, 24 servers on", "what hangs from the first: " + sheet.rows.row_a.hangs.text)
	await _press("expand:row_b", "the second row")
	check(sim.power.limit("row_b", sim) == 16000.0 and _said(sheet.rows.row_b.state, "fine"), "it is added")
	check(not sheet.buttons.wire.visible and _said(sheet.main.why, "As big as it gets"), "the mains are rewired already")
	sim.wired.clear()
	sheet.refresh()
	var limit := sim.circuit_limit()
	await _press("wire", "rewiring the mains")
	check(sim.circuit_upgraded and sim.circuit_limit() > limit, "the mains grow")

	var before := sim.room_cooling()
	await _press("switch:crac:0", "a cooler's switch")
	check(not sim.fittings.unit("crac", 0, sim.home).on and sim.room_cooling() < before and _said(sheet.cards["crac:0"].state, "switched off"), "it is switched off")
	await _press("switch:crac:0", "and on")
	check(sim.fittings.running("crac", 0, sim), "and on again")
	check(not sheet.buttons["clean:wall_ac:1"].visible, "a clean filter is left alone")
	sim.fittings.unit("wall_ac", 1, sim.home).dirt = 0.8
	sheet.refresh()
	check(_said(sheet.cards["wall_ac:1"].text, "filter %d%% clean", [20]), "a dirty one says how much")
	await _press("clean:wall_ac:1", "the filter")
	check(sim.fittings.unit("wall_ac", 1, sim.home).dirt < 0.01 and not sheet.buttons["clean:wall_ac:1"].visible, "it is cleaned")
	check(sim.buy_fitting("wall_ac") == "", "a new air conditioner")
	sheet.refresh()
	check(_said(sheet.cards["wall_ac:3"].state, "not connected"), "comes unplugged")
	await _press("switch:wall_ac:3", "connecting it")
	check(sim.fittings.unit("wall_ac", 3, sim.home).plugged and sheet.buttons["switch:wall_ac:3"].text == "Switch on", "it is connected, and then it needs its switch")

	# Everything one can own, all dirty: the most that has to fit.
	for id: String in Fittings.LIST:
		sim.fittings.add(id, sim.home, int(Fittings.LIST[id].max))
	sim.box_fans = 2
	sim.cooling_unit = true
	Cheats.run("dirty", sim)
	sim.power.levels.warehouse.cooling = 1
	sim.money = 10.0
	await _fits("full hall")
	sim.fittings.unit("generator", 0, sim.home).plugged = false
	sim.fittings.unit("battery", 1, sim.home).plugged = false
	sim.fittings.unit("wall_ac", 2, sim.home).plugged = false
	sim.fittings.unit("crac", 2, sim.home).on = false
	sim.power.check(sim)
	check("cooling" in sim.power.out, "so much cooling trips its circuit")
	sheet.refresh()
	check(_said(sheet.rows.cooling.state, "out") and _said(sheet.cards["crac:0"].state, "no current"), "and its machines say so")
	check(_said(sheet.rows.cooling.hangs, "Switch something off or make this circuit bigger first."), "it says what to do")
	await _fits("cooling out")
	await _press("reset:cooling", "too early a reset")
	check(answers.back() != "" and sheet._note_box.visible and sheet._note.text == answers.back(), "a refusal is shown over the sheet")
	for i in 3:
		if sim.fittings.unit("crac", i, sim.home).on:
			await _press("switch:crac:%d" % i, "a cooler less")
	await _press("reset:cooling", "the cooling's breaker")
	check(not "cooling" in sim.power.out and answers.back() == "", "with less on it, it comes back")
	await _press("plug:battery", "the second bank")
	await _press("plug:generator", "the generator")
	check(sim.fittings.plugged("battery", sim) == 2 and sim.fittings.plugged("generator", sim) == 1, "both are connected")
	check(not sheet.buttons["plug:battery"].visible and not sheet.buttons["plug:generator"].visible, "and nothing is left to connect")
	sim.tripped = true
	sheet.refresh()
	check(_said(sheet.rows.row_a.hangs, "It waits for the main breaker.") and not sheet.buttons["reset:row_a"].visible, "a circuit behind the main breaker waits for it")
	await _fits("main breaker out")
	sim.tripped = false
	# At 90% it is told.
	sim.power.levels.warehouse.cooling = 2
	for i in 4:
		sim.fittings.unit("crac", i, sim.home).on = true
	for i in 6:
		sim.fittings.unit("wall_ac", i, sim.home).merge({"plugged": true, "on": true}, true)
	sim.power.levels.warehouse.cooling = 1
	while sim.power.load("cooling", sim) > sim.power.limit("cooling", sim):
		sim.fittings.unit(sim.fittings.find(sim, func(id: String, _i: int, it: Dictionary) -> bool: return id == "wall_ac" and it.on)[0], sim.fittings.find(sim, func(id: String, _i: int, it: Dictionary) -> bool: return id == "wall_ac" and it.on)[1], sim.home).on = false
	sheet.refresh()
	check(_said(sheet.rows.cooling.state, "at its limit") and sheet.rows.cooling.bar.tint == Paper.ORANGE, "near the limit it is orange: %.0f W" % sim.power.load("cooling", sim))
	await _shut()


func _blackout() -> void:
	var dark := GameSim.new()
	Cheats.run("hall", dark)
	await _open(dark)
	check(sheet.texts.off.text.contains("the cooling") and not sheet.texts.off.text.contains("server"), "with batteries only the cooling would go off: " + sheet.texts.off.text)
	check(_said(sheet.texts.battery, "Batteries: %d racks, %d seconds", [8, 90]), "what the batteries hold")
	Cheats.run("blackout", sim)
	sim.tick(0.1)
	check(sim.events.happening("blackout"), "the street goes dark")
	for i in 60:
		sim.tick(0.5)
	sheet.refresh()
	check(_said(sheet.main.state, "no current") and _said(sheet.rows.cooling.state, "no current") and not _said(sheet.rows.row_a.state, "no current"), "the first row goes on with the batteries")
	check(sheet.charge.share < 0.7 and sheet.texts.street.text.contains("the street is dark"), "and they run down: %.2f" % sheet.charge.share)
	await _fits("blackout")
	sim.fittings.add("generator", sim.home)
	sim.fittings._started = 3.0
	sheet.refresh()
	check(_said(sheet.texts.generator, "Generator: starting, %d s", [5]), "the generator counts down")
	sim.fittings._started = Fittings.GENERATOR_STARTS
	sheet.refresh()
	check(_said(sheet.texts.generator, "Generator: running") and _said(sheet.main.state, "fine"), "and then there is current")
	await _shut()


## The X, Esc and a click outside; a button keeps its focus and its node through the refreshes.
func _closing() -> void:
	await _open(GameSim.new())
	var closed := [0]
	sheet.closed.connect(func() -> void: closed[0] += 1)
	sim.money = 1000.0
	sheet.refresh()
	var button: Button = sheet.buttons["expand:cooling"]
	button.grab_focus()
	sheet.refresh()
	await _frames(30)
	check(button.has_focus() and sheet.buttons["expand:cooling"] == button, "a button keeps the focus while the sheet refreshes")
	sheet.buttons.close.pressed.emit()
	check(not sheet.visible and closed[0] == 1, "the X closes it")
	sheet.open()
	var esc := InputEventAction.new()
	esc.action = "ui_cancel"
	esc.pressed = true
	tree.root.push_input(esc)
	check(not sheet.visible and closed[0] == 2, "Esc closes it")
	sheet.open()
	await _frames(1)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = Vector2(5, 5)
	click.global_position = click.position
	tree.root.push_input(click, true)
	check(not sheet.visible and closed[0] == 3, "and a click outside")
	await _shut()
