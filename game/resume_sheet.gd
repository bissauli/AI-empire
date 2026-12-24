class_name ResumeSheet
extends PanelContainer
## The résumé of one candidate, on her own kind of paper, with her own writing, order and doodles.
## The team page and the interview show the same one. What she improved since the last visit is marked.

const TITLES := ["studies", "jobs", "about", "good", "bad", "wage"]
const LOOKS := { ## look -> paper, ink, colour of the titles, order of the parts, sizes of the text
	"grease": {"paper": "f7efdc", "ink": "2c3f78", "head": "c2412f", "order": [2, 1, 0, 3, 4, 5], "size": 22},
	"hazard": {"paper": "f6dc7e", "ink": "2b2622", "head": "2b2622", "order": [2, 0, 1, 3, 4, 5], "size": 17},
	"flowers": {"paper": "fbe6e4", "ink": "5a4668", "head": "b04e74", "order": [2, 0, 1, 3, 4, 5], "size": 22},
	"redpen": {"paper": "fbf7ec", "ink": "2b2622", "head": "2b2622", "order": [0, 1, 2, 3, 4, 5], "size": 17},
	"printout": {"paper": "eef4e6", "ink": "24503a", "head": "17352a", "order": [2, 1, 0, 3, 4, 5], "size": 21},
	"frost": {"paper": "e2eff6", "ink": "2d4a66", "head": "2f6f96", "order": [2, 1, 0, 3, 4, 5], "size": 18},
	"stickers": {"paper": "d9f3e6", "ink": "7a2f63", "head": "c4357e", "order": [2, 1, 0, 3, 4, 5], "size": 18},
	"blueprint": {"paper": "2f5488", "ink": "eef4fb", "head": "ffffff", "order": [0, 1, 2, 3, 4, 5], "size": 16},
}
const STICKERS := { ## look -> [picture, how far from the right edge, how far down (negative: from the bottom), size, degrees]
	"grease": [["bolt", 74, 14, 58, 18.0], ["bolt", 30, -28, 34, -30.0], ["chip", 18, 420, 34, 12.0]],
	"hazard": [["bolt", 82, 40, 62, -8.0]],
	"flowers": [["flower", 78, 12, 64, 14.0], ["flower", 18, 330, 32, -20.0], ["flower", 32, -28, 38, 30.0]],
	"frost": [["fish", 80, 16, 62, -10.0]],
	"stickers": [["cat", 96, 10, 84, 10.0], ["heart", 18, 210, 33, -14.0], ["star", 18, 380, 34, 18.0], ["paw", 18, 560, 32, 24.0], ["heart", 32, -30, 38, 12.0]],
}

var role := ""
var _key := "" ## What is written now, so as not to write it again.
var _doodles := Control.new()
var _look := {}
var _style := ""


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	_doodles.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_doodles.draw.connect(_scribble)


func show_role(p_role: String, sim: GameSim) -> void:
	var key := "%s|%s|%s" % [p_role, str(sim.crew.better.get(p_role, [])), Lang.code]
	if key == _key:
		return
	_key = key
	role = p_role
	var page := Hiring.resume(role)
	var who: Dictionary = Crew.ROLES[role]
	_style = page.look
	_look = LOOKS[_style]
	for child in get_children():
		remove_child(child)
		if child != _doodles:
			child.queue_free()
	add_theme_stylebox_override("panel", _paper())
	add_child(_doodles)
	for child in _doodles.get_children():
		child.queue_free()
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 5)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(column)

	var top := HBoxContainer.new()
	column.add_child(top)
	var heading := _line(Lang.t(page.heading), _title_font(), _title_size() + 5, Color(_look.head), top)
	if _style == "redpen":
		heading.draw.connect(func() -> void: _wave(heading, Vector2(0, heading.size.y - 1), heading.size.x * 0.6))
	var room := Control.new() # For the sticker of the corner.
	room.custom_minimum_size.x = 60
	top.add_child(room)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	column.add_child(head)
	var photo := Polaroid.make(104.0, -0.05)
	photo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	photo.show_photo(role, "happy" if sim.crew.better.has(role) else "calm", who.name)
	head.add_child(photo)
	var names := VBoxContainer.new()
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	names.add_theme_constant_override("separation", 4)
	head.add_child(names)
	_line(Lang.t("%s, %d years old. %s.", [who.name, int(page.age), Lang.t(who.title)]), _font(), int(_look.size) + 2, Color(_look.ink), names)
	if not sim.crew.better.get(role, []).is_empty():
		_mark(Lang.t("REVISED: she changed what you asked"), names)

	for part: int in _look.order:
		_line(Lang.t(page.titles[part]), _title_font(), _title_size(), Color(_look.head), column)
		match TITLES[part]:
			"studies":
				for study: String in page.studies:
					_item(Lang.t(study), column)
			"jobs":
				_doubt("skill", page, sim, column)
				for job: String in page.jobs:
					_item(Lang.t(job), column)
			"about":
				for text: String in [page.about, page.want, page.hobby]:
					_line(Lang.t(text), _font(), int(_look.size), Color(_look.ink), column)
			"good", "bad":
				_line(Lang.t(page[TITLES[part]]), _font(), int(_look.size), Color(_look.ink), column)
			"wage": _doubt("pay", page, sim, column)
	var quote := _line("“%s”\n— %s" % [Lang.t(page.quote[0]), Lang.t(page.quote[1])], _font(), int(_look.size), Color(_look.head), column)
	quote.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_line(Lang.t(page.ps), _font(), int(_look.size) - 1, Color(_look.ink), column)
	for spec: Array in STICKERS.get(_style, []):
		Paper.sticker(_doodles, spec[0], Vector2.ZERO, spec[3], spec[4])
	if not _doodles.resized.is_connected(_place):
		_doodles.resized.connect(_place)
	_place()


