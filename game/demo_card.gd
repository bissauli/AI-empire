class_name DemoCard
extends CanvasLayer
## Shown once, when the player's first AI passes its exam in the web demo.

signal resumed
signal restarted


func _ready() -> void:
	layer = 4
	visible = false
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.65)
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	var style := Hud.box_style(Color("12181d"))
	style.set_content_margin_all(34)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	panel.theme = Hud.button_theme()
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	panel.add_child(column)
	for line: Array in [["Your first AI works", 34, Hud.GOOD], ["You built the computer, powered it and trained a real model on it.", 19, Hud.INK],
			["In the full game: %d parts, two more AIs, heat and power to manage,\nand a server rack to fill." % PartDB.all().size(), 17, Hud.DIM]]:
		var label := Label.new()
		label.text = line[0]
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", line[1])
		label.add_theme_color_override("font_color", line[2])
		column.add_child(label)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	column.add_child(row)
	for entry: Array in [["Keep playing", resumed], ["Start over", restarted]]:
		var button := Button.new()
		button.text = entry[0]
		button.custom_minimum_size = Vector2(170, 44)
		button.pressed.connect(func() -> void:
			visible = false
			(entry[1] as Signal).emit())
		row.add_child(button)
		Hud.set_primary(button, entry[1] == resumed)
