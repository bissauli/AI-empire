class_name Interview
extends CanvasLayer
## Sitting down in front of a candidate: three questions out of the notepad, her résumé at hand, and a decision. She
## signs the contract here, or goes home, for good or to come back with what the player asked of her.

signal closed ## The player is standing again.
signal failed(reason: String)
signal said(role: String, text: String, mood: String)

const TIME := 1.5 ## Seconds to sit down.
const EYE := Vector3(CrewView.STOOL - 0.06, 1.15, 1.45) ## Eyes of the player on the other stool.
const LOOK := Vector3(-CrewView.STOOL + 0.05, 0.98, 1.45)
const ASIDE := 0.40 ## How far the player turns for the contract, so as to see it and her at the same time.
const SIGNING := 1.9 ## Seconds that her signature takes.
const PEN_BOX := Rect2(0, 4, 276, 150) ## Where the player signs, with the mouse.
const HER_LINE := Vector2(318, 124)
const ENOUGH := 70.0 ## Pixels of ink that make a signature.
const NEAR := 2 ## Notches of zoom while seated.

var sim: GameSim
var role := ""
var asks: Array[Button] = [] ## The questions.
var buttons := {} ## "hire", "later", "no", "sign", "clear", "back", "send" -> Button
var strokes: Array[PackedVector2Array] = [] ## The player's signature.
var ticks := {} ## kind -> CheckBox: what she is asked to improve.
var page := "" ## "talk", "later" or "contract".
var signed := -1.0 ## Seconds since the player signed, or -1.
var _at := 0.0
var _aside := 0.0
var _way := 0.0
var _done := false ## It was decided: nothing else can be pressed.
var _leave_in := 0.0
var _garage: Garage
var _player: Player
var _start := Transform3D()
var _start_world := Transform3D()
var _root := Control.new()
var _left := PanelContainer.new()
var _right := ScrollContainer.new()
var _sheet := ResumeSheet.new()
var _bar := HBoxContainer.new()
var _middle := CenterContainer.new()
var _names := Control.new()
var _drawing := false
var _count := Label.new()
var _heard := {} ## Question -> what she answered in this visit.


func _ready() -> void:
	layer = 4
	visible = false
	set_process(false)
	_root.theme = Paper.make_theme()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_left)
	_left.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_left.position = Vector2(22, 26)
	_left.custom_minimum_size = Vector2(344, 0)
	_root.add_child(_right)
	_right.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	_right.offset_left = -408
	_right.offset_right = -14
	_right.offset_top = 16
	_right.offset_bottom = -92
	_right.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var room := MarginContainer.new()
	room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side: String in ["left", "right", "top", "bottom"]:
		room.add_theme_constant_override("margin_" + side, 10)
	_right.add_child(room)
	room.add_child(_sheet)
	_root.add_child(_middle)
	_middle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_middle.offset_bottom = -76
	_middle.offset_left = 612
	_middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_bar)
	_bar.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_bar.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_bar.offset_right = -18
	_bar.offset_left = -18
	_bar.offset_bottom = -18
	_bar.offset_top = -18
	_bar.add_theme_constant_override("separation", 12)


func open(p_sim: GameSim, garage: Garage, player: Player) -> void:
	sim = p_sim
	_garage = garage
	_player = player
	role = sim.hiring.visitor
	_heard.clear()
	for index in sim.hiring.asked: # She was already asked these before the player got up.
		_heard[index] = sim.hiring.answer(role, index, sim)
	signed = -1.0
	_done = false
	_leave_in = 0.0
	_start = player.camera.transform
	_start_world = player.camera.global_transform
	for i in NEAR:
		player.zoom(-1.0)
	garage.crew.holding = true
	_at = 0.0
	_aside = 0.0
	page = ""
	_way = 1.0
	visible = true
	_root.visible = false
	set_process(true)
	Sfx.play("step", -18.0)