## The line that can change after an interview.
func _doubt(kind: String, page: Dictionary, sim: GameSim, parent: Node) -> void:
	var better := sim.crew.has_better(role, kind)
	var text := Lang.t(page.doubts[kind].better if better else page.doubts[kind].line)
	if better:
		_mark(Lang.t("NEW") + "  " + text, parent)
	else:
		_item(text, parent)


func _mark(text: String, parent: Node) -> void:
	var label := _line(text, _font(), int(_look.size), Paper.INK, parent)
	var marker := Paper.bar(Color("ffe34d"))
	marker.set_content_margin_all(4)
	label.add_theme_stylebox_override("normal", marker)


func _item(text: String, parent: Node) -> void:
	var bullet: String = {"printout": "$ ", "redpen": "§ ", "blueprint": "+ ", "hazard": "! ", "stickers": "* "}.get(_style, "- ")
	_line(bullet + text, _font(), int(_look.size), Color(_look.ink), parent)


func _line(text: String, font: Font, size_px: int, ink: Color, parent: Node) -> Label:
	var label := Label.new()
	label.text = text
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Paper.write(label, font, size_px, ink)
	parent.add_child(label)
	return label


func _font() -> Font:
	match _style:
		"grease", "flowers": return Paper.hand()
		"printout": return Terminal.SCREEN
		"frost", "stickers": return Paper.rounded()
	return Paper.TYPED


func _title_font() -> Font:
	match _style:
		"grease": return Paper.SLAB
		"hazard", "blueprint": return Paper.title()
		"redpen": return Paper.SLAB
		"printout": return Terminal.SCREEN
		"flowers": return Paper.hand()
		"frost", "stickers": return Paper.rounded()
	return Paper.TYPED


func _title_size() -> int:
	return {"grease": 21, "hazard": 28, "flowers": 28, "redpen": 19, "printout": 26, "frost": 22, "stickers": 24, "blueprint": 26}[_style]


func _paper() -> Paper:
	var paper := Paper.new()
	paper.color = Color(_look.paper)
	paper.torn = {"grease": 3.0, "flowers": 1.6, "frost": 1.2, "printout": 0.0}.get(_style, 0.5)
	paper.seed = role.length()
	paper.pad(24, 22, 26)
	match _style:
		"hazard": paper.content_margin_top = 44
		"flowers": paper.ruled = 30.0
		"redpen": paper.margin_at = 14.0
		"printout":
			paper.content_margin_left = 40
			paper.content_margin_right = 40
		"blueprint":
			paper.squared = true
			paper.pad(34, 30, 34)
		"stickers": paper.tape = 2
	return paper


func _place() -> void:
	var specs: Array = STICKERS.get(_style, [])
	var pictures := _doodles.get_children().filter(func(node: Node) -> bool: return not node.is_queued_for_deletion())
	for i in mini(specs.size(), pictures.size()):
		var spec: Array = specs[i]
		(pictures[i] as Control).position = Vector2(_doodles.size.x - spec[1] + 18, spec[2] - 14 if spec[2] >= 0 else _doodles.size.y + spec[2] + 14)
	_doodles.queue_redraw()


