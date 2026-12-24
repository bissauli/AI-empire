class_name PauseMenu
extends CanvasLayer

signal resumed
signal new_game_requested
signal sensitivity_changed(value: float)
signal language_changed(code: String)
signal quiet_changed(quiet: bool)

var slider := HSlider.new()
var _new_game := Button.new()
var quiet := CheckButton.new()
var _language := Button.new()
var _armed := false


func _ready() -> void:
	layer = 3
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.6)
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = 320
	column.theme = Hud.button_theme()
	column.add_theme_constant_override("separation", 10)
	center.add_child(column)
	var title := Label.new()
	title.text = "Paused"
	column.add_child(title)
	_add(column, Button.new(), "Resume", close)
	var label := Label.new()
	label.text = "Mouse sensitivity"
	column.add_child(label)
	slider.min_value = 0.2
	slider.max_value = 3.0
	slider.step = 0.1
	slider.value_changed.connect(func(value: float) -> void: sensitivity_changed.emit(value))
	column.add_child(slider)
	quiet.text = "Let Blubi sleep (key B)"
	quiet.toggled.connect(func(on: bool) -> void: quiet_changed.emit(on))
	column.add_child(quiet)
	_add(column, _language, "", func() -> void:
		language_changed.emit("en" if Lang.code == "es" else "es")
		_name_language())
	_name_language()
	_add(column, _new_game, "New game", _on_new_game)
	visible = false


func open() -> void:
	visible = true
	_armed = false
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
	button.pressed.connect(action)
	parent.add_child(button)