## Gets up. Whoever was not answered waits on her stool.
func close() -> void:
	if not visible or _way < 0.0 or (signed >= 0.0 and not _done):
		return
	_way = -1.0
	_root.visible = false
	_garage.crew.holding = false
	if _worker() != null:
		_worker().feeling = ""
	_player.zoom(100.0)
	Sfx.play("step", -18.0)


## Straight to the end of sitting down or getting up.
func skip() -> void:
	_at = TIME if _way > 0.0 else 0.0
	_aside = 0.0


## Forgets everything, as when a new game replaces the garage.
func reset() -> void:
	if visible:
		_player.camera.transform = _start
		_player.zoom(100.0)
	visible = false
	_way = 0.0
	_at = 0.0
	set_process(false)


func moving() -> bool:
	return visible and _way != 0.0


func _worker() -> Worker:
	return _garage.crew.workers.get(role) if is_instance_valid(_garage) else null


func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	var aside := move_toward(_aside, 1.0 if page == "contract" and _way >= 0.0 else 0.0, delta / 0.6)
	if aside != _aside:
		_aside = aside
		_pose()
	if _way != 0.0:
		_at = clampf(_at + delta * _way, 0.0, TIME)
		_pose()
		if _way > 0.0 and _at >= TIME:
			_way = 0.0
			_root.visible = true
			_show("talk")
			if _heard.is_empty():
				said.emit(role, Lang.t(Hiring.resume(role).back if sim.crew.better.has(role) else Hiring.resume(role).hello), "happy")
		elif _way < 0.0 and _at <= 0.0:
			_player.camera.transform = _start
			visible = false
			_way = 0.0
			set_process(false)
			closed.emit()
		return
	if signed >= 0.0 and not _done:
		signed += delta
		_names.queue_redraw()
		if signed >= SIGNING + 0.7:
			_done = true
			var reason := sim.hire(role)
			if reason != "":
				failed.emit(reason)
				signed = -1.0
				_done = false
				_show("talk")
				return
			Sfx.play("hire", -3.0)
			_leave_in = 2.6
			if _worker() != null:
				_worker().feeling = "happy"
	elif _leave_in > 0.0:
		signed += delta
		_names.queue_redraw()
		_leave_in -= delta
		if _leave_in <= 0.0:
			close()


## Down onto the stool: first to it, turning to look at her, and then down.
func _pose() -> void:
	var walk := smoothstep(0.0, 0.7, _at / TIME)
	var down := smoothstep(0.45, 1.0, _at / TIME)
	var by := Vector3(EYE.x, Player.EYE, EYE.z)
	var eye := _start_world.origin.lerp(by, walk).lerp(EYE, down)
	var look := Sitting._between(Sitting._aim(Vector3.ZERO, -_start_world.basis.z), Sitting._aim(EYE, LOOK), smoothstep(0.1, 0.9, _at / TIME))
	_player.camera.global_transform = Transform3D(Basis.from_euler(Vector3(look.x, look.y - ASIDE * smoothstep(0.0, 1.0, _aside), 0)), eye)


func _show(p_page: String) -> void:
	page = p_page
	for box: Control in [_left, _bar, _middle]:
		for child in box.get_children():
			box.remove_child(child)
			if child != _names:
				child.queue_free()
	asks.clear()
	buttons.clear()
	ticks.clear()
	_sheet.show_role(role, sim)
	_left.visible = page != "contract"
	_left.custom_minimum_size.x = 344.0 if page == "talk" else 452.0
	_left.reset_size()
	_right.visible = page != "contract"
	match page:
		"talk": _build_talk()
		"later": _build_later()
		"contract": _build_contract()


