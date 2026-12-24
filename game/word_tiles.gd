class_name WordTiles
extends HFlowContainer
## A sentence as tiles. The two it is looking at glow, and the next one is an empty slot.

const PLAYER := Color("e6e2d3")
const MACHINE := Color("7fd36b")
const UNKNOWN := Color("f06a5a")
const LOOKING := Color("f2d65c")


func _init() -> void:
	add_theme_constant_override("h_separation", 6)
	add_theme_constant_override("v_separation", 6)


## `colors` gives each word its own. `slot` adds the empty tile the next word will land in.
func show_words(words: Array, colors: Array, slot: bool) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	for i in words.size():
		_tile(words[i], colors[i], slot and i >= words.size() - 2)
	if slot:
		_tile("  ?  ", Color("2b312f"), false, LOOKING)


func _tile(text: String, color: Color, glow: bool, ink: Color = Color("151815")) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_content_margin_all(6)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.border_color = LOOKING if glow else Color("151815")
	style.set_border_width_all(4 if glow else 2)
	var tile := Label.new()
	tile.text = text
	tile.add_theme_font_size_override("font_size", 28)
	tile.add_theme_color_override("font_color", ink)
	tile.add_theme_stylebox_override("normal", style)
	add_child(tile)
