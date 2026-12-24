class_name Boot
extends Control
## The old tube warming up when the player sits down: a line of light, a few boot lines, then the desk.
## A click skips it.

signal finished

const OPEN := 0.28 ## Seconds for the picture to open from a line.
const TEXT := 1.15 ## Until then the boot lines are typed.
const END := 1.4 ## The screen has faded into the desk.
const BACK := Color("0c100d")
const GREEN := Color("7fd36b")

var font: Font
var _lines: Array[String] = []
var _time := END


func start(lines: Array[String]) -> void:
	_lines = lines
	_time = 0.0
	visible = true
	queue_redraw()


func stop() -> void:
	_time = END
	visible = false


func _process(delta: float) -> void:
	if not visible:
		return
	# The first frame after opening can be slow, and must not eat the animation.
	_time += minf(delta, 0.05)
	queue_redraw()
	if _time >= END:
		_finish()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		accept_event()
		_finish()


func _finish() -> void:
	stop()
	finished.emit()


func _draw() -> void:
	var fade := clampf((END - _time) / (END - TEXT), 0.0, 1.0)
	var middle := size.y * 0.5
	if _time < OPEN:
		draw_rect(Rect2(Vector2.ZERO, size), Color.BLACK)
		# First the dot stretches into a line, then the line opens up.
		var wide := size.x * clampf(_time / (OPEN * 0.45), 0.02, 1.0)
		var tall := maxf(4.0, size.y * pow(clampf((_time - OPEN * 0.45) / (OPEN * 0.55), 0.0, 1.0), 2.0))
		draw_rect(Rect2((size.x - wide) * 0.5, middle - tall * 0.5, wide, tall), Color("d8ffd0"))
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(BACK, fade))
	var typed := int((_time - OPEN) * 110.0)
	var y := middle - _lines.size() * 20.0
	for line in _lines:
		var shown := line.left(maxi(typed, 0))
		if typed > 0 and typed < line.length():
			shown += "_"
		draw_string(font, Vector2(size.x * 0.5 - 220.0, y), shown, HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Color(GREEN, fade))
		typed -= line.length()
		y += 42.0
	for row in range(0, int(size.y), 4):
		draw_rect(Rect2(0, row, size.x, 1), Color(0, 0, 0, 0.35 * fade))
	# The bright flash of the tube dies down.
	var flash := clampf(1.0 - (_time - OPEN) / 0.18, 0.0, 1.0)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.85, 1.0, 0.82, flash))
