class_name Hud
extends CanvasLayer
## Crosshair, prompt, stats, objective and short messages.

var _stats: Label
var _objective: Label
var _prompt: Label
var _toast: Label
var _cross: Label
var _toast_left := 0.0


func _ready() -> void:
	_stats = _label(Control.PRESET_TOP_LEFT, Vector2(16, 12), 18)
	_objective = _label(Control.PRESET_CENTER_TOP, Vector2(0, 12), 19)
	_cross = _label(Control.PRESET_CENTER, Vector2.ZERO, 22)
	_cross.text = "+"
	_prompt = _label(Control.PRESET_CENTER, Vector2(0, 40), 19)
	_toast = _label(Control.PRESET_CENTER_BOTTOM, Vector2(0, -48), 20)


func _process(delta: float) -> void:
	_toast_left -= delta
	_toast.visible = _toast_left > 0.0


func update(sim: GameSim, prompt: String, captured: bool) -> void:
	var lines: Array[String] = [
		"$%.0f   (+$%.0f/min)" % [sim.money, sim.income_per_minute() if sim.powered else 0.0],
		"Room %.0f°C%s" % [sim.temperature, "  THROTTLING" if sim.throttle() < 1.0 else ""],
		"Circuit %d / %d W%s" % [int(sim.circuit_load()), int(sim.circuit_limit()), "  TRIPPED" if sim.tripped else ""],
	]
	if sim.training:
		lines.append("Training %s: step %d, loss %.3f" % [sim.model().title, sim.model().steps, sim.model().loss])
	if sim.held != "":
		lines.append("Holding: %s   [RMB] put back" % PartDB.display_name(sim.held))
	_stats.text = "\n".join(lines)
	_objective.text = sim.objective()
	if not captured:
		_prompt.text = "Click to look around · WASD move · Shift run · Esc menu"
	else:
		_prompt.text = "" if prompt == "" else "[LMB] " + prompt


func set_overlay_hidden(hidden: bool) -> void:
	for node: Label in [_cross, _prompt, _objective, _stats]:
		node.visible = not hidden


func toast(message: String) -> void:
	_toast.text = message
	_toast_left = 3.0


func _label(preset: int, offset: Vector2, size: int) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 6)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	label.set_anchors_and_offsets_preset(preset)
	label.position += offset
	if preset != Control.PRESET_TOP_LEFT:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.grow_horizontal = Control.GROW_DIRECTION_BOTH
		if preset == Control.PRESET_CENTER:
			label.grow_vertical = Control.GROW_DIRECTION_BOTH
	return label
