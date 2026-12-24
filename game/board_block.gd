class_name BoardBlock
extends PanelContainer
## One block on the workbench: a coloured title strip to drag it by, and whatever goes inside.

var body := VBoxContainer.new()
var in_side: Side = SIDE_LEFT
var out_side: Side = SIDE_RIGHT
var active := false ## Data is going through: the lamp blinks.

var _held := false
var _lamp := Control.new()


func setup(title: String, color: Color) -> void:
	var style := Paper.card(color, 40.0, title.length())
	style.pin = Paper.RED if color != Color(Paper.RED) else Paper.YELLOW
	style.lift = Vector2(5, 7)
	add_theme_stylebox_override("panel", style)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	add_child(column)
	var strip := PanelContainer.new()
	var over := StyleBoxEmpty.new()
	over.content_margin_left = 14
	over.content_margin_right = 12
	over.content_margin_top = 4
	over.content_margin_bottom = 4
	strip.add_theme_stylebox_override("panel", over)
	strip.mouse_default_cursor_shape = Control.CURSOR_MOVE
	strip.gui_input.connect(_drag)
	column.add_child(strip)
	var row := HBoxContainer.new()
	strip.add_child(row)
	var label := Label.new()
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.text = title
	Paper.write(label, Paper.title(), 25, Paper.ink_on(color))
	row.add_child(label)
	_lamp.custom_minimum_size = Vector2(16, 16)
	_lamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lamp.draw.connect(_draw_lamp)
	row.add_child(_lamp)

	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 8)
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(margin)
	body.add_theme_constant_override("separation", 5)
	margin.add_child(body)


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		_lamp.queue_redraw()


func _draw_lamp() -> void:
	var lit := active and Time.get_ticks_msec() % 500 < 320
	_lamp.draw_circle(Vector2(8, 16), 7.0, Color(Paper.INK, 0.55))
	_lamp.draw_circle(Vector2(8, 16), 5.0, Color("b6ff8a") if lit else Color(Paper.INK, 0.5))


## Where the cable socket sits, just outside the given side.
func port(side: Side) -> Vector2:
	match side:
		SIDE_LEFT:
			return Vector2(-10, size.y * 0.5)
		SIDE_RIGHT:
			return Vector2(size.x + 8, size.y * 0.5)
		SIDE_TOP:
			return Vector2(size.x * 0.5, -10)
	return Vector2(size.x * 0.5, size.y + 8)


func _drag(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_held = event.pressed
		if _held:
			move_to_front()
	elif event is InputEventMouseMotion and _held:
		var area: Vector2 = (get_parent() as Control).size
		position = (position + event.relative).clamp(Vector2(14, 14), (area - size - Vector2(14, 14)).max(Vector2(14, 14)))
