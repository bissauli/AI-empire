class_name Celebration
extends Control
## Good news: a banner that drops in while coins burst out of it. Never blocks the mouse.

const TIME := 2.6

var font: Font
var _title := ""
var _detail := ""
var _left := 0.0
var _coins: Array[Dictionary] = [] ## {at, speed}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_news(title: String, detail: String) -> void:
	_title = title
	_detail = detail
	_left = TIME
	_coins.clear()
	for i in 46:
		_coins.append({"at": Vector2(size.x * 0.5 + randf_range(-200, 200), size.y * 0.42), "speed": Vector2(randf_range(-330, 330), randf_range(-620, -180))})
	Sfx.play("done", -2.0)


func _process(delta: float) -> void:
	if _left <= 0.0:
		return
	_left -= delta
	for coin in _coins:
		coin.speed.y += 900.0 * delta
		coin.at += coin.speed * delta
	queue_redraw()


func _draw() -> void:
	if _left <= 0.0:
		return
	var alpha := clampf(_left / 0.4, 0.0, 1.0)
	var drop := 1.0 - pow(1.0 - clampf((TIME - _left) / 0.25, 0.0, 1.0), 3.0)
	for coin in _coins:
		var at: Vector2 = (coin.at as Vector2).floor()
		draw_rect(Rect2(at, Vector2(12, 12)), Color(0.55, 0.4, 0.05, alpha))
		draw_rect(Rect2(at + Vector2(2, 2), Vector2(8, 8)), Color(0.98, 0.83, 0.3, alpha))
		draw_rect(Rect2(at + Vector2(3, 3), Vector2(3, 3)), Color(1, 1, 1, alpha))
	var box := Rect2(size.x * 0.5 - 340, lerpf(-150.0, size.y * 0.36, drop), 680, 130)
	draw_rect(Rect2(box.position + Vector2(10, 10), box.size), Color(0, 0, 0, 0.45 * alpha))
	draw_rect(box, Color(0.11, 0.125, 0.12, alpha))
	draw_rect(box, Color(0.95, 0.84, 0.36, alpha), false, 6.0)
	draw_string(font, box.position + Vector2(0, 62), _title, HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 46, Color(0.95, 0.84, 0.36, alpha))
	draw_string(get_theme_default_font(), box.position + Vector2(0, 104), _detail, HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 22, Color(0.9, 0.89, 0.82, alpha))