## Her own marks on the paper, under the writing. The box is the one inside the margins.
func _scribble() -> void:
	var style := get_theme_stylebox("panel")
	var page := Rect2(-style.get_offset(), size)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	match _style:
		"grease":
			for i in 7:
				var at := page.position + Vector2(rng.randf(), rng.randf()) * page.size
				for k in 4:
					_doodles.draw_circle(at + Vector2(rng.randf_range(-12, 12), rng.randf_range(-9, 9)), rng.randf_range(6, 20), Color(0.16, 0.13, 0.12, 0.05))
			for finger in 4: # Four fingers that held the page.
				_doodles.draw_set_transform(page.position + Vector2(12 + finger * 3, page.size.y * 0.5 + finger * 26), 0.25, Vector2(1.5, 1.0))
				_doodles.draw_circle(Vector2.ZERO, 9.0, Color(0.14, 0.11, 0.10, 0.16))
			_doodles.draw_set_transform(Vector2.ZERO)
		"hazard":
			for band: float in [page.position.y + 4, page.end.y - 16]:
				_doodles.draw_rect(Rect2(page.position.x + 4, band, page.size.x - 8, 16), Color("2b2622"))
				var x := page.position.x + 8
				while x < page.end.x - 30:
					_doodles.draw_colored_polygon(PackedVector2Array([Vector2(x + 10, band), Vector2(x + 24, band), Vector2(x + 14, band + 16), Vector2(x, band + 16)]), Color("f0c651"))
					x += 28
		"redpen":
			var red := Color(Paper.RED, 0.75)
			_doodles.draw_arc(Vector2(page.end.x - 46, page.position.y + 44), 22.0, 0.3, TAU + 0.6, 24, red, 2.5, true)
			_doodles.draw_string(Paper.hand(), Vector2(page.end.x - 58, page.position.y + 53), "10", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, red)
			for y: float in [0.34, 0.62, 0.86]:
				var at := Vector2(page.end.x - 20, page.position.y + page.size.y * y)
				_doodles.draw_polyline(PackedVector2Array([at + Vector2(-7, 0), at + Vector2(-2, 7), at + Vector2(9, -10)]), red, 2.5, true)
		"printout":
			var y := page.position.y + 14
			var odd := true
			while y < page.end.y - 8:
				if odd:
					_doodles.draw_rect(Rect2(page.position.x + 26, y, page.size.x - 52, minf(26, page.end.y - y)), Color(0.45, 0.70, 0.52, 0.16))
				for x: float in [page.position.x + 13, page.end.x - 13]:
					_doodles.draw_circle(Vector2(x, y + 13), 4.5, Color(0.25, 0.20, 0.15, 0.55))
				odd = not odd
				y += 26
			for x: float in [page.position.x + 26, page.end.x - 26]:
				_doodles.draw_dashed_line(Vector2(x, page.position.y), Vector2(x, page.end.y), Color(0.3, 0.4, 0.33, 0.5), 1.0, 4.0)
		"frost":
			for i in 16:
				var at := page.position + Vector2(rng.randf(), rng.randf()) * page.size
				_flake(at, rng.randf_range(9, 26), rng.randf() * PI)
		"stickers":
			for i in 26:
				_doodles.draw_circle(page.position + Vector2(rng.randf(), rng.randf()) * page.size, rng.randf_range(3, 7), Color([Color("f7a6c6"), Color("f8d568"), Color("8fd4e8")][i % 3], 0.35))
		"blueprint":
			var white := Color(1, 1, 1, 0.6)
			var frame := page.grow(-12)
			_doodles.draw_rect(frame, white, false, 1.5)
			for end: Array in [[Vector2(frame.position.x, frame.end.y + 6), Vector2(frame.end.x, frame.end.y + 6)], [Vector2(frame.end.x + 6, frame.position.y), Vector2(frame.end.x + 6, frame.end.y)]]:
				_doodles.draw_line(end[0], end[1], white, 1.0)
			var gear := Vector2(frame.end.x - 54, frame.position.y + 56)
			_doodles.draw_arc(gear, 30.0, 0, TAU, 40, white, 1.5, true)
			_doodles.draw_arc(gear, 9.0, 0, TAU, 24, white, 1.5, true)
			for i in 12:
				var way := Vector2.from_angle(TAU * i / 12.0)
				_doodles.draw_line(gear + way * 30.0, gear + way * 37.0, white, 5.0)


static func _wave(on: Control, from: Vector2, long: float) -> void:
	var line := PackedVector2Array()
	for i in int(long / 4.0):
		line.append(from + Vector2(i * 4.0, sin(i * 1.1) * 2.5))
	on.draw_polyline(line, Color(Paper.RED, 0.75), 2.0, true)


func _flake(at: Vector2, reach: float, turn: float) -> void:
	for i in 6:
		var way := Vector2.from_angle(turn + TAU * i / 6.0)
		var ink := Color(0.35, 0.62, 0.80, 0.30)
		_doodles.draw_line(at, at + way * reach, ink, 1.5, true)
		for side: float in [-0.8, 0.8]:
			_doodles.draw_line(at + way * reach * 0.6, at + way * reach * 0.6 + way.rotated(side) * reach * 0.3, ink, 1.5, true)
