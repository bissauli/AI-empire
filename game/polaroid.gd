class_name Polaroid
extends Control
## An instant photo of one of the girls, a bit crooked, with her name written underneath.

const BLUBI := "blubi"

var _photo: Texture2D
var _name := ""
var _tilt := -0.06


static func make(side: float, tilt: float = -0.06) -> Polaroid:
	var made := Polaroid.new()
	made.custom_minimum_size = Vector2(side, side * 1.2)
	made.size = made.custom_minimum_size
	made._tilt = tilt
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return made


## `mood` is "calm", "happy" or "sad". `who` is a role or "blubi".
func show_photo(who: String, mood: String, name: String) -> void:
	var path := "res://assets/portraits/%s_%s.webp" % [who, mood]
	_photo = load(path) if ResourceLoader.exists(path) else null
	_name = name
	queue_redraw()


func _draw() -> void:
	var side := size.x
	var box := Vector2(side, side * 1.2)
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	draw_set_transform(size * 0.5, _tilt)
	draw_rect(Rect2(-box * 0.5 + Vector2(5, 7), box), Color(0.08, 0.05, 0.03, 0.18))
	draw_rect(Rect2(-box * 0.5 + Vector2(3, 4), box), Color(0.08, 0.05, 0.03, 0.34))
	draw_texture_rect_region(Paper.GRAIN, Rect2(-box * 0.5, box), Rect2(Vector2.ZERO, box), Paper.WHITE)
	var edge := side * 0.065
	var window := Rect2(-box * 0.5 + Vector2(edge, edge), Vector2(side - edge * 2.0, side - edge * 1.6))
	if _photo != null:
		draw_texture_rect(_photo, window, false)
	draw_rect(window, Color(0.1, 0.07, 0.04, 0.35), false, 1.0)
	var font := Paper.hand()
	var tall := int(side * 0.17)
	draw_string(font, Vector2(-side * 0.5, box.y * 0.5 - side * 0.055), _name, HORIZONTAL_ALIGNMENT_CENTER, side, tall, Paper.INK)
	draw_set_transform(Vector2.ZERO)
