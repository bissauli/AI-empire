class_name Paper
extends StyleBox
## The interface is cut out of paper: torn strips, school sheets, index cards, folders and sticky notes.
## This draws one piece behind a control. The static functions make the usual ones, and the theme that joins them.

const GRAIN := preload("res://assets/paper/grain.webp")
const GRAIN_PIXELS := 512.0
const BEBAS := preload("res://assets/fonts/BebasNeue-Regular.ttf")
const SLAB := preload("res://assets/fonts/RobotoSlab-Bold.ttf")
const ROUND := preload("res://assets/fonts/Fredoka.ttf")
const TYPED := preload("res://assets/fonts/SpecialElite-Regular.ttf")
const DEKKO := preload("res://assets/fonts/Dekko-Regular.ttf")

const CREAM := Color("f1e8d2")
const WHITE := Color("fbf7ec")
const INK := Color("2b2622")
const PEN := Color("2c3f78") ## What is written by hand.
const FADED := Color("7a6d5e")
const MAROON := Color("7d1a38")
const RED := Color("c23b33")
const ORANGE := Color("df7638")
const YELLOW := Color("f0c651")
const GREEN := Color("2e7a4d")
const LEAF := Color("8cc07e")
const TEAL := Color("2f7f8f")
const BLUE := Color("3f62ae")
const PINK := Color("e2a0a8")
const FOLDER := Color("e3bf7c")
const RULE := Color("8fb3d6")

var color := CREAM
var torn := 2.6 ## How far the edge wanders, in pixels. 0 is cut with scissors.
var rim := 0.0 ## Width of the white pulp that shows along a torn edge.
var slant := 0.0 ## How crooked the corners were cut.
var shade := 0.34
var lift := Vector2(3, 4) ## Where the shadow falls.
var ruled := 0.0 ## Space between lines, or 0.
var ruled_from := 0.0
var squared := false
var margin_at := 0.0 ## The red line of a school sheet.
var holes := false
var band := 0.0 ## Height of a coloured heading.
var band_color := GREEN
var tab := 0.0 ## Width of a folder's tab, above the box.
var pin := Color.TRANSPARENT
var tape := 0 ## 1: a piece at the top. 2: one on each upper corner.
var seed := 1

static var _hand: FontVariation
static var _bold: FontVariation
static var _round: FontVariation
static var _stickers := {} ## Kept here: a picture that nobody holds is gone before it is drawn.


# --- Pieces ---

func pad(sides: float, top: float = -1.0, bottom: float = -1.0) -> Paper:
	content_margin_left = sides
	content_margin_right = sides
	content_margin_top = top if top >= 0.0 else sides
	content_margin_bottom = bottom if bottom >= 0.0 else content_margin_top
	return self


## A torn strip of coloured paper with its white edge, as for labels.
static func strip(p_color: Color = CREAM, p_seed: int = 1) -> Paper:
	var paper := Paper.new()
	paper.color = p_color
	paper.rim = 3.0
	paper.seed = p_seed
	return paper.pad(14, 7, 6)


## A page of a school notebook.
static func sheet(line: float = 28.0, from: float = 0.0, p_seed: int = 1) -> Paper:
	var paper := Paper.new()
	paper.color = WHITE
	paper.torn = 1.6
	paper.ruled = line
	paper.ruled_from = from
	paper.seed = p_seed
	return paper.pad(16, 12)


## An index card with a coloured heading.
static func card(heading: Color, height: float, p_seed: int = 1) -> Paper:
	var paper := Paper.new()
	paper.color = CREAM
	paper.torn = 0.9
	paper.slant = 2.0
	paper.band = height
	paper.band_color = heading
	paper.seed = p_seed
	return paper.pad(3)


## Cut with scissors: buttons and notes.
static func cut(p_color: Color, p_seed: int = 1) -> Paper:
	var paper := Paper.new()
	paper.color = p_color
	paper.torn = 0.0
	paper.slant = 2.5
	paper.shade = 0.3
	paper.lift = Vector2(2, 3)
	paper.seed = p_seed
	return paper.pad(12, 6)


static func folder(p_color: Color = FOLDER, p_tab: float = 190.0) -> Paper:
	var paper := Paper.new()
	paper.color = p_color
	paper.torn = 0.6
	paper.tab = p_tab
	paper.shade = 0.45
	paper.lift = Vector2(6, 8)
	return paper.pad(16)


