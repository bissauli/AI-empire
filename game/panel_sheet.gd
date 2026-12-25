class_name PanelSheet
extends Control
## The sheet of the breaker box: the circuits, the cooling and what a blackout would do, on one screen.
## Its nodes are made once and only their texts change, so a button can be held while the numbers move.
## The opener adds it to its CanvasLayer and calls open(); Esc, the X and a click outside close it.

signal closed
signal acted(message: String) ## What the sim answered to a button; "" if it went through.

const EVERY := 0.25 ## Seconds between looks at the sim.
const NOTE_SECONDS := 4.0
const DIRTY := 0.25 ## Of the filter, from which cleaning it is offered.
const COLDEST := 20.0 ## The ends of the thermometer.
const HOTTEST := 100.0
const STATES := {"ok": "fine", "strained": "at its limit", "out": "out", "none": "not installed", "dark": "no current"}
const INKS := {"ok": Paper.TEAL, "strained": Paper.ORANGE, "out": Paper.RED, "none": Paper.FADED, "dark": Paper.FADED}

var sim: GameSim
var buttons := {} ## "reset", "wire", "reset:<circuit>", "expand:<circuit>", "switch:<id>:<index>", "clean:<id>:<index>", "plug:<id>"
var rows := {} ## circuit -> {box, name, state, load, bar, hangs, why}
var cards := {} ## "<id>:<index>", "unit" or "fans" -> {box, paper, name, state, text}
var main := {} ## {name, state, load, bar, bill, why}
var texts := {} ## The other labels, by name.
var heat_bar := Meter.new()
var warmth := Meter.new()
var charge := Meter.new()
var folder := PanelContainer.new()
var _title: Cutout
var _cooling: VBoxContainer
var _hall_only: Array[Control] = []
var _small_only: Array[Control] = []
var _note_box := PanelContainer.new()
var _note := Label.new()
var _note_left := 0.0
var _wait := 0.0


## A bar cut out of paper, with a mark across it if `mark` is not negative.
class Meter extends Control:
	var share := 0.0
	var tint := Paper.TEAL
	var mark := -1.0

	func _init(tall: float = 14.0) -> void:
		custom_minimum_size = Vector2(60, tall)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func tell(p_share: float, p_tint: Color) -> void:
		p_share = clampf(p_share, 0.0, 1.0)
		if not is_equal_approx(p_share, share) or p_tint != tint:
			share = p_share
			tint = p_tint
			queue_redraw()

	func _draw() -> void:
		draw_style_box(Paper.bar(Color("cfc2a6")), Rect2(Vector2.ZERO, size))
		if share > 0.0:
			draw_style_box(Paper.bar(tint), Rect2(0, 0, maxf(4.0, size.x * share), size.y))
		if mark >= 0.0:
			draw_rect(Rect2(size.x * mark - 1.5, -4, 3, size.y + 8), Paper.MAROON)


func _init(p_sim: GameSim = null) -> void:
	sim = p_sim
	visible = false
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED # Everything is written in refresh().
	theme = Paper.make_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var back := ColorRect.new()
	back.color = Color(0.09, 0.06, 0.04, 0.55)
	add_child(back)
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			close())
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var casing := Paper.folder(Paper.FOLDER, 0.0)
	casing.pad(16, 10, 14)
	folder.add_theme_stylebox_override("panel", casing)
	folder.custom_minimum_size.x = 1236
	center.add_child(folder)
	var column := _column(folder, 8)
	_build_head(column)
	var sides := _line_up(column, 12)
	var left := _column(sides, 6)
	left.custom_minimum_size.x = 586
	for id: String in ["room", "cooling", "row_a", "row_b"]:
		_build_row(id, left)
	_build_dark(left)
	_build_cooling(sides)
	_build_note()


func open(p_sim: GameSim = null) -> void:
	if p_sim != null:
		sim = p_sim
	visible = true
	_note_left = 0.0
	refresh()


func close() -> void:
	if visible:
		visible = false
		closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


func _process(delta: float) -> void:
	if not visible or sim == null:
		return
	_note_left -= delta
	_note_box.visible = _note_left > 0.0
	_note_box.modulate.a = clampf(_note_left * 3.0, 0.0, 1.0)
	_wait -= delta
	if _wait <= 0.0:
		refresh()


