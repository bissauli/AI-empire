class_name Celebration
extends Control
## Good news: a banner of cut-out letters that drops in while stickers burst out of it. Never blocks the mouse.

const TIME := 2.6

const FLYING := ["star", "coin", "heart", "flower", "chip"]

var _letters := Cutout.make("", 62)
var _note := PanelContainer.new()
var _words := Label.new()
var _left := 0.0
var _coins: Array[Dictionary] = [] ## {at, speed}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_note.add_theme_stylebox_override("panel", Paper.strip(Paper.CREAM, 8))
	_note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Paper.write(_words, Paper.hand(), 28, Paper.MAROON)
	_words.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_note.add_child(_words)
	add_child(_note)
	add_child(_letters)
	_letters.visible = false
	_note.visible = false


func show_news(title: String, detail: String) -> void:
	_letters.text = title
	_words.text = detail
	_note.reset_size()
	_left = TIME
	_coins.clear()
	for i in 26:
		_coins.append({"at": Vector2(size.x * 0.5 + randf_range(-200, 200), size.y * 0.42), "kind": FLYING[i % FLYING.size()], "turn": randf_range(-3.0, 3.0), "speed": Vector2(randf_range(-330, 330), randf_range(-620, -180))})
	Sfx.play("done", -2.0)


func _process(delta: float) -> void:
	if _left <= 0.0:
		return
	_left -= delta
	for coin in _coins:
		coin.speed.y += 900.0 * delta
		coin.at += coin.speed * delta
	_letters.visible = _left > 0.0
	_note.visible = _left > 0.0
	queue_redraw()


func _draw() -> void:
	if _left <= 0.0:
		return
	var alpha := clampf(_left / 0.4, 0.0, 1.0)
	var drop := 1.0 - pow(1.0 - clampf((TIME - _left) / 0.25, 0.0, 1.0), 3.0)
	var middle := lerpf(-150.0, size.y * 0.40, drop)
	_letters.size = Vector2(minf(size.x - 60.0, 900.0), 100)
	_letters.position = Vector2((size.x - _letters.size.x) * 0.5, middle - 70.0)
	_note.position = Vector2((size.x - _note.size.x) * 0.5, middle + 28.0)
	_letters.modulate.a = alpha
	_note.modulate.a = alpha
	for coin in _coins:
		draw_set_transform(coin.at, float(coin.turn) * (TIME - _left))
		draw_texture_rect(Paper.sticker_picture(coin.kind), Rect2(-22, -22, 44, 44), false, Color(1, 1, 1, alpha))
	draw_set_transform(Vector2.ZERO)