## A wooden board, for the edges of the computer's desk.
static func plank() -> StyleBoxTexture:
	var wood := StyleBoxTexture.new()
	wood.texture = preload("res://assets/paper/wood.webp")
	wood.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	wood.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	wood.set_content_margin_all(7)
	wood.content_margin_left = 12
	wood.content_margin_right = 12
	return wood


# --- Fonts and theme ---

## Handwriting. What Dekko lacks, such as the opening question mark, comes from the round one.
static func hand() -> FontVariation:
	if _hand == null:
		_hand = FontVariation.new()
		_hand.base_font = DEKKO
		_hand.variation_embolden = 0.35
		_hand.fallbacks = [ROUND]
		_hand.spacing_top = -3
		_hand.spacing_bottom = -3
	return _hand


## The round one, thick enough to be read small.
static func rounded() -> FontVariation:
	if _round == null:
		_round = FontVariation.new()
		_round.base_font = ROUND
		_round.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 480}
	return _round


static func title() -> FontVariation:
	if _bold == null:
		_bold = FontVariation.new()
		_bold.base_font = BEBAS
		_bold.spacing_glyph = 1
	return _bold


static func write(label: Control, font: Font, size: int, ink: Color) -> void:
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", ink)


## Dresses a button as a cut-out of that colour. It lifts under the mouse and sticks when pressed.
static func dress(button: Button, p_color: Color, ink: Color) -> void:
	var p_seed := hash(p_color.to_html()) % 97 + button.get_index()
	var looks := {}
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var paper := cut(p_color, p_seed)
		match state:
			"hover":
				paper.color = p_color.lerp(Color.WHITE, 0.22)
				paper.lift = Vector2(4, 6)
			"pressed", "hover_pressed":
				paper.color = p_color.darkened(0.12)
				paper.lift = Vector2(1, 1)
			"disabled":
				paper.color = Color(p_color.lerp(Color("b9ad98"), 0.65), 0.75)
				paper.shade = 0.12
		looks[state] = paper
		button.add_theme_stylebox_override(state, paper)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for key: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(key, ink)
	button.add_theme_color_override("font_disabled_color", Color(INK, 0.45))


static func make_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font = hand()
	theme.default_font_size = 22
	theme.set_color("font_color", "Label", INK)
	for type: String in ["Button", "OptionButton", "CheckButton"]:
		var sample := Button.new()
		dress(sample, CREAM, INK)
		for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			theme.set_stylebox(state, type, sample.get_theme_stylebox(state))
		for key: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
			theme.set_color(key, type, INK)
		theme.set_color("font_disabled_color", type, Color(INK, 0.45))
		theme.set_font("font", type, title())
		theme.set_font_size("font_size", type, 22)
		sample.free()
	theme.set_color("arrow_color", "OptionButton", INK)
	theme.set_constant("modulate_arrow", "OptionButton", 1)
	var field := sheet(0.0)
	field.torn = 0.0
	field.shade = 0.0
	field.pad(12, 8)
	var outline := StyleBoxFlat.new()
	outline.bg_color = Color.TRANSPARENT
	outline.border_color = BLUE
	outline.set_border_width_all(2)
	outline.set_corner_radius_all(3)
	for type: String in ["LineEdit", "TextEdit"]:
		for state: String in ["normal", "read_only"]:
			theme.set_stylebox(state, type, field)
		theme.set_stylebox("focus", type, outline)
		theme.set_color("font_color", type, PEN)
		theme.set_color("font_readonly_color", type, Color(PEN, 0.6))
		theme.set_color("font_uneditable_color", type, Color(PEN, 0.6))
		theme.set_color("font_placeholder_color", type, Color(FADED, 0.75))
		theme.set_color("caret_color", type, MAROON)
		theme.set_color("selection_color", type, Color(YELLOW, 0.6))
	theme.set_stylebox("background", "ProgressBar", bar(Color("cfc2a6")))
	theme.set_stylebox("fill", "ProgressBar", bar(LEAF))
	theme.set_color("font_color", "ProgressBar", INK)
	theme.set_font("font", "ProgressBar", title())
	theme.set_stylebox("slider", "HSlider", bar(Color("cfc2a6"), 5.0))
	theme.set_stylebox("grabber_area", "HSlider", bar(ORANGE, 5.0))
	theme.set_stylebox("grabber_area_highlight", "HSlider", bar(ORANGE, 5.0))
	var menu := cut(WHITE)
	menu.pad(10)
	theme.set_stylebox("panel", "PopupMenu", menu)
	theme.set_stylebox("hover", "PopupMenu", bar(YELLOW))
	theme.set_color("font_color", "PopupMenu", INK)
	theme.set_color("font_hover_color", "PopupMenu", INK)
	theme.set_color("font_disabled_color", "PopupMenu", Color(INK, 0.4))
	theme.set_stylebox("scroll", "VScrollBar", bar(Color(0.35, 0.28, 0.2, 0.18), 5.0))
	for state: String in ["grabber", "grabber_highlight", "grabber_pressed"]:
		theme.set_stylebox(state, "VScrollBar", bar(Color("a08a68") if state == "grabber" else ORANGE, 5.0))
	return theme