# --- Building ---

func _build_head(parent: Node) -> void:
	var head := _line_up(parent, 16)
	_title = Cutout.make(Lang.t("ELECTRICITY"), 38, false)
	_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_title)
	var strip := PanelContainer.new()
	strip.add_theme_stylebox_override("panel", Paper.strip(Paper.WHITE, 5))
	strip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(strip)
	var across := _line_up(strip, 14)
	var column := _column(across, 0)
	main = _build_gauge(column)
	_button("reset", main.line, Paper.RED, _reset.bind(""))
	main.line.move_child(buttons.reset, 2)
	main.bill = _label(main.line, 19, Paper.MAROON)
	var side := _column(across, 0)
	side.custom_minimum_size.x = 186
	side.size_flags_horizontal = Control.SIZE_SHRINK_END
	side.alignment = BoxContainer.ALIGNMENT_CENTER
	_hall_only.append(side)
	_button("wire", side, Paper.YELLOW, _wire)
	main.why = _reason(side)
	var leave := _button("close", head, Paper.RED, Callable())
	leave.text = "X"
	leave.custom_minimum_size = Vector2(42, 38)
	leave.pressed.connect(close)


## Name, state and watts over a bar.
func _build_gauge(parent: Node) -> Dictionary:
	var it := {"line": _line_up(parent, 10)}
	it.line.custom_minimum_size.y = 28
	it.name = _label(it.line, 24, Paper.INK, Paper.title())
	it.state = _label(it.line, 20, Paper.TEAL)
	var gap := Control.new()
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	it.line.add_child(gap)
	var across := _line_up(parent, 10)
	it.bar = Meter.new()
	across.add_child(it.bar)
	it.load = _label(across, 20, Paper.INK)
	it.load.custom_minimum_size.x = 172 # The bars of all the rows end together.
	it.load.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	return it


func _build_row(id: String, parent: Node) -> void:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", Paper.strip(Paper.CREAM, hash(id) % 50 + 1).pad(14, 5, 5))
	parent.add_child(box)
	var across := _line_up(box, 14)
	var column := _column(across, 0)
	var it := _build_gauge(column)
	it.box = box
	it.hangs = _label(column, 18, Paper.FADED)
	it.hangs.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var side := _column(across, 0)
	side.custom_minimum_size.x = 186
	side.size_flags_horizontal = Control.SIZE_SHRINK_END
	side.alignment = BoxContainer.ALIGNMENT_CENTER
	side.add_theme_constant_override("separation", 5)
	_button("reset:" + id, side, Paper.RED, _reset.bind(id))
	_button("expand:" + id, side, Paper.YELLOW, _expand.bind(id))
	it.why = _reason(side)
	rows[id] = it