func _build_talk() -> void:
	var style := Paper.sheet(30.0, 62.0, 4)
	style.margin_at = 34.0
	style.pad(14, 14)
	style.content_margin_left = 44
	_left.add_theme_stylebox_override("panel", style)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 5)
	_left.add_child(column)
	_count = _line("", 26, Paper.MAROON, column)
	Paper.write(_count, Paper.title(), 26, Paper.MAROON)
	for i in Hiring.questions().size():
		var button := _button(Lang.t(Hiring.questions()[i]), ask.bind(i), column, Paper.CREAM)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.add_theme_font_override("font", Paper.hand())
		button.add_theme_font_size_override("font_size", 21)
		button.custom_minimum_size = Vector2(280, 40)
		asks.append(button)
	buttons.no = _button(Lang.t("NO, THANK YOU"), turn_down, _bar, Paper.RED)
	buttons.later = _button(Lang.t("COME BACK ANOTHER DAY"), _show.bind("later"), _bar, Paper.YELLOW)
	buttons.hire = _button(Lang.t("OFFER HER THE CONTRACT"), _show.bind("contract"), _bar, Paper.GREEN)
	_refresh_asks()


func _refresh_asks() -> void:
	var left := sim.hiring.left()
	_count.text = Lang.t("Ask %d more", [left]) if left > 0 else Lang.t("Your turn to decide")
	for i in asks.size():
		var used := i in sim.hiring.asked
		asks[i].disabled = used or left == 0
		if used:
			asks[i].text = "✓ " + Lang.t(Hiring.questions()[i])
	for key: String in ["hire", "later"]: # One question at least: that is what the visit is for.
		(buttons[key] as Button).disabled = sim.hiring.asked.is_empty()
		buttons[key].tooltip_text = Lang.t("Ask her something first.") if sim.hiring.asked.is_empty() else ""


func ask(index: int) -> void:
	var reason := sim.ask_candidate(index)
	if reason != "":
		failed.emit(reason)
		return
	var kind := Hiring.doubt_at(role, index)
	var mood := "" if kind == "" else "happy" if sim.crew.has_better(role, kind) else "shy"
	if _worker() != null:
		_worker().feeling = mood if mood != "" else "smile"
	_heard[index] = sim.hiring.answer(role, index, sim)
	said.emit(role, _heard[index] + ("  " + Lang.t(Hiring.resume(role).closing) if sim.hiring.left() == 0 else ""), "calm" if mood != "happy" else "happy")
	_refresh_asks()


func turn_down() -> void:
	_decide(sim.turn_down_candidate())


## What she can be asked to change: only what came out while talking.
func _build_later() -> void:
	var column := _fill(_left, Paper.sheet(32.0, 70.0, 6))
	Paper.write(_line(Lang.t("What should she work on?"), 30, Paper.MAROON, column), Paper.title(), 30, Paper.MAROON)
	var doubts := sim.hiring.doubts(role, sim)
	if doubts.is_empty():
		_line(Lang.t("Nothing came out that you would change. She will only rest, and come back with the same résumé."), 23, Paper.PEN, column)
	var wait := _line("", 21, Paper.FADED, column)
	var count := func() -> void:
		wait.text = Lang.t("She will write to you in %d s. Her résumé will say what changed.", [int(Hiring.absence(_ticked()))]) if not _ticked().is_empty() else Lang.t("She will write to you in %d s.", [int(Hiring.REST)])
	for kind in doubts:
		var tick := CheckBox.new()
		tick.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		tick.text = Lang.t(Hiring.resume(role).doubts[kind].wish) + "\n" + (Lang.t("She will do 25% more.") if kind == "skill" else Lang.t("She will ask for $%d a minute less.", [int(Crew.DISCOUNT)]))
		tick.button_pressed = true
		tick.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tick.toggled.connect(func(_on: bool) -> void: count.call())
		for key: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
			tick.add_theme_color_override(key, Paper.PEN)
		for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
			tick.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		tick.add_theme_font_size_override("font_size", 23)
		column.add_child(tick)
		ticks[kind] = tick
	column.move_child(wait, -1)
	count.call()
	buttons.back = _button(Lang.t("KEEP TALKING"), _show.bind("talk"), _bar, Paper.CREAM)
	buttons.send = _button(Lang.t("SEE YOU THEN"), func() -> void: _decide(sim.postpone_candidate(_ticked())), _bar, Paper.YELLOW)