## A flat patch, for bars and marks.
static func bar(p_color: Color, thick: float = 0.0) -> StyleBoxFlat:
	var flat := StyleBoxFlat.new()
	flat.bg_color = p_color
	flat.set_corner_radius_all(3)
	if thick > 0.0:
		flat.set_content_margin_all(thick)
	return flat


static func sticker_picture(name: String) -> Texture2D:
	if not _stickers.has(name):
		_stickers[name] = load("res://assets/paper/st_%s.webp" % name)
	return _stickers[name]


## Dark ink over a light paper and cream over a dark one.
static func ink_on(p_color: Color) -> Color:
	return INK if p_color.get_luminance() > 0.5 else CREAM


## A sticker, turned a little. It takes no room and no clicks.
static func sticker(parent: Node, name: String, at: Vector2, size: float, degrees: float = 0.0) -> TextureRect:
	var picture := TextureRect.new()
	picture.texture = sticker_picture(name)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	parent.add_child(picture)
	picture.size = Vector2.ONE * size
	picture.position = at
	picture.pivot_offset = picture.size * 0.5
	picture.rotation_degrees = degrees
	return picture


# --- Drawing ---

func _draw(item: RID, rect: Rect2) -> void:
	if rect.size.x < 6.0 or rect.size.y < 6.0:
		return
	RenderingServer.canvas_item_set_default_texture_repeat(item, RenderingServer.CANVAS_ITEM_TEXTURE_REPEAT_ENABLED)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed * 7919 + int(rect.size.x) * 31 + int(rect.size.y)
	var shape := outline(rect, rng)
	if shade > 0.0:
		_flat(item, _moved(shape, lift * 1.8), Color(0.10, 0.06, 0.03, shade * 0.35))
		_flat(item, _moved(shape, lift), Color(0.10, 0.06, 0.03, shade))
	if rim > 0.0:
		_fill(item, shape, WHITE)
		_fill(item, outline(rect.grow_individual(-rim, -rim * 0.8, -rim, -rim), rng), color)
	else:
		_fill(item, shape, color)
	var inside := rect.grow(-maxf(1.0, torn + slant * 0.5))
	if band > 0.0:
		var heading := PackedVector2Array([inside.position, Vector2(inside.end.x, inside.position.y), Vector2(inside.end.x, inside.position.y + band + slant * 0.4), Vector2(inside.position.x, inside.position.y + band)])
		_fill(item, heading, band_color)
	if squared or ruled > 0.0:
		var step := ruled if ruled > 0.0 else 18.0
		var y := inside.position.y + (ruled_from if ruled_from > 0.0 else step)
		while y < inside.end.y - 2.0:
			RenderingServer.canvas_item_add_line(item, Vector2(inside.position.x, y), Vector2(inside.end.x, y), Color(RULE, 0.55), 1.0)
			y += step
		var x := inside.position.x + step
		while squared and x < inside.end.x - 2.0:
			RenderingServer.canvas_item_add_line(item, Vector2(x, inside.position.y), Vector2(x, inside.end.y), Color(RULE, 0.4), 1.0)
			x += step
	if margin_at > 0.0:
		RenderingServer.canvas_item_add_line(item, Vector2(rect.position.x + margin_at, inside.position.y), Vector2(rect.position.x + margin_at, inside.end.y), Color(RED, 0.5), 1.5)
	if holes:
		var count := maxi(2, int(rect.size.y / 150.0))
		for i in count:
			var at := Vector2(rect.position.x + 14.0, rect.position.y + rect.size.y * (i + 0.5) / count)
			RenderingServer.canvas_item_add_circle(item, at, 6.5, Color(0.16, 0.11, 0.08, 0.8))
			RenderingServer.canvas_item_add_circle(item, at + Vector2(1.0, 1.3), 5.6, Color(0.30, 0.22, 0.16, 0.9))
	if tape == 1:
		_stick(item, Vector2(rect.get_center().x, rect.position.y), rng.randf_range(-0.08, 0.08))
	elif tape == 2:
		_stick(item, rect.position + Vector2(8, 6), -0.7)
		_stick(item, Vector2(rect.end.x - 8, rect.position.y + 6), 0.7)
	if pin.a > 0.0:
		var at := Vector2(rect.get_center().x, rect.position.y + 7.0)
		RenderingServer.canvas_item_add_circle(item, at + Vector2(4, 6), 7.0, Color(0, 0, 0, 0.28))
		RenderingServer.canvas_item_add_circle(item, at, 8.0, pin.darkened(0.25))
		RenderingServer.canvas_item_add_circle(item, at - Vector2(0.8, 1.2), 6.6, pin)
		RenderingServer.canvas_item_add_circle(item, at - Vector2(2.6, 3.0), 2.0, Color(1, 1, 1, 0.75))