func _build_dark(parent: Node) -> void:
	var sheet := PanelContainer.new()
	var paper := Paper.sheet(0.0, 0.0, 9)
	paper.pad(16, 8, 10)
	sheet.add_theme_stylebox_override("panel", paper)
	sheet.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(sheet)
	var column := _column(sheet, 3)
	var head := _line_up(column, 12)
	texts.dark = _label(head, 24, Paper.MAROON, Paper.title())
	texts.street = _label(head, 20, Paper.FADED)
	for id: String in ["battery", "generator"]:
		var line := _line_up(column, 10)
		line.custom_minimum_size.y = 32
		_hall_only.append(line)
		texts[id] = _label(line, 19, Paper.INK)
		if id == "battery":
			line.add_child(charge)
			texts.charge = _label(line, 19, Paper.INK)
		else:
			texts[id].size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_button("plug:" + id, line, Paper.TEAL, _plug.bind(id))
	texts.off = _label(column, 19, Paper.PEN)
	texts.off.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _build_cooling(parent: Node) -> void:
	var sheet := PanelContainer.new()
	var paper := Paper.sheet(0.0, 0.0, 14)
	paper.pad(16, 8, 10)
	sheet.add_theme_stylebox_override("panel", paper)
	sheet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(sheet)
	var column := _column(sheet, 5)
	_cooling = column
	var head := _line_up(column, 12)
	texts.cooling = _label(head, 24, Paper.MAROON, Paper.title())
	texts.cooling.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.heat = _label(head, 19, Paper.INK)
	column.add_child(heat_bar)
	var line := _line_up(column, 12)
	texts.degrees = _label(line, 24, Paper.INK, Paper.title())
	warmth.mark = (GameSim.THROTTLE_AT - COLDEST) / (HOTTEST - COLDEST)
	line.add_child(warmth)
	texts.slow = _label(line, 18, Paper.MAROON)
	texts.others = _label(column, 18, Paper.INK)
	texts.others.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 7)
	column.add_child(grid)
	for id: String in ["unit", "fans"]:
		_small_only.append(_build_card(id, grid).box)
	for id: String in ["crac", "wall_ac"]:
		for i in int(Fittings.LIST[id].max):
			var key := "%s:%d" % [id, i]
			var it := _build_card(key, grid)
			_button("clean:" + key, it.line, Paper.YELLOW, _clean.bind(id, i))
			_button("switch:" + key, it.line, Paper.CREAM, _switch.bind(id, i))
			for act: String in ["clean:", "switch:"]:
				buttons[act + key].add_theme_font_size_override("font_size", 17)
	texts.free = _label(column, 18, Paper.FADED)


func _build_card(key: String, parent: Node) -> Dictionary:
	var it := {"box": PanelContainer.new(), "paper": Paper.card(Paper.TEAL, 25.0, hash(key) % 60 + 1)}
	it.paper.pad(9, 3, 6)
	it.box.add_theme_stylebox_override("panel", it.paper)
	it.box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	it.box.custom_minimum_size.x = 285
	parent.add_child(it.box)
	var column := _column(it.box, 5)
	var head := _line_up(column, 6)
	it.name = _label(head, 18, Paper.CREAM, Paper.title())
	it.name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	it.state = _label(head, 17, Paper.CREAM)
	it.line = _line_up(column, 6)
	it.line.custom_minimum_size.y = 30
	it.text = _label(it.line, 17, Paper.INK)
	it.text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cards[key] = it
	return it


## What the sim refuses, over everything: the messages of the HUD are behind this sheet.
func _build_note() -> void:
	var paper := Paper.cut(Paper.YELLOW, 6)
	paper.tape = 1
	paper.pad(20, 14, 10)
	_note_box.add_theme_stylebox_override("panel", paper)
	_note_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_note_box.visible = false
	add_child(_note_box)
	_note_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_note_box.offset_bottom = -26
	_note_box.offset_top = -26
	_note_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_note_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	Paper.write(_note, Paper.hand(), 24, Paper.RED)
	_note_box.add_child(_note)


func _column(parent: Node, gap: int) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", gap)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(column)
	return column


func _line_up(parent: Node, gap: int) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", gap)
	parent.add_child(line)
	return line


func _label(parent: Node, size_px: int, ink: Color, font: Font = Paper.hand()) -> Label:
	var label := Label.new()
	Paper.write(label, font, size_px, ink)
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label


## Why the button above it is off.
func _reason(parent: Node) -> Label:
	var label := _label(parent, 17, Paper.RED)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label


func _button(key: String, parent: Node, color: Color, action: Callable) -> Button:
	var button := Button.new()
	parent.add_child(button)
	Paper.dress(button, color, Paper.ink_on(color))
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		(button.get_theme_stylebox(state) as Paper).pad(10, 4)
	button.add_theme_font_size_override("font_size", 18)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	Terminal.juice(button)
	if action.is_valid():
		button.pressed.connect(func() -> void: _answer(action.call()))
	buttons[key] = button
	return button


# --- Actions ---

func _answer(reason: String) -> void:
	if reason != "":
		_note.text = reason
		_note_box.reset_size()
		_note_left = NOTE_SECONDS
	else:
		_note_left = 0.0
	acted.emit(reason)
	refresh()


## In a small place the room's breaker is the main one.
func _reset(id: String) -> String:
	return sim.reset_breaker() if id == "" else sim.power.reset(id, sim)


