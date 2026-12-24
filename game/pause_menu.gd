class_name PauseMenu
extends CanvasLayer

signal resumed
signal new_game_requested
signal sensitivity_changed(value: float)
signal language_changed(code: String)
signal quiet_changed(quiet: bool)
signal volume_changed(value: float)
signal zoom_changed(value: float)
signal quality_changed(level: int)

const QUALITIES := ["Graphics: automatic", "Graphics: high", "Graphics: medium", "Graphics: low"]

var slider := HSlider.new()
var volume := HSlider.new()
var zoom := HSlider.new()
var quality := -1 ## -1 automatic, 0 high, 2 low.
var _graphics := Button.new()
var _new_game := Button.new()
var quiet := CheckButton.new()
var _language := Button.new()
var _armed := false
var _title := Cutout.make("Paused", 58)


func _ready() -> void:
	layer = 3
	var shade := ColorRect.new()
	shade.color = Color(0.09, 0.06, 0.04, 0.6)
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = 340
	column.add_theme_constant_override("separation", 7)
	var folder := PanelContainer.new()
	folder.theme = Paper.make_theme()
	var style := Paper.folder(Paper.FOLDER, 150.0)
	style.pad(34, 22, 30)
	folder.add_theme_stylebox_override("panel", style)
	center.add_child(folder)
	folder.add_child(column)
	column.add_child(_title)
	var corner := Control.new()
	corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	folder.add_child(corner)
	Paper.sticker(corner, "cat", Vector2(318, -34), 82, 12.0)
	Paper.sticker(corner, "flower", Vector2(-58, 330), 72, -10.0)
	_add(column, Button.new(), "Resume", close)
	var label := Label.new()
	label.text = "Mouse sensitivity"
	column.add_child(label)
	slider.min_value = 0.2
	slider.max_value = 3.0
	slider.step = 0.1
	slider.value_changed.connect(func(value: float) -> void: sensitivity_changed.emit(value))
	column.add_child(slider)
	for entry: Array in [["Zoom speed", zoom, 0.4, 2.5, zoom_changed], ["Volume", volume, 0.0, 1.0, volume_changed]]:
		var name := Label.new()
		name.text = entry[0]
		column.add_child(name)
		var bar: HSlider = entry[1]
		bar.min_value = entry[2]
		bar.max_value = entry[3]
		bar.step = 0.05
		bar.value = 1.0
		var changed: Signal = entry[4]
		bar.value_changed.connect(func(value: float) -> void: changed.emit(value))
		column.add_child(bar)
	_add(column, _graphics, "", func() -> void:
		set_quality(quality + 1 if quality < QUALITIES.size() - 2 else -1)
		quality_changed.emit(quality))
	set_quality(quality)
	quiet.text = "Let Blubi sleep (key B)"
	quiet.toggled.connect(func(on: bool) -> void: quiet_changed.emit(on))
	column.add_child(quiet)
	_add(column, _language, "", func() -> void:
		language_changed.emit("en" if Lang.code == "es" else "es")
		_name_language()
		_title.text = Lang.t("Paused"))
	_name_language()
	_add(column, _new_game, "New game", _on_new_game)
	visible = false


func set_quality(level: int) -> void:
	quality = clampi(level, -1, QUALITIES.size() - 2)
	_graphics.text = QUALITIES[quality + 1]


func open() -> void:
	visible = true
	_armed = false
	_title.text = Lang.t("Paused")
	_name_language()
	_new_game.text = "New game"


func _name_language() -> void:
	_language.text = "Idioma: español" if Lang.code == "es" else "Language: English"


func close() -> void:
	if visible:
		visible = false
		resumed.emit()


## Asks twice, because it overwrites the save.
func _on_new_game() -> void:
	if not _armed:
		_armed = true
		_new_game.text = "Erase progress? Click again"
		return
	new_game_requested.emit()


func _add(parent: Node, button: Button, text: String, action: Callable) -> void:
	button.text = text
	button.custom_minimum_size.y = 46
	Terminal.juice(button)
	button.pressed.connect(action)
	parent.add_child(button)
