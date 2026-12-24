class_name Cutout
extends Control
## A title made of letters cut out of magazines. It shivers a few times a second, like stop motion.

const PAIRS: Array[Array] = [ ## Paper and ink of each letter.
	["7d1a38", "f4dfc8"], ["f0d272", "2b2622"], ["df7638", "f7ead2"], ["f3e6cd", "c2512c"], ["3f62ae", "f0c651"], ["f0c651", "7d1a38"],
	["24433f", "8fe0c0"], ["f3e6cd", "2b2622"], ["5a4b7a", "fbf3e2"], ["f0b46a", "7d1a38"], ["2e7a4d", "f7ead2"], ["f3e6cd", "3f62ae"],
]
const BEAT := 0.34 ## Seconds between shivers.

var text := "":
	set(value):
		if value != text:
			text = value
			_lay_out()
var letter := 44 ## Size of the letters.
var centred := true
var lively := true
var _tiles: Array[Dictionary] = [] ## {char, font, size, box, colors, turn, seed}
var _wide := 0.0
var _wait := 0.0
var _beat := 0


static func make(p_text: String, p_letter: int, p_centred: bool = true) -> Cutout:
	var made := Cutout.new()
	made.letter = p_letter
	made.centred = p_centred
	made.text = p_text
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return made


func _lay_out() -> void:
	_tiles.clear()
	var fonts: Array[Font] = [Paper.BEBAS, Paper.SLAB, Paper.ROUND, Paper.BEBAS, Paper.TYPED, Paper.SLAB]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(text)
	var x := 0.0
	var last := -1
	for i in text.length():
		var sign := text[i]
		if sign == " ":
			x += letter * 0.42
			continue
		var pick := rng.randi_range(0, PAIRS.size() - 1)
		if pick == last:
			pick = (pick + 5) % PAIRS.size()
		last = pick
		var font := fonts[rng.randi_range(0, fonts.size() - 1)]
		if rng.randf() < 0.3 and i > 0:
			sign = sign.to_lower()
		var size := int(letter * rng.randf_range(0.92, 1.12) * (1.12 if font == Paper.BEBAS else 0.92))
		var ink := font.get_string_size(sign, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var box := Vector2(ink + letter * 0.34, letter * rng.randf_range(1.12, 1.32))
		_tiles.append({"char": sign, "font": font, "size": size, "box": box, "ink": ink, "pair": PAIRS[pick], "turn": rng.randf_range(-0.10, 0.10), "seed": rng.randi_range(1, 900), "x": x + box.x * 0.5, "y": rng.randf_range(-0.07, 0.07) * letter})
		x += box.x - letter * 0.03
	_wide = x
	custom_minimum_size = Vector2(_wide + 8.0, letter * 1.6)
	queue_redraw()


func _process(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0 and lively and is_visible_in_tree():
		_wait = BEAT
		_beat += 1
		queue_redraw()


func _draw() -> void:
	var fit := minf(1.0, size.x / maxf(_wide, 1.0)) if size.x > 0.0 else 1.0
	var from := Vector2((size.x - _wide * fit) * 0.5 if centred else 4.0, size.y * 0.5)
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	var paper := Paper.new()
	paper.torn = 1.4
	paper.slant = letter * 0.07
	for i in _tiles.size():
		var tile := _tiles[i]
		var rng := RandomNumberGenerator.new()
		rng.seed = int(tile.seed)
		var shiver := sin(float(_beat * 13 + i * 29)) * 0.025
		var box: Vector2 = tile.box
		draw_set_transform(from + Vector2(tile.x, tile.y) * fit, float(tile.turn) + shiver, Vector2.ONE * fit)
		var shape := paper.outline(Rect2(-box * 0.5, box), rng)
		draw_colored_polygon(Transform2D(0.0, Vector2(2, 4)) * shape, Color(0.08, 0.05, 0.03, 0.38))
		_piece(shape, Paper.WHITE)
		_piece(paper.outline(Rect2(-box * 0.5, box).grow(-maxf(2.0, letter * 0.05)), rng), Color(tile.pair[0]))
		var font: Font = tile.font
		var rise := (font.get_ascent(tile.size) - font.get_descent(tile.size)) * 0.5
		draw_string(font, Vector2(-float(tile.ink) * 0.5, rise), tile.char, HORIZONTAL_ALIGNMENT_LEFT, -1, tile.size, Color(tile.pair[1]))
	draw_set_transform(Vector2.ZERO)


func _piece(shape: PackedVector2Array, tint: Color) -> void:
	var places := PackedVector2Array()
	for point in shape:
		places.append(point / Paper.GRAIN_PIXELS + Vector2(0.4, 0.4))
	draw_colored_polygon(shape, tint, places, Paper.GRAIN)