func _wire() -> String:
	return sim.buy_circuit_upgrade()


func _expand(id: String) -> String:
	return _wire() if _rewires(id) else sim.power.expand(id, sim)


## The room of a small place grows with the wiring of the whole place.
func _rewires(id: String) -> bool:
	return id == "room" and not Places.hall(sim.home)


func _switch(id: String, index: int) -> String:
	return sim.toggle_fitting(id, index) if sim.fittings.unit(id, index, sim.home).plugged else sim.plug_fitting(id, index)


func _clean(id: String, index: int) -> String:
	return sim.clean_fitting(id, index)


func _plug(id: String) -> String:
	for i in sim.fittings.count(id, sim):
		if not sim.fittings.unit(id, i, sim.home).plugged:
			return sim.plug_fitting(id, i)
	return Lang.t("It is already connected.")


# --- Writing ---

func refresh() -> void:
	_wait = EVERY
	if sim == null:
		return
	var hall := Places.hall(sim.home)
	for item in _hall_only:
		item.visible = hall
	for item in _small_only:
		item.visible = not hall
	_cooling.add_theme_constant_override("separation", 5 if hall else 13)
	_title.text = Lang.t("ELECTRICITY")
	_refresh_main()
	var here := sim.power.circuits(sim)
	for id: String in rows:
		rows[id].box.visible = id in here
		if id in here:
			_refresh_row(id)
	_refresh_dark(hall)
	_refresh_cooling(hall)


func _refresh_main() -> void:
	var drawn := sim.circuit_load()
	var most := sim.circuit_limit()
	var state := "out" if sim.tripped else "dark" if not sim.has_current() else "strained" if drawn >= most * Power.STRAINED else "ok"
	_say(main.name, Lang.t("Main breaker"))
	_gauge(main, state, drawn, most)
	_say(main.bill, Lang.t("Bill: $%.1f/min", [sim.bill()]))
	main.bill.visible = state in ["ok", "strained"] # Nothing runs otherwise, and the button needs the room.
	_show_reset("reset", sim.tripped)
	_offer(buttons.wire, main.why, _rewiring())


func _refresh_row(id: String) -> void:
	var it: Dictionary = rows[id]
	var state := _state(id)
	var drawn := sim.power.load(id, sim)
	var most := sim.power.limit(id, sim)
	_say(it.name, Lang.t(Power.NAMES[id]))
	_gauge(it, state, drawn, most)
	var own := id in sim.power.out or (_rewires(id) and sim.tripped)
	_show_reset("reset:" + id, own)
	if own and drawn > most:
		_say(it.hangs, Lang.t("Switch something off or make this circuit bigger first."), Paper.RED)
	elif state == "out" and not own:
		_say(it.hangs, Lang.t("It waits for the main breaker."), Paper.RED)
	else:
		_say(it.hangs, _hangs(id), Paper.FADED)
	_offer(buttons["expand:" + id], it.why, _rewiring() if _rewires(id) else sim.power.next_step(id, sim), state == "none")


## The circuit's state, or "dark" when a blackout leaves it without current.
func _state(id: String) -> String:
	var state := sim.power.state(id, sim)
	var frame: int = {"row_a": 0, "row_b": Places.RACK_ROW}.get(id, -1)
	return "dark" if state in ["ok", "strained"] and not sim.has_current(frame) else state


func _gauge(it: Dictionary, state: String, drawn: float, most: float) -> void:
	_say(it.state, Lang.t(STATES[state]), INKS[state])
	_say(it.load, Lang.t("%s of %s W", [Hud._thousands(drawn), Hud._thousands(most)]) if state != "none" else "")
	(it.bar as Meter).tell(drawn / most if most > 0.0 else 0.0, INKS[state])


func _show_reset(key: String, needed: bool) -> void:
	buttons[key].visible = needed
	_name(buttons[key], Lang.t("Reset"))


## The mains after rewiring: {watts, price}, or {} if it is done.
func _rewiring() -> Dictionary:
	if sim.circuit_upgraded:
		return {}
	var place: Dictionary = Places.LIST[sim.home]
	var more := (float(place.circuit[1]) - float(place.circuit[0])) * sim.crew.gain("electrician", Crew.CIRCUIT, sim)
	return {"watts": sim.mains() + more, "price": float(place.wire)}


