class_name DebugMenu
extends CanvasLayer
## The F2 menu: the shortcuts of sim/cheats.gd as sticky notes. It stays open, so several can be pressed in a row.

signal closed
signal picked(id: String)

const COLORS := ["a9d18e", "f2a39a", "f5dc7a", "a8cbe8"]

var sim: GameSim
var buttons := {} ## id -> Button
var _state := Label.new()


func _ready() -> void:
	layer = 5
	visible = false
	var board := PanelContainer.new()
	board.theme = Paper.make_theme()
	var style := Paper.folder(Color("35618f"), 0.0)
	style.squared = true
	style.tape = 2
	board.add_theme_stylebox_override("panel", style)
	add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right"]:
		board.set("offset_" + side, 90 if side == "left" else -90)
	board.offset_top = 60
	board.offset_bottom = -60
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	board.add_child(column)
	var head := HBoxContainer.new()
	column.add_child(head)
	var title := Cutout.make("DEBUG F2", 36, false)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	Paper.write(_state, Paper.TYPED, 17, Paper.WHITE)
	_state.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	head.add_child(_state)
	var pages := HBoxContainer.new()
	pages.add_theme_constant_override("separation", 14)
	pages.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(pages)
	for i in Cheats.PAGES.size():
		var stack := VBoxContainer.new()
		stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		stack.size_flags_stretch_ratio = 1.0
		stack.add_theme_constant_override("separation", 7)
		pages.add_child(stack)
		var name := Label.new()
		name.text = Cheats.PAGES[i]
		Paper.write(name, Paper.title(), 24, Paper.WHITE)
		stack.add_child(name)
		for cheat in Cheats.LIST:
			if cheat[1] != i:
				continue
			var button := Button.new()
			button.text = cheat[2]
			button.alignment = HORIZONTAL_ALIGNMENT_LEFT
			button.focus_mode = Control.FOCUS_NONE
			button.clip_text = true
			stack.add_child(button)
			Paper.dress(button, Color(COLORS[i]), Paper.INK)
			Terminal.juice(button)
			button.add_theme_font_override("font", Paper.hand())
			button.add_theme_font_size_override("font_size", 20)
			button.pressed.connect(func() -> void: picked.emit(cheat[0]))
			buttons[cheat[0]] = button


func open(p_sim: GameSim) -> void:
	sim = p_sim
	visible = true


func close() -> void:
	if visible:
		visible = false
		closed.emit()


func _process(_delta: float) -> void:
	if visible and sim != null:
		_state.text = "$%d   %.0f °C   %d W   %s   %s   Blubi %d" % [int(sim.money), sim.temperature, int(sim.circuit_load()), "ON" if sim.powered else "OFF", "NET" if sim.upkeep.online else "NO NET", sim.mascot.stage]
