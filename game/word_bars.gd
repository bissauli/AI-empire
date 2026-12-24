class_name WordBars
extends VBoxContainer
## The words that could come next, each with a bar as long as the AI is sure of it.

signal picked(word: String)

const ROWS := 3

var _rows: Array[Button] = []


func _init() -> void:
	add_theme_constant_override("separation", 5)
	for i in ROWS:
		var row := Button.new()
		row.custom_minimum_size.y = 34
		row.focus_mode = Control.FOCUS_NONE
		for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			row.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		row.draw.connect(_draw_row.bind(row))
		row.pressed.connect(func() -> void:
			var word: String = row.get_meta("word", "")
			if word != "" and word != ".":
				picked.emit(word))
		row.mouse_entered.connect(row.queue_redraw)
		row.mouse_exited.connect(row.queue_redraw)
		add_child(row)
		_rows.append(row)


## `items` is [word, probability], best first. `good` is drawn green and `bad` red.
func show_odds(items: Array, good: String = "", bad: String = "") -> void:
	for i in ROWS:
		var row := _rows[i]
		var has := i < items.size()
		row.set_meta("word", str(items[i][0]) if has else "")
		row.set_meta("odds", float(items[i][1]) if has else 0.0)
		row.set_meta("color", Color("7fd36b") if has and items[i][0] == good else Color("f06a5a") if has and items[i][0] == bad else Color("8a948c"))
		row.queue_redraw()


func _draw_row(row: Button) -> void:
	var word: String = row.get_meta("word", "")
	if word == "":
		return
	var odds: float = row.get_meta("odds")
	var color: Color = row.get_meta("color")
	var font := row.get_theme_default_font()
	var hover := row.is_hovered() and word != "."
	row.draw_rect(Rect2(Vector2.ZERO, row.size), Color("303835") if hover else Color("0f1211"))
	row.draw_rect(Rect2(0, 0, maxf(4.0, row.size.x * odds), row.size.y), Color(color, 0.45))
	row.draw_rect(Rect2(0, 0, 5, row.size.y), color)
	row.draw_string(font, Vector2(14, 25), word, HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color("e6e2d3"))
	row.draw_string(font, Vector2(0, 25), "%d%%" % roundi(odds * 100.0), HORIZONTAL_ALIGNMENT_RIGHT, row.size.x - 10, 26, Color("e6e2d3"))
