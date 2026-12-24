class_name Speech
extends CanvasLayer
## What Blubi and the crew say: a name, a line that types itself and a blip per few letters.
## The voices are the interface recordings at another pitch; Blubi's is softer and marks only some words.

const TYPING := 42.0 ## Letters per second.
const LETTERS := 4 ## Between blips.
const VOICES := { ## who -> [colour, pitch, and for a softer voice, letters between blips and decibels]
	"Blubi": ["5fd8c6", 1.2, 13, -26.0], "Akane": ["ff7a6b", 1.0], "Hikari": ["ffc24a", 1.15], "Sora": ["8fd6f5", 1.3], "Yuki": ["c9b8ff", 0.9], "Rin": ["2fe0d0", 1.08],
	"Ameko": ["7fb8ff", 0.95], "Shapell": ["8ff0dc", 1.22], "Shiki": ["b49cf0", 1.03],
}

var line := "" ## What is on screen, for tests.
var _box := PanelContainer.new()
var _name := Label.new()
var _text := Label.new()
var _shown := 0.0
var _left := 0.0
var _pitch := 1.0
var _every := LETTERS
var _loud := Sfx.VOICE_DB
var _blips := 0
var _strip := false
var _who := ""


func _ready() -> void:
	layer = 3
	add_child(_box)
	var style := Hud.box_style(Color(0.05, 0.065, 0.08, 0.9))
	style.border_width_left = 4
	_box.add_theme_stylebox_override("panel", style)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.anchor_top = 1.0
	_box.anchor_bottom = 1.0
	_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_child(column)
	for entry: Array in [[_name, 16], [_text, 19]]:
		var label: Label = entry[0]
		label.add_theme_font_size_override("font_size", entry[1])
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		column.add_child(label)
	_text.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	_box.visible = false


func say(who: String, title: String, text: String) -> void:
	var color := Color(VOICES[who][0])
	_pitch = VOICES[who][1]
	_every = VOICES[who][2] if VOICES[who].size() > 2 else LETTERS
	_loud = VOICES[who][3] if VOICES[who].size() > 3 else Sfx.VOICE_DB
	line = text
	_who = who
	_name.text = who if title == "" else "%s  ·  %s" % [who, title]
	_name.add_theme_color_override("font_color", color)
	(_box.get_theme_stylebox("panel") as StyleBoxFlat).border_color = color
	_text.visible_characters = 0
	_shown = 0.0
	_blips = 0
	_left = text.length() / TYPING + 2.2 + text.length() * 0.035
	_box.visible = true
	_lay_out()


## Over the computer's screen it becomes one line on the bottom bar, so it covers no button.
func set_strip(strip: bool) -> void:
	if strip != _strip:
		_strip = strip
		_lay_out()


func _lay_out() -> void:
	_name.visible = not _strip
	(_box.get_theme_stylebox("panel") as StyleBoxFlat).bg_color.a = 1.0 if _strip else 0.9
	_text.autowrap_mode = TextServer.AUTOWRAP_OFF if _strip else TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size.x = 0 if _strip else 400
	_box.anchor_right = 1.0 if _strip else 0.0
	_box.offset_left = 0 if _strip else 16
	_box.offset_right = 0 if _strip else 446
	_box.offset_bottom = 0 if _strip else -52
	_box.offset_top = _box.offset_bottom # It grows up as much as the text needs.
	_text.text = "%s: %s" % [_who, line] if _strip else line
	_text.add_theme_color_override("font_color", (_box.get_theme_stylebox("panel") as StyleBoxFlat).border_color if _strip else Color.WHITE)


func hush() -> void:
	_left = 0.0
	_box.visible = false


func speaking() -> bool:
	return _box.visible and _shown < _text.text.length()


func busy() -> bool:
	return _left > 0.0


func _process(delta: float) -> void:
	if not _box.visible:
		return
	_left -= delta
	_box.visible = _left > 0.0
	_box.modulate.a = clampf(_left * 3.0, 0.0, 1.0)
	_shown += delta * TYPING
	_text.visible_characters = int(_shown)
	if speaking() and int(_shown / _every) > _blips:
		_blips = int(_shown / _every)
		if _text.text.substr(int(_shown), 1) != " ":
			Sfx.voice(_pitch, _loud)
