class_name Orders
extends CanvasLayer
## The menu to talk to Blubi: advice, a job for her, or a nap. It opens from anywhere with a key or by clicking her,
## and each line can be clicked or chosen with its number.

signal closed
signal picked(choice: String) ## "ask", "rest" or one of Mascot.TASKS.

const CHOICES: Array[String] = ["ask", "follow", "tablet", "clean", "watch", "rest"]
const ON := Paper.TEAL

var sim: GameSim
var buttons := {} ## choice -> Button
var _details := {} ## choice -> [name, what it does]
var _title := Label.new()
var _photo := Polaroid.make(190.0, 0.05)


func _ready() -> void:
	layer = 4
	visible = false
	var back := ColorRect.new()
	back.color = Color(0.09, 0.06, 0.04, 0.45)
	add_child(back)
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			close())
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := PanelContainer.new()
	var style := Paper.sheet(30.0, 62.0, 9)
	style.margin_at = 44.0
	style.holes = true
	style.pad(18, 18)
	style.content_margin_left = 58
	box.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", -14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.theme = Paper.make_theme()
	center.add_child(row)
	_photo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_photo.z_index = 1
	row.add_child(_photo)
	row.add_child(box)
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = 520
	column.add_theme_constant_override("separation", 6)
	box.add_child(column)
	Paper.write(_title, Paper.title(), 32, Paper.MAROON)
	_title.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	column.add_child(_title)
	for choice in CHOICES:
		var button := Button.new()
		button.custom_minimum_size.y = 60
		button.focus_mode = Control.FOCUS_NONE
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		button.pressed.connect(choose.bind(choice))
		column.add_child(button)
		buttons[choice] = button
		var lines := VBoxContainer.new()
		lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lines.alignment = BoxContainer.ALIGNMENT_CENTER
		lines.add_theme_constant_override("separation", -5)
		button.add_child(lines)
		lines.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 0)
		lines.offset_left = 14
		var pair: Array[Label] = []
		for size: int in [25, 18]:
			var label := Label.new()
			label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			label.add_theme_font_size_override("font_size", size)
			lines.add_child(label)
			pair.append(label)
		_details[choice] = pair


func open(p_sim: GameSim) -> void:
	sim = p_sim
	visible = true
	refresh()


func close() -> void:
	if visible:
		visible = false
		closed.emit()


func refresh() -> void:
	if not visible:
		return
	var mascot := sim.mascot
	_photo.show_photo("blubi", "sad" if mascot.quiet else "happy" if mascot.stage >= 2 else "calm", "Blubi")
	_title.text = "Blubi  ·  %s" % Lang.t(Mascot.TITLES[mascot.stage])
	for i in CHOICES.size():
		var choice := CHOICES[i]
		var current := mascot.quiet if choice == "rest" else mascot.doing(choice)
		var title: String = {"ask": Lang.t("What should I do now?"), "rest": Lang.t("Go to sleep")}.get(choice, "")
		if title == "":
			title = Lang.t(Mascot.TASK_NAMES[choice])
		var locked := mascot.stage < int(Mascot.TASK_STAGE.get(choice, 0))
		(buttons[choice] as Button).disabled = locked
		Paper.dress(buttons[choice], Color("bfe0dc") if current else Paper.CREAM, Paper.INK)
		var pair: Array[Label] = _details[choice]
		pair[0].text = "%d   %s%s" % [i + 1, title, "   ·   " + Lang.t("now") if current else ""]
		pair[0].add_theme_color_override("font_color", ON if current else Hud.DIM if locked else Hud.INK)
		pair[1].text = "      " + _detail(choice, locked)
		pair[1].add_theme_color_override("font_color", Hud.DIM)


func _detail(choice: String, locked: bool) -> String:
	var stage := sim.mascot.stage
	if locked:
		return Lang.t("She needs an AI with a score of %d.", [int(Mascot.STAGES[Mascot.TASK_STAGE[choice]])])
	match choice:
		"ask": return Lang.t("She looks around and tells you what comes next.")
		"follow":
			return Lang.t("She goes with you and gives advice. She still causes some trouble.") if stage < Mascot.PRANK_WAIT.size() else Lang.t("She gives advice, helps out, and answers your users: %d%% fewer leave.", [roundi((1.0 - Mascot.LOYALTY[stage]) * 100.0)])
		"tablet": return Lang.t("She earns $%.1f/min from her bed. It needs the internet.", [Mascot.GIGS[stage]])
		"clean": return Lang.t("%d%% less dust per minute, and she picks up a thing every %d s.", [roundi(Mascot.SWEEP[stage] * 100.0), int(Mascot.PICK_WAIT[stage])])
		"watch": return Lang.t("She brings the internet or the power back in %d s.", [int(Mascot.WATCH_WAIT[stage])])
	return Lang.t("She stops talking and working until you call her.")


func choose(choice: String) -> void:
	if (buttons[choice] as Button).disabled:
		return
	visible = false
	picked.emit(choice)
	closed.emit()


## The number keys, from the top row or the pad. True when it was one of them.
func press(event: InputEvent) -> bool:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return false
	for i in CHOICES.size():
		if event.physical_keycode in [KEY_1 + i, KEY_KP_1 + i]:
			choose(CHOICES[i])
			return true
	return false
