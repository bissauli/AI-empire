class_name WordMap
extends Control
## The roads out of the last word, two words deep. The thicker the road, the surer the AI is of it, and the
## lit one is the one it will walk. Click a word to take that road yourself.

signal picked(words: Array)
signal pointed(words: Array) ## The road under the mouse, or [] when it leaves.

const ROW := 46.0 ## Between words, when there is room.
const TIGHT := 36.0
const LIT := Color("6fb07c")
const DULL := Color("a99a82")
const BOX := Paper.CREAM
const INK := Paper.INK
const LOST := Paper.RED

var _root := ""
var _lost := false
var _roads: Array = [] ## [word, odds, [[word, odds], ...]], likeliest first.
var _way: Array = [] ## The words it will take.
var _hover: Array = []
var _row := ROW
var _boxes: Array = [] ## [rect, road]


func _init() -> void:
	custom_minimum_size.y = TIGHT * 6.0
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	size_flags_stretch_ratio = 4.0
	mouse_exited.connect(_point.bind([]))


## `words` are the ones on the table; `way` is the road it will take, if already known.
func show_from(model: TextModel, words: Array, way: Array = []) -> void:
	var text := " ".join(words)
	_root = words.back() if not words.is_empty() else ""
	_lost = model != null and _root != "" and not model.knows(_root)
	_roads = []
	_way = way
	_hover = []
	if model != null and not _lost:
		for first: Array in model.next_words(text):
			var then: Array = [] if first[0] == "." else model.next_words("%s %s" % [text, first[0]], 2)
			_roads.append([first[0], first[1], then])
	if _way.is_empty() and not _roads.is_empty():
		_way = [_roads[0][0]]
		if not (_roads[0][2] as Array).is_empty():
			_way.append(_roads[0][2][0][0])
	queue_redraw()


func _draw() -> void:
	_boxes.clear()
	_row = clampf(size.y / 6.0, TIGHT, ROW)
	var middle := size.y * 0.5
	var start := _box(Vector2(0, middle), _root if _root != "" else ">", LOST if _lost else BOX, [])
	if _lost:
		# No road starts at a word it never read.
		draw_dashed_line(Vector2(start.end.x, middle), Vector2(size.x * 0.45, middle), LOST, 4.0, 10.0)
		_text(Vector2(size.x * 0.45 + 16, middle + 14), "?", 48, LOST)
		return
	var column := size.x / 3.0
	var leaves := 0
	for road: Array in _roads:
		leaves += maxi((road[2] as Array).size(), 1)
	var y := middle - leaves * _row * 0.5 + _row * 0.5
	for road: Array in _roads:
		var rows := maxi((road[2] as Array).size(), 1)
		var at := Vector2(column, y + (rows - 1) * _row * 0.5)
		var first := _step(start, at, road[0], road[1], [road[0]])
		for i in (road[2] as Array).size():
			var then: Array = road[2][i]
			_step(first, Vector2(column * 2.1, y + i * _row), then[0], then[1], [road[0], then[0]])
		y += rows * _row


## One stretch of road and the word at its end.
func _step(from: Rect2, at: Vector2, word: String, odds: float, road: Array) -> Rect2:
	var lit := _starts(_hover, road) if not _hover.is_empty() else _starts(_way, road)
	var color := LIT if lit else DULL
	color.a = 1.0 if lit else clampf(0.3 + odds, 0.3, 0.8)
	var begin := Vector2(from.end.x, from.get_center().y)
	var bend := (at.x - begin.x) * 0.5
	var points := PackedVector2Array()
	for i in 17:
		points.append(begin.bezier_interpolate(begin + Vector2(bend, 0), at - Vector2(bend, 0), at, i / 16.0))
	draw_polyline(points, color, 2.0 + 16.0 * odds)
	var rect := _box(at, word, LIT if lit else BOX.darkened(0.25 if odds < 0.15 else 0.0), road)
	_text(Vector2(rect.end.x + 4, at.y - 6), "%d%%" % roundi(odds * 100.0), 18, Color(Paper.FADED if not lit else Paper.GREEN, 1.0))
	return rect


func _starts(whole: Array, part: Array) -> bool:
	return whole.size() >= part.size() and whole.slice(0, part.size()) == part


## A word tile whose left edge is at `at`; "." is a stop sign.
func _box(at: Vector2, word: String, color: Color, road: Array) -> Rect2:
	var font := get_theme_default_font()
	var width := 30.0 if word == "." else font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x + 20.0
	var rect := Rect2(at.x, at.y - 17, width, 34)
	draw_rect(Rect2(rect.position + Vector2(2, 3), rect.size), Color(0.1, 0.06, 0.03, 0.3))
	draw_rect(rect.grow(1.5), Paper.WHITE)
	draw_rect(rect, color)
	if word == ".":
		draw_rect(rect.grow(-9), LOST)
	else:
		_text(Vector2(at.x + 10, at.y + 8), word, 26, INK)
	if not road.is_empty():
		_boxes.append([rect, road])
	return rect


func _text(at: Vector2, text: String, size_px: int, color: Color) -> void:
	draw_string(get_theme_default_font(), at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, color)


func _under(at: Vector2) -> Array:
	for box: Array in _boxes:
		if (box[0] as Rect2).grow(4).has_point(at):
			return box[1]
	return []


func _point(road: Array) -> void:
	if road == _hover:
		return
	_hover = road
	mouse_default_cursor_shape = CURSOR_ARROW if road.is_empty() else CURSOR_POINTING_HAND
	queue_redraw()
	pointed.emit(road)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_point(_under(event.position))
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var road := _under(event.position).filter(func(word: String) -> bool: return word != ".")
		if not road.is_empty():
			picked.emit(road)