func _ticked() -> Array:
	return ticks.keys().filter(func(kind: String) -> bool: return (ticks[kind] as CheckBox).button_pressed)


func _decide(reason: String) -> void:
	if reason != "":
		failed.emit(reason)
		return
	_done = true
	close()


func _build_contract() -> void:
	var who: Dictionary = Crew.ROLES[role]
	var style := Paper.sheet(0.0, 0.0, 8)
	style.pad(34, 26)
	var box := PanelContainer.new()
	box.custom_minimum_size.x = 620
	_middle.add_child(box)
	var column := _fill(box, style)
	var title := _line(Lang.t("EMPLOYMENT CONTRACT"), 40, Paper.INK, column)
	Paper.write(title, Paper.title(), 40, Paper.INK)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for clause: String in [
			Lang.t("1. %s joins the company as: %s.", [who.name, Lang.t(who.title)]),
			Lang.t("2. Her work: %s", [Lang.t(who.effect)]) + (" " + Lang.t("She will do 25% more.") if sim.crew.has_better(role, "skill") else ""),
			Lang.t("3. She receives $%d when she signs and $%d for each minute of work.", [int(who.fee), int(sim.crew.wage(role))]),
			Lang.t("4. She starts the moment both have signed. If there is no money, she stops."),
			Lang.t("5. Blubi is not responsible for what Blubi does.")]:
		Paper.write(_line(clause, 17, Paper.INK, column), Paper.TYPED, 17, Paper.INK)
	_names = Control.new()
	_names.custom_minimum_size = Vector2(552, 160)
	_names.gui_input.connect(_on_pen)
	_names.mouse_default_cursor_shape = Control.CURSOR_CROSS
	strokes.clear()
	_drawing = false
	_names.draw.connect(_draw_names)
	column.add_child(_names)
	var short := float(who.fee) - sim.money
	buttons.back = _button(Lang.t("KEEP TALKING"), _show.bind("talk"), _bar, Paper.CREAM)
	buttons.sign = _button(Lang.t("SIGN") if short <= 0.0 else Lang.t("need $%d more", [ceili(short)]), sign_contract, _bar, Paper.GREEN)
	buttons.clear = _button(Lang.t("CLEAR"), func() -> void:
		strokes.clear()
		_refresh_pen(), _bar, Paper.YELLOW)
	_bar.move_child(buttons.clear, 1)
	_refresh_pen()


## The pen of the player: the button draws, inside the box only.
func _on_pen(event: InputEvent) -> void:
	if signed >= 0.0:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_drawing = event.pressed and PEN_BOX.has_point(event.position)
		if _drawing:
			strokes.append(PackedVector2Array([event.position]))
			Sfx.play("wipe", -26.0, 1.6)
	elif event is InputEventMouseMotion and _drawing:
		var at: Vector2 = event.position.clamp(PEN_BOX.position, PEN_BOX.end)
		if at.distance_to(strokes[-1][-1]) >= 1.5:
			strokes[-1].append(at)
	else:
		return
	_refresh_pen()


## Pixels of line drawn so far.
func ink() -> float:
	var long := 0.0
	for stroke in strokes:
		for i in stroke.size() - 1:
			long += stroke[i].distance_to(stroke[i + 1])
	return long


func _refresh_pen() -> void:
	buttons.sign.disabled = ink() < ENOUGH or sim.money < float(Crew.ROLES[role].fee)
	buttons.clear.disabled = strokes.is_empty()
	_names.queue_redraw()


func sign_contract() -> void:
	if signed >= 0.0 or buttons.sign.disabled:
		return
	signed = 0.0
	_drawing = false
	_names.mouse_default_cursor_shape = Control.CURSOR_ARROW
	for button: Button in buttons.values():
		button.disabled = true
	Sfx.play("wipe", -16.0)


