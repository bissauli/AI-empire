class_name MovingCard
extends CanvasLayer
## The drive to the new home, told on a sheet of paper while the place changes behind it.

signal over

const FADE := 0.35
const STAY := 1.9

var _root := Control.new()
var _middle: Callable
var _time := -1.0


func _ready() -> void:
	layer = 20
	visible = false
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.theme = Paper.make_theme()


## Covers the view, calls `middle` when nothing can be seen and uncovers it again. `at_once`: it is already covered.
func play(from: String, to: String, middle: Callable, at_once: bool = false) -> void:
	for child in _root.get_children():
		child.queue_free()
	var back := Panel.new()
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.add_theme_stylebox_override("panel", Paper.plank())
	_root.add_child(back)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)
	var style := Paper.cut(Paper.CREAM, 4)
	style.pad(56, 34, 38)
	var sheet := PanelContainer.new()
	sheet.add_theme_stylebox_override("panel", style)
	center.add_child(sheet)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 22)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	sheet.add_child(column)
	column.add_child(Cutout.make(Lang.t("MOVING DAY"), 78))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 34)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(row)
	var photo := Polaroid.make(190.0, -0.07)
	photo.show_photo(Moving.COURIER, "happy", "Hiyori")
	row.add_child(photo)
	var way := VBoxContainer.new()
	way.alignment = BoxContainer.ALIGNMENT_CENTER
	way.add_theme_constant_override("separation", 6)
	row.add_child(way)
	for line: Array in [[from, 34, Paper.FADED], ["↓", 40, Paper.ORANGE], [to, 44, Paper.MAROON]]:
		var label := Label.new()
		label.text = line[0]
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		Paper.write(label, Paper.title(), line[1], line[2])
		way.add_child(label)
	_middle = middle
	_time = FADE if at_once else 0.0
	_root.modulate.a = 1.0 if at_once else 0.0
	visible = true
	Sfx.play("slide_in", -6.0)


func busy() -> bool:
	return visible


func _process(delta: float) -> void:
	if not visible:
		return
	# The frame that builds the new place is long: it does not count.
	_time += minf(delta, 0.05)
	_root.modulate.a = clampf(minf(_time, FADE + STAY + FADE - _time) / FADE, 0.0, 1.0)
	if _time >= FADE + 0.05 and _middle.is_valid():
		var now := _middle
		_middle = Callable()
		now.call()
		Sfx.play("slide_out", -8.0)
	if _time >= FADE * 2.0 + STAY:
		visible = false
		over.emit()
