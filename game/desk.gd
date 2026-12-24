class_name Desk
extends Control
## The cork board under everything, with a few stickers.

const CORK := preload("res://assets/paper/cork.webp")
const STUCK := [["fish", 0.03, 0.13, 74.0, -0.3], ["star", 0.497, 0.12, 66.0, 0.2], ["paw", 0.965, 0.9, 70.0, 0.25], ["flower", 0.03, 0.9, 72.0, -0.15], ["cat", 0.968, 0.13, 74.0, 0.12]]


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func _draw() -> void:
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	draw_texture_rect(CORK, Rect2(Vector2.ZERO, size), true)
	# Lamp light falls off towards the edges.
	for i in 16:
		draw_rect(Rect2(Vector2.ZERO, size).grow(-i * 7.0), Color(0.12, 0.06, 0.02, 0.04), false, 8.0)
	for place: Array in STUCK:
		var picture: Texture2D = Paper.sticker_picture(place[0])
		draw_set_transform(Vector2(size.x * place[1], size.y * place[2]), place[4])
		draw_texture_rect(picture, Rect2(Vector2.ONE * -0.5 * place[3], Vector2.ONE * place[3]), false)
	draw_set_transform(Vector2.ZERO)