## The button of the next step, and under it what is missing to pay for it.
func _offer(button: Button, why: Label, step: Dictionary, first: bool = false) -> void:
	button.visible = not step.is_empty()
	why.visible = true
	if step.is_empty():
		_say(why, Lang.t("As big as it gets"), Paper.FADED)
		return
	var lack := ceili(float(step.price) - sim.money)
	var with := [Hud._thousands(step.watts), Hud._thousands(step.price)]
	_name(button, Lang.t("Add it: %s W, $%s", with) if first else Lang.t("Up to %s W: $%s", with))
	button.disabled = lack > 0
	_say(why, Lang.t("you need $%s more", [Hud._thousands(lack)]) if lack > 0 else "", Paper.RED)
	why.visible = lack > 0


## What is connected there, in few words.
func _hangs(id: String) -> String:
	if sim.power.state(id, sim) == "none":
		return Lang.t("The servers of the second row need it.") if id == "row_b" \
			else Lang.t("Its own line: the fans go on if the PC trips.")
	var parts: Array[String] = []
	if id == "room":
		parts.append(Lang.t("the PC, on") if sim.powered else Lang.t("the PC, off"))
	if id == sim.power.circuit_of("cooling", sim):
		_count(parts, sim.fittings.plugged("crac", sim), "1 precision cooler", "%d precision coolers")
		_count(parts, sim.fittings.plugged("wall_ac", sim), "1 air conditioner", "%d air conditioners")
		_count(parts, int(sim.cooling_unit), "1 cooling unit", "")
		_count(parts, sim.box_fans, "1 fan", "%d fans")
		_count(parts, sim.fittings.plugged("battery", sim), "1 battery bank", "%d battery banks")
	var first := Places.RACK_ROW if id == "row_b" else 0
	if id == "row_b" or id == sim.power.circuit_of("rack:0", sim):
		var racks := clampi(sim.rack.live - first if sim.rack.owned else 0, 0, Places.RACK_ROW)
		_count(parts, racks, "1 rack", "%d racks")
		if racks > 0:
			_count(parts, _servers(first, first + Places.RACK_ROW), "1 server on", "%d servers on", "no servers on")
	return ", ".join(parts) if not parts.is_empty() else Lang.t("nothing yet")


func _servers(from: int, to: int) -> int:
	var sum := 0
	for frame in range(from, to):
		sum += sim.rack.online_in(frame)
	return sum


func _count(parts: Array[String], amount: int, one: String, many: String, none: String = "") -> void:
	if amount == 1:
		parts.append(Lang.t(one))
	elif amount > 1:
		parts.append(Lang.t(many, [amount]))
	elif none != "":
		parts.append(Lang.t(none))


func _refresh_dark(hall: bool) -> void:
	var fittings := sim.fittings
	var dark := sim.events.happening("blackout")
	_say(texts.dark, Lang.t("Blackouts"))
	_say(texts.street, Lang.t("the street is dark: %d s to go", [ceili(sim.events.left)]) if dark else Lang.t("there is current in the street"), Paper.RED if dark else Paper.FADED)
	if hall:
		var banks := fittings.count("battery", sim)
		var works := fittings.plugged("battery", sim)
		_say(texts.battery, Lang.t("Batteries: none. Each bank keeps 8 racks on for %d seconds.", [int(Fittings.BATTERY_LASTS)]) if banks == 0 \
			else Lang.t("Batteries: not connected") if works == 0 \
			else Lang.t("Batteries: %d racks, %d seconds", [Fittings.BATTERY_RACKS * works, roundi(Fittings.BATTERY_LASTS * fittings.battery(sim))]))
		charge.visible = works > 0
		charge.tell(fittings.battery(sim), Paper.GREEN if fittings.battery(sim) > 0.3 else Paper.ORANGE)
		_say(texts.charge, "%d%%" % roundi(fittings.battery(sim) * 100.0) if works > 0 else "")
		_show_plug("battery", works < banks)
		var owned := fittings.count("generator", sim) > 0
		var ready := fittings.plugged("generator", sim) > 0
		_say(texts.generator, Lang.t("Generator: none. It brings everything back in %d seconds.", [int(Fittings.GENERATOR_STARTS)]) if not owned \
			else Lang.t("Generator: not connected") if not ready \
			else Lang.t("Generator: starting, %d s", [ceili(fittings.generator_in(sim))]) if dark and not fittings.generator_on(sim) \
			else Lang.t("Generator: running") if dark \
			else Lang.t("Generator: ready, starts in %d seconds", [int(Fittings.GENERATOR_STARTS)]))
		_show_plug("generator", owned and not ready)
	texts.off.visible = not dark
	if not dark:
		_say(texts.off, _would_go_off(hall))


