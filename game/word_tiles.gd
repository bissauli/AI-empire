class_name WordTiles
extends HFlowContainer
## A sentence as tiles. The two it is looking at glow, and the next one is an empty slot.

const PLAYER := Paper.CREAM
const MACHINE := Paper.LEAF
const UNKNOWN := Color("ee9a8c")
const LOOKING := Paper.ORANGE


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
		_tile("  ?  ", Paper.WHITE, false, LOOKING)


func _tile(text: String, color: Color, glow: bool, ink: Color = Paper.INK) -> void:
	var style := Paper.strip(color, text.length() + get_child_count())
	style.pad(10, 6, 5)
	if glow:
		style.pin = LOOKING
	var tile := Label.new()
	tile.text = text
	tile.add_theme_font_size_override("font_size", 26)
	tile.add_theme_color_override("font_color", ink)
	tile.add_theme_stylebox_override("normal", style)
	add_child(tile)
