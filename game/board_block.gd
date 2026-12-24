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
	var style := StyleBoxFlat.new()
	style.bg_color = Color("1c201f")
	style.border_color = color
	style.set_border_width_all(3)
	style.set_content_margin_all(3)
	style.shadow_color = Color(0, 0, 0, 0.45)
	style.shadow_size = 1
	style.shadow_offset = Vector2(8, 8)
	add_theme_stylebox_override("panel", style)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	add_child(column)
	var strip := PanelContainer.new()
	var strip_style := StyleBoxFlat.new()
	strip_style.bg_color = color
	strip_style.set_content_margin_all(5)
	strip_style.content_margin_left = 10
	strip.add_theme_stylebox_override("panel", strip_style)
	strip.mouse_default_cursor_shape = Control.CURSOR_MOVE
	strip.gui_input.connect(_drag)
	column.add_child(strip)
	var row := HBoxContainer.new()
	strip.add_child(row)
	var label := Label.new()
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.text = title
	label.add_theme_color_override("font_color", Color("1c201f"))
	label.add_theme_font_size_override("font_size", 18)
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
	_lamp.draw_rect(Rect2(0, 1, 14, 14), Color("151815"))
	_lamp.draw_rect(Rect2(3, 4, 8, 8), Color("8dff6a") if lit else Color("5a2a26"))
	if lit:
		_lamp.draw_rect(Rect2(3, 4, 3, 3), Color.WHITE)


## Screws in the corners of the casing.
func _draw() -> void:
	for corner: Vector2 in [Vector2(5, 40), Vector2(size.x - 12, 40), Vector2(5, size.y - 12), Vector2(size.x - 12, size.y - 12)]:
		draw_rect(Rect2(corner, Vector2(7, 7)), Color("8d8478"))
		draw_line(corner + Vector2(1, 1), corner + Vector2(6, 6), Color("3a342d"), 2.0)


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
