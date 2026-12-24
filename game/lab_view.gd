class_name LabView
extends VBoxContainer
## The two other AIs: a 5x5 pad where the player draws what one learns to tell apart, and a maze the
## player builds for the other. The rules are in sim/lab.gd.

signal chosen(reason: String)

const CELL := 46.0
const MARKS := {".": Color("fbf7ec"), "#": Color("5a4a3a"), "!": Color("c23b33"), "G": Color("2e7a4d")}

var sim: GameSim
var kind := "vision"
var pad: Array[Button] = [] ## The 25 squares of the drawing.
var name_box := LineEdit.new()
var train_button: Button
var cells: Array[Button] = [] ## The squares of the maze.
var _status := Label.new()
var _guess := Label.new()
var _count := Label.new()
var _note := Label.new()


func setup(p_sim: GameSim, p_kind: String) -> void:
	sim = p_sim
	kind = p_kind
	add_theme_constant_override("separation", 8)
	_note.text = "Draw something, say what it is and add it. A few drawings of each thing work best. Then draw again and watch it guess." if kind == "vision" else "Click a square to turn it into floor, wall or trap. The mouse starts top left and looks for the green goal."
	_wrapped(_note, 21, Paper.FADED, self)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	add_child(row)
	var grid := GridContainer.new()
	grid.columns = 5 if kind == "vision" else MazeModel.SIZE
	grid.add_theme_constant_override("h_separation", 3)
	grid.add_theme_constant_override("v_separation", 3)
	row.add_child(grid)
	var side := VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.add_theme_constant_override("separation", 8)
	row.add_child(side)
	if kind == "vision":
		for i in VisionModel.INPUTS:
			var square := _square(grid)
			square.toggle_mode = true
			square.toggled.connect(func(_on: bool) -> void: refresh())
			pad.append(square)
		name_box.placeholder_text = "What is it?"
		name_box.max_length = 12
		side.add_child(name_box)
		_button("ADD DRAWING", add_drawing, side)
		_button("WIPE THE PAD", wipe_pad, side)
		_button("FORGET ALL DRAWINGS", func() -> void: chosen.emit(sim.clear_drawings()), side)
		_wrapped(_count, 22, Paper.PEN, side)
		_wrapped(_guess, 30, Paper.MAROON, side)
	else:
		for y in MazeModel.SIZE:
			for x in MazeModel.SIZE:
				var at := Vector2i(x, y)
				var square := _square(grid)
				square.pressed.connect(func() -> void: chosen.emit(sim.cycle_maze(at)))
				cells.append(square)
		_wrapped(_guess, 24, Paper.MAROON, side)
	train_button = _button("", func() -> void: chosen.emit(sim.train_lab("" if sim.lab.training == kind else kind)), side)
	_wrapped(_status, 22, Paper.PEN, side)


func drawing() -> String:
	return "".join(pad.map(func(square: Button) -> String: return "1" if square.button_pressed else "0"))


func add_drawing() -> void:
	var reason := sim.add_drawing(name_box.text, drawing())
	if reason == "":
		Sfx.play("seat")
		wipe_pad()
	chosen.emit(reason)


func wipe_pad() -> void:
	for square in pad:
		square.set_pressed_no_signal(false)
	refresh()


func refresh() -> void:
	if sim == null:
		return
	var lab := sim.lab
	var item := lab.model(kind)
	var reason := lab.blocker(kind, sim)
	train_button.text = Lang.t("STOP") if lab.training == kind else Lang.t("TRAIN")
	var exam := item.exam()
	var right := exam.filter(func(result: Dictionary) -> bool: return result.passed).size()
	var lines: Array[String] = [reason if reason != "" else Lang.t("learning...") if lab.training == kind else Lang.t("ready to study")]
	if not exam.is_empty():
		lines.append(Lang.t("Exam: %d of %d", [right, exam.size()]))
	if not kind in lab.solved:
		lines.append(Lang.t("Passing it all pays $%d.", [int(Lab.PRIZE[kind])]))
	_status.text = "\n".join(lines)
	if kind == "vision":
		for square in pad:
			_tint(square, Paper.INK if square.button_pressed else Paper.WHITE)
		var counts: Array[String] = []
		for i in lab.vision.labels.size():
			counts.append("%s x%d" % [lab.vision.labels[i], lab.vision.examples.filter(func(example: Dictionary) -> bool: return example.label == i).size()])
		_count.text = "   ".join(counts)
		var said := lab.vision.guess(drawing()) if "1" in drawing() and lab.vision.steps > 0 else {}
		_guess.text = "" if said.is_empty() else Lang.t("It says: %s (%d%%)", [said.label, roundi(float(said.confidence) * 100.0)])
	else:
		var path := lab.maze.rollout(Vector2i.ZERO) if lab.maze.steps > 0 else ([] as Array[Vector2i])
		for y in MazeModel.SIZE:
			for x in MazeModel.SIZE:
				var at := Vector2i(x, y)
				var mark := lab.maze.cell(at)
				var square := cells[y * MazeModel.SIZE + x]
				_tint(square, Paper.YELLOW if mark == "." and at in path else MARKS[mark])
				square.text = ">" if at == Vector2i.ZERO else "!" if mark == "!" else "*" if mark == "G" else ""
		_guess.text = "" if path.is_empty() else Lang.t("It reaches the goal.") if lab.maze.cell(path[-1]) == "G" else Lang.t("It has not found the way yet.")


func _square(parent: Node) -> Button:
	var square := Button.new()
	square.custom_minimum_size = Vector2(CELL, CELL)
	square.focus_mode = Control.FOCUS_NONE
	parent.add_child(square)
	return square


func _tint(square: Button, color: Color) -> void:
	if square.get_meta("tint", Color.TRANSPARENT) == color:
		return
	square.set_meta("tint", color)
	var flat := Paper.bar(color)
	flat.border_color = Paper.FADED
	flat.set_border_width_all(1)
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		square.add_theme_stylebox_override(state, flat)
	for key: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		square.add_theme_color_override(key, Paper.ink_on(color))


func _button(text: String, action: Callable, parent: Node) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 42
	Terminal.juice(button)
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _wrapped(label: Label, size_px: int, color: Color, parent: Node) -> void:
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