## Both lines at the bottom: what the player drew, then her name in her own hand, and the stamp.
func _draw_names() -> void:
	var name: String = Crew.ROLES[role].name
	var mine := Vector2(PEN_BOX.position.x + 14, HER_LINE.y)
	if signed < 0.0:
		_names.draw_rect(PEN_BOX, Color(Paper.YELLOW, 0.22))
		for side: Array in [[PEN_BOX.position, Vector2(PEN_BOX.end.x, PEN_BOX.position.y)], [Vector2(PEN_BOX.position.x, PEN_BOX.end.y), PEN_BOX.end], [PEN_BOX.position, Vector2(PEN_BOX.position.x, PEN_BOX.end.y)], [Vector2(PEN_BOX.end.x, PEN_BOX.position.y), PEN_BOX.end]]:
			_names.draw_dashed_line(side[0], side[1], Color(Paper.INK, 0.45), 1.5, 7.0)
		if strokes.is_empty():
			_names.draw_string(Paper.hand(), mine + Vector2(0, -34), Lang.t("Sign here"), HORIZONTAL_ALIGNMENT_CENTER, 248, 30, Color(Paper.PEN, 0.35))
	for line: Array in [[mine, 248, Lang.t("The company")], [HER_LINE, 220, name]]:
		_names.draw_line(line[0], line[0] + Vector2(line[1], 0), Paper.INK, 1.5)
		_names.draw_string(Paper.TYPED, line[0] + Vector2(0, 21), line[2], HORIZONTAL_ALIGNMENT_CENTER, line[1], 15, Paper.FADED)
	for stroke in strokes:
		_ink(stroke)
	if signed < 0.0:
		return
	var hers := clampf((signed - 0.35) / SIGNING, 0.0, 1.0)
	Signature.draw(_names, role, HER_LINE, hers)
	if _done:
		var hit := clampf((signed - SIGNING - 0.7) / 0.14, 0.0, 1.0)
		var text := Lang.t("HIRED")
		var wide := Paper.title().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 50).x
		_names.draw_set_transform(Vector2(300, 26), -0.12, Vector2.ONE * lerpf(1.8, 1.0, hit))
		_names.draw_rect(Rect2(-wide * 0.5 - 14, -33, wide + 28, 62), Color(Paper.RED, 0.85 * hit), false, 4.5)
		_names.draw_string(Paper.title(), Vector2(-wide * 0.5, 18), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 50, Color(Paper.RED, 0.85 * hit))
		_names.draw_set_transform(Vector2.ZERO)


## A fountain pen: the faster it goes, the thinner the line.
func _ink(stroke: PackedVector2Array) -> void:
	var wide := 3.4
	_names.draw_circle(stroke[0], wide * 0.5, Paper.PEN)
	for i in stroke.size() - 1:
		wide = lerpf(wide, clampf(4.6 - stroke[i].distance_to(stroke[i + 1]) * 0.13, 1.7, 4.4), 0.35)
		_names.draw_line(stroke[i], stroke[i + 1], Paper.PEN, wide, true)
		_names.draw_circle(stroke[i + 1], wide * 0.5, Paper.PEN)


func _fill(box: PanelContainer, style: Paper) -> VBoxContainer:
	box.add_theme_stylebox_override("panel", style)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	box.add_child(column)
	return column


func _button(text: String, action: Callable, parent: Node, color: Color) -> Button:
	var button := Button.new()
	button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size.y = 50
	parent.add_child(button)
	Terminal._paint(button, color, Paper.ink_on(color))
	Terminal.juice(button)
	button.pressed.connect(action)
	return button


func _line(text: String, size_px: int, color: Color, parent: Node) -> Label:
	var label := Label.new()
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Paper.write(label, Paper.hand(), size_px, color)
	parent.add_child(label)
	return label
