class_name Crowd
extends Control
## The people using the AI, one little figure each, shuffling about.

const COLORS := [Color("d99aa8"), Color("e0a458"), Color("7fd36b"), Color("8ab4e8"), Color("f2d65c"), Color("c9a6e8")]
const MOST := 48

var users := 0
var _time := 0.0


func _process(delta: float) -> void:
	if is_visible_in_tree():
		_time += delta
		queue_redraw()


func _draw() -> void:
	if users <= 0:
		draw_string(get_theme_default_font(), Vector2(0, size.y * 0.6), Lang.t("nobody is here yet"), HORIZONTAL_ALIGNMENT_CENTER, size.x, 20, Color("6f776d"))
		return
	for i in mini(users, MOST):
		var at := Vector2((i % 12) * size.x / 12.0 + 4.0, (i / 12) * 24.0 + 2.0)
		at.y += 2.0 if int(_time * 2.0 + i * 0.7) % 3 == 0 else 0.0
		var color: Color = COLORS[(i * 5) % COLORS.size()]
		draw_rect(Rect2(at + Vector2(4, 0), Vector2(8, 7)), color)
		draw_rect(Rect2(at + Vector2(2, 8), Vector2(12, 9)), color.darkened(0.3))
		draw_rect(Rect2(at + Vector2(3, 17), Vector2(4, 4)), color.darkened(0.5))
		draw_rect(Rect2(at + Vector2(9, 17), Vector2(4, 4)), color.darkened(0.5))
