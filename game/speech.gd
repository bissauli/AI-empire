class_name Speech
extends CanvasLayer
## What Blubi and the crew say: a small photo with the name, a line that types itself and a blip per few letters.
## The voices are the interface recordings at another pitch; Blubi's is softer and marks only some words.

const TYPING := 42.0 ## Letters per second.
const LETTERS := 4 ## Between blips.
const VOICES := { ## who -> [colour, pitch, and for a softer voice, letters between blips and decibels]
	"Blubi": ["5fd8c6", 1.2, 13, -26.0], "Akane": ["ff7a6b", 1.0], "Hikari": ["ffc24a", 1.15], "Sora": ["8fd6f5", 1.3], "Yuki": ["c9b8ff", 0.9], "Rin": ["2fe0d0", 1.08],
	"Ameko": ["7fb8ff", 0.95], "Shapell": ["8ff0dc", 1.22], "Shiki": ["b49cf0", 1.03], "Hiyori": ["ff9a4a", 1.12],
}

var line := "" ## What is on screen, for tests.
const ROLES := {"Blubi": "blubi", "Hiyori": "courier"} ## The rest are looked up in the crew.
const SIZE := 22
const WIDE := 380.0
const LINE := 27.0 ## Between the lines of the sheet, which the writing follows.

var _root := Control.new()
var _box := PanelContainer.new()
var _photo := Polaroid.make(92.0)
var _text := Label.new()
var _bar := PanelContainer.new() ## The one-line version, over the computer.
var _bar_text := Label.new()
var _shown := 0.0
var _left := 0.0
var _in := 0.0 ## 0 to 1 while the sheet slides in.
var _pitch := 1.0
var _every := LETTERS
var _loud := Sfx.VOICE_DB
var _blips := 0
var _strip := false
var _who := ""


func _ready() -> void:
	layer = 3
	add_child(_root)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.anchor_top = 1.0
	_root.anchor_bottom = 1.0
	var sheet := Paper.sheet(LINE, 36.0, 5)
	sheet.margin_at = 48.0
	sheet.pad(16, 11, 9)
	sheet.content_margin_left = 58
	_box.add_theme_stylebox_override("panel", sheet)
	_root.add_child(_box)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.clip_text = true # Its height is the one of _lay_out: before its first frame it would wrap at no width, and be very tall.
	_text.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	Paper.write(_text, Paper.hand(), SIZE, Paper.PEN)
	_text.add_theme_constant_override("line_spacing", int(LINE - Paper.hand().get_height(SIZE)))
	_box.add_child(_text)
	_root.add_child(_photo)
	add_child(_bar)
	_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_bar.offset_top = -42
	_bar.offset_bottom = 5
	_bar.add_child(_bar_text)
	_bar_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_bar_text.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	var strip := Paper.strip(Paper.WHITE, 3)
	strip.pad(20, 4)
	_bar.add_theme_stylebox_override("panel", strip)
	Paper.write(_bar_text, Paper.hand(), 23, Paper.PEN)
	for node: Control in [_box, _text, _bar, _bar_text]:
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
		node.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_root.visible = false
	_bar.visible = false


## `mood` picks the photo: "calm", "happy" or "sad".
func say(who: String, text: String, mood: String = "calm") -> void:
	var voice: Array = VOICES.get(who, ["df7638", 1.1])
	_pitch = voice[1]
	_every = voice[2] if voice.size() > 2 else LETTERS
	_loud = voice[3] if voice.size() > 3 else Sfx.VOICE_DB
	line = text
	if not _root.visible or who != _who:
		_in = 0.0
	_who = who
	var role: String = ROLES.get(who, "")
	for id in Crew.ORDER:
		if Crew.ROLES[id].name == who:
			role = id
	_photo.show_photo(role, mood, who)
	_text.text = line
	_bar_text.text = "%s:  %s" % [who, line]
	_text.visible_characters = 0
	_bar_text.visible_characters = 0
	_shown = 0.0
	_blips = 0
	_left = text.length() / TYPING + 2.2 + text.length() * 0.035
	_lay_out()


## Over the computer's screen it becomes one line on the bottom bar, so it covers no button.
func set_strip(strip: bool) -> void:
	if strip != _strip:
		_strip = strip
		_lay_out()


func _lay_out() -> void:
	_root.visible = _left > 0.0 and not _strip
	_bar.visible = _left > 0.0 and _strip
	# The sheet is as tall as what is said.
	var tall := Paper.hand().get_multiline_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, WIDE, SIZE).y
	_text.custom_minimum_size = Vector2(WIDE, LINE * maxf(2.0, roundf(tall / Paper.hand().get_height(SIZE))))
	_text.size.x = WIDE # A wrapping label measures its height at the width it has now.
	_place()


## It slides in from the corner and settles a bit crooked.
func _place() -> void:
	var ease_in := 1.0 - pow(1.0 - _in, 3.0)
	_root.position = Vector2(lerpf(-560.0, 0.0, ease_in), get_viewport().get_visible_rect().size.y)
	_root.rotation = lerpf(-0.12, -0.012, ease_in)
	_box.reset_size() # The label may only know its height a frame after the line changes.
	_box.position = Vector2(62, -_box.size.y - 24)
	_photo.position = Vector2(20, _box.position.y + (_box.size.y - _photo.size.y) * 0.5 - 6.0)


func hush() -> void:
	_left = 0.0
	_root.visible = false
	_bar.visible = false


func speaking() -> bool:
	return _left > 0.0 and _shown < line.length()


func busy() -> bool:
	return _left > 0.0


func _process(delta: float) -> void:
	if _left <= 0.0:
		return
	_left -= delta
	if _left <= 0.0:
		hush()
		return
	_in = minf(_in + delta * 3.2, 1.0)
	_place()
	var alpha := clampf(_left * 3.0, 0.0, 1.0)
	_root.modulate.a = alpha
	_bar.modulate.a = alpha
	_shown += delta * TYPING
	_text.visible_characters = int(_shown)
	_bar_text.visible_characters = int(_shown) + _who.length() + 3
	if speaking() and int(_shown / _every) > _blips:
		_blips = int(_shown / _every)
		if line.substr(int(_shown), 1) != " ":
			Sfx.voice(_pitch, _loud)