func _show_plug(id: String, needed: bool) -> void:
	buttons["plug:" + id].visible = needed
	_name(buttons["plug:" + id], Lang.t("Connect"))


## What a blackout would switch off right now.
func _would_go_off(hall: bool) -> String:
	var parts: Array[String] = []
	if sim.powered:
		parts.append(Lang.t("the PC"))
	var saved := Fittings.BATTERY_RACKS * sim.fittings.plugged("battery", sim) if sim.fittings.battery(sim) > 0.0 else 0
	_count(parts, _servers(saved, Rack.MOST), "1 server", "%d servers")
	if hall and sim.room_cooling() > 0.0:
		parts.append(Lang.t("the cooling"))
	if parts.is_empty():
		return Lang.t("If the street went dark now, nothing would go off.")
	var list := ", ".join(parts)
	if sim.fittings.plugged("generator", sim) > 0:
		return Lang.t("If the street went dark now, this would stop until the generator starts: %s.", [list])
	return Lang.t("If the street went dark now, this would go off: %s.", [list])


func _refresh_cooling(hall: bool) -> void:
	var heat := sim.heat_load()
	var most := sim.heat_limit()
	_say(texts.cooling, Lang.t("Cooling"))
	_say(texts.heat, Lang.t("Heat: %s W of the %s W this room can take", [Hud._thousands(heat), Hud._thousands(most)]))
	heat_bar.tell(heat / most if most > 0.0 else 1.0 if heat > 0.0 else 0.0, _tint(heat, most))
	var hot := sim.temperature >= GameSim.THROTTLE_AT
	var ink := Paper.RED if hot else Paper.ORANGE if sim.temperature >= 60.0 else Paper.TEAL
	_say(texts.degrees, "%.0f °C" % sim.temperature, ink)
	warmth.tell((sim.temperature - COLDEST) / (HOTTEST - COLDEST), ink)
	_say(texts.slow, Lang.t("the machines run at %d%%", [int(sim.throttle() * 100.0)]) if sim.throttle() < 1.0 else Lang.t("from %d °C they slow down", [int(GameSim.THROTTLE_AT)]), Paper.RED if hot else Paper.FADED)
	var stopped := "no current" if not sim._hall_has_current() or sim.power.is_out(sim.power.circuit_of("cooling", sim), sim) else ""
	_say(texts.others, _others(stopped) if hall else Lang.t("Open the big door: it cools the room, but it lets dust in."), Paper.INK if hall else Paper.FADED)
	if not hall:
		_refresh_simple("unit", Lang.t("Cooling unit"), int(sim.cooling_unit), GameSim.COOLING_UNIT, stopped)
		_refresh_simple("fans", Lang.t("Box fans: %d of %d", [sim.box_fans, int(GameSim.BOX_FAN.max)]), sim.box_fans, GameSim.BOX_FAN, stopped)
	var free := 0
	for id: String in Fittings.COOLERS:
		free += int(Fittings.LIST[id].max) - sim.fittings.count(id, sim)
	texts.free.visible = hall and free > 0
	_say(texts.free, Lang.t("There is room for more coolers: %d. The shop has them.", [free]))
	texts.others.visible = texts.others.text != ""
	for id: String in Fittings.COOLERS:
		for i in int(Fittings.LIST[id].max):
			cards["%s:%d" % [id, i]].box.visible = hall and i < sim.fittings.count(id, sim)
			if hall and i < sim.fittings.count(id, sim):
				_refresh_cooler(id, i, stopped)


