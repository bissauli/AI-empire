class_name AIFace
extends Control
## The player's AI as a little pixel creature: it sleeps, learns, talks and grows antennas with its level.

const BODY := [
	"....######....",
	"..##++++++##..",
	".#++++++++++#.",
	".#++++++++++#.",
	"#++++++++++++#",
	"#++++++++++++#",
	"#++++++++++++#",
	"#++++++++++++#",
	".#++++++++++#.",
	"..##########..",
	"..##......##..",
]
const INK := Color("151815")

var mood := "asleep": ## "asleep", "idle", "learning" or "happy"
	set(value):
		mood = value
		queue_redraw()
var level := 1

var _time := 0.0
var _happy_left := 0.0
var _talk_left := 0.0
var _after := "" ## The face it makes once it has finished talking.
var _after_left := 0.0


func cheer() -> void:
	_happy_left = 2.0


## Talk for that long, then look "happy" or "confused".
func say(seconds: float, then: String) -> void:
	_talk_left = seconds
	_after = then
	_after_left = 2.0


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	_happy_left -= delta
	if _talk_left > 0.0:
		_talk_left -= delta
	else:
		_after_left -= delta
	queue_redraw()


func _draw() -> void:
	var shown := "happy" if _happy_left > 0.0 and mood != "asleep" else mood
	if _talk_left > 0.0:
		shown = "talking"
	elif _after_left > 0.0:
		shown = _after
	var cell := floorf(minf(size.x / 14.0, size.y / 15.0))
	var hop := 0.0
	if shown == "happy":
		hop = -cell * float(int(_time * 6.0) % 2)
	elif shown == "idle":
		hop = -cell * float(int(_time * 1.5) % 2) * 0.5
	var origin := Vector2(floorf((size.x - cell * 14.0) * 0.5), floorf(size.y - cell * 11.0) + hop)
	var color := Color("77708c") if shown == "asleep" else Color("f2d65c") if shown == "happy" else Color("6cc07a")

	var put := func(x: float, y: float, w: float, h: float, tint: Color) -> void:
		draw_rect(Rect2(origin + Vector2(x, y) * cell, Vector2(w, h) * cell), tint)
	for y in BODY.size():
		for x in 14:
			var mark: String = BODY[y][x]
			if mark != ".":
				put.call(x, y, 1, 1, INK if mark == "#" else color)
	put.call(3, 2, 2, 1, color.lightened(0.45))
	# One antenna per level.
	for i in mini(level, 4):
		var x: int = [6, 3, 10, 8][i]
		put.call(x, -2, 1, 2, INK)
		put.call(x, -3, 1, 1, color if int(_time * 3.0 + i) % 3 else Paper.ORANGE)

	var blink := fmod(_time, 3.7) > 3.55
	for x: int in [3, 9]:
		if shown in ["asleep", "learning"] or blink:
			put.call(x, 5, 2, 1, INK)
		elif shown == "happy":
			put.call(x, 4, 2, 1, INK)
			put.call(x - 0.5, 5, 0.5, 1, INK)
			put.call(x + 2, 5, 0.5, 1, INK)
		else:
			put.call(x, 4, 2, 2, INK)
			put.call(x, 4, 1, 1, Color.WHITE)
	if shown == "happy":
		put.call(5, 6, 4, 2, INK)
		put.call(6, 7, 2, 1, Color("d0564a"))
	elif shown == "learning":
		put.call(6, 7, 2, 1 + int(_time * 6.0) % 2, INK)
	elif shown == "talking":
		put.call(5, 6, 4, 1 + int(_time * 10.0) % 3, INK)
	elif shown == "confused":
		for i in 6:
			put.call(4 + i, 7 + i % 2 * 0.6, 1, 0.6, INK)
		draw_string(get_theme_default_font(), origin + Vector2(12.0, 1.0) * cell, "?", HORIZONTAL_ALIGNMENT_LEFT, -1, int(cell * 4.0), Paper.MAROON)
	else:
		put.call(6, 7, 2, 1, INK)
	if shown == "asleep":
		draw_string(get_theme_default_font(), origin + Vector2(12.0, 0.5) * cell, "zZ", HORIZONTAL_ALIGNMENT_LEFT, -1, int(cell * 2.5), Paper.PEN)