## The edge of the piece, clockwise. It never folds over itself: each side wanders less than its step.
func outline(rect: Rect2, rng: RandomNumberGenerator) -> PackedVector2Array:
	var corners := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])
	var most := minf(slant, minf(rect.size.x, rect.size.y) * 0.12)
	for i in 4:
		corners[i] += Vector2(rng.randf_range(-most, most), rng.randf_range(-most, most)) * 0.6
	var shape := PackedVector2Array()
	for i in 4:
		var from := corners[i]
		var to := corners[(i + 1) % 4]
		if i == 0 and tab > 0.0:
			var wide := minf(tab, rect.size.x * 0.6)
			shape.append_array([from + Vector2(6, -22), from + Vector2(12, -28), from + Vector2(wide - 16, -28), from + Vector2(wide, 0)])
			from = from + Vector2(wide + 2.0, 0)
		if torn <= 0.0:
			shape.append(from)
			continue
		var way := (to - from).normalized()
		var side := Vector2(way.y, -way.x)
		var count := maxi(1, int(from.distance_to(to) / (6.0 if torn > 1.0 else 26.0)))
		var drift := 0.0
		for k in count:
			drift = clampf(drift + rng.randf_range(-0.8, 0.8), -1.0, 1.0)
			var away := (drift * 0.7 + rng.randf_range(-0.3, 0.3)) * torn if k > 0 else 0.0
			shape.append(from.lerp(to, (k + (rng.randf_range(-0.3, 0.3) if k > 0 else 0.0)) / count) + side * away)
	return shape


static func _moved(shape: PackedVector2Array, by: Vector2) -> PackedVector2Array:
	return Transform2D(0.0, by) * shape


static func _flat(item: RID, shape: PackedVector2Array, tint: Color) -> void:
	RenderingServer.canvas_item_add_polygon(item, shape, PackedColorArray([tint]))


static func _fill(item: RID, shape: PackedVector2Array, tint: Color) -> void:
	var places := PackedVector2Array()
	for point in shape:
		places.append(point / GRAIN_PIXELS)
	RenderingServer.canvas_item_add_polygon(item, shape, PackedColorArray([tint]), places, GRAIN.get_rid())


## A piece of masking tape.
static func _stick(item: RID, at: Vector2, turn: float) -> void:
	var place := Transform2D(turn, at)
	var shape := PackedVector2Array()
	for x: float in [-32.0, 32.0]:
		for i in 5:
			var y := (-9.0 + i * 4.5) * (1.0 if x < 0.0 else -1.0)
			shape.append(place * Vector2(x + (2.5 if i % 2 == 0 else 0.0), -y))
	_flat(item, _moved(shape, Vector2(1, 2)), Color(0, 0, 0, 0.12))
	_flat(item, shape, Color(0.93, 0.87, 0.68, 0.82))


## Folders and shadows reach out of the box.
func _get_draw_rect(rect: Rect2) -> Rect2:
	return rect.grow_individual(12, 32 if tab > 0.0 else 14, 18, 22)


func _get_minimum_size() -> Vector2:
	return Vector2.ZERO