static func _tint(value: float, most: float) -> Color:
	return Paper.RED if value > most else Paper.ORANGE if value >= most * Power.STRAINED and value > 0.0 else Paper.TEAL


## In a hall, the garage's own machines and the aisle fit in a line.
func _others(stopped: String) -> String:
	var parts: Array[String] = []
	if sim.cooling_unit:
		parts.append(Lang.t("Cooling unit") + ": " + _keeps(float(GameSim.COOLING_UNIT.cooling), stopped))
	if sim.box_fans > 0:
		parts.append(Lang.t("Box fans: %d of %d", [sim.box_fans, int(GameSim.BOX_FAN.max)]) + ": " + _keeps(sim.box_fans * float(GameSim.BOX_FAN.cooling), stopped))
	if sim.fittings.count("aisle", sim) > 0:
		parts.append(Lang.t("The cold aisle adds %d%% to every machine", [roundi((Fittings.AISLE - 1.0) * 100.0)]))
	return "   ·   ".join(parts)


func _keeps(cooling: float, stopped: String) -> String:
	return Lang.t(stopped) if stopped != "" else Lang.t("cools %s W", [Hud._thousands(GameSim.heat_held(cooling))])


## Fans and the cooling unit of a small place: they have no switch nor filter.
func _refresh_simple(key: String, title: String, amount: int, machine: Dictionary, stopped: String) -> void:
	var it: Dictionary = cards[key]
	_say(it.name, title)
	_paint(it, Paper.FADED if amount == 0 else Paper.RED if stopped != "" else Paper.TEAL)
	_say(it.state, "" if amount == 0 else _keeps(amount * float(machine.cooling), stopped))
	var each := maxi(amount, 1)
	var uses := Lang.t("uses %s W", [Hud._thousands(each * float(machine.watts))])
	_say(it.text, uses if amount > 0 else _keeps(float(machine.cooling), "") + ", " + uses + "\n" + Lang.t("in the shop for $%s", [Hud._thousands(machine.price)]))


func _refresh_cooler(id: String, index: int, stopped: String) -> void:
	var key := "%s:%d" % [id, index]
	var it: Dictionary = cards[key]
	var unit := sim.fittings.unit(id, index, sim.home)
	_say(it.name, Lang.t("Precision cooler %d", [index + 1]) if id == "crac" else Lang.t("Air conditioner %d", [index + 1]))
	var works := sim.fittings.running(id, index, sim)
	_paint(it, Paper.ORANGE if not unit.plugged else Paper.FADED if not unit.on else Paper.TEAL if works else Paper.RED if sim._hall_has_current() else Paper.FADED)
	_say(it.state, Lang.t("not connected") if not unit.plugged else Lang.t("switched off") if not unit.on \
		else _keeps(float(Fittings.LIST[id].cooling) * (1.0 - Fittings.DIRT_LOSS * unit.dirt), "" if works else stopped))
	var dirty: bool = unit.dirt > DIRTY
	_say(it.text, Lang.t("filter %d%% clean", [roundi((1.0 - unit.dirt) * 100.0)]), Paper.RED if dirty else Paper.INK)
	buttons["clean:" + key].visible = dirty
	_name(buttons["clean:" + key], Lang.t("Clean it"))
	_name(buttons["switch:" + key], Lang.t("Connect") if not unit.plugged else Lang.t("Switch off") if unit.on else Lang.t("Switch on"))


func _paint(it: Dictionary, color: Color) -> void:
	if it.paper.band_color != color:
		it.paper.band_color = color
		it.box.queue_redraw()
		for label: Label in [it.name, it.state]:
			label.add_theme_color_override("font_color", Paper.ink_on(color))


## Touches a label only when it changes.
static func _say(label: Label, text: String, ink: Color = Color.TRANSPARENT) -> void:
	if label.text != text:
		label.text = text
	if ink.a > 0.0 and label.get_theme_color("font_color") != ink:
		label.add_theme_color_override("font_color", ink)


static func _name(button: Button, text: String) -> void:
	if button.text != text:
		button.text = text
