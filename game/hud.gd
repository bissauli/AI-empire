class_name Hud
extends CanvasLayer
## Status, build checklist, what to do next, aim prompt and short messages.

const INK := Color("eef2f5")
const DIM := Color("9aa7b2")
const GOOD := Color("5fd38a")
const WARN := Color("ffc933")
const BAD := Color("ff6b5e")
const STATUS_MS := 100

var _root := Control.new()
var _stats := Label.new()
var _alerts := Label.new()
var _objective := Label.new()
var _steps := VBoxContainer.new()
var _steps_box: PanelContainer
var _stats_box: PanelContainer
var _cross := Panel.new()
var _prompt_box: PanelContainer
var _key := Label.new()
var _prompt := Label.new()
var _pointer := Label.new()
var _held_box: PanelContainer
var _held := Label.new()
var _toast_box: PanelContainer
var _toast := Label.new()
var _toast_left := 0.0
var _intro: PanelContainer
var _hidden := false
var _status_at := 0 ## When the slow-changing texts are due again, in milliseconds.
var _steps_key := ""
var _tint := Color.TRANSPARENT


func _ready() -> void:
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var left := VBoxContainer.new()
	left.position = Vector2(16, 14)
	left.add_theme_constant_override("separation", 8)
	_root.add_child(left)
	_stats_box = _panel(left)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	_stats_box.add_child(column)
	_style(_stats, 17, INK, column)
	_style(_alerts, 15, BAD, column)
	_steps_box = _panel(left)
	_steps.add_theme_constant_override("separation", 3)
	_steps_box.add_child(_steps)

	var top := _panel(_root)
	_style(_objective, 20, INK, top)
	_pin(top, 0.5, 0.0, Vector2(0, 14))

	var ring := StyleBoxFlat.new()
	ring.set_corner_radius_all(9)
	ring.set_border_width_all(2)
	_cross.add_theme_stylebox_override("panel", ring)
	_cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_cross)

	_prompt_box = _panel(_root)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_prompt_box.add_child(row)
	_style(_key, 15, WARN, row)
	_key.text = "LEFT CLICK"
	_style(_prompt, 19, INK, row)
	# Below the crosshair, clear of what is being aimed at.
	_pin(_prompt_box, 0.5, 0.72, Vector2.ZERO)
	_style(_pointer, 40, WARN, _root)

	_held_box = _panel(_root)
	_style(_held, 16, INK, _held_box)
	_pin(_held_box, 0.5, 1.0, Vector2(0, -16))
	_toast_box = _panel(_root)
	_style(_toast, 19, INK, _toast_box)
	_pin(_toast_box, 0.5, 1.0, Vector2(0, -78))

	_intro = _panel(_root)
	var card := VBoxContainer.new()
	card.add_theme_constant_override("separation", 8)
	_intro.add_child(card)
	for line: Array in [["AI EMPIRE", 40, WARN], ["Build a computer. Power it. Teach it to think.", 20, INK], ["", 6, INK], ["Click to play", 26, GOOD], ["", 6, INK],
			["WASD move  ·  Mouse look  ·  Left click use  ·  Right click put back  ·  Wheel zoom  ·  E Blubi  ·  Esc menu", 15, DIM]]:
		var label := Label.new()
		label.text = line[0]
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_style(label, line[1], line[2], card)
	_pin(_intro, 0.5, 0.5, Vector2.ZERO)


func _process(delta: float) -> void:
	_toast_left -= delta
	_toast_box.visible = _toast_left > 0.0 and not _hidden
	_toast_box.modulate.a = clampf(_toast_left * 3.0, 0.0, 1.0)


## Runs every frame, so it touches a control only when what it shows has changed.
func update(sim: GameSim, prompt: String, captured: bool, aim: Vector2) -> void:
	if Time.get_ticks_msec() >= _status_at:
		_status_at = Time.get_ticks_msec() + STATUS_MS
		_update_status(sim)
	_intro.visible = not captured and not _hidden
	_cross.visible = captured
	var blocked := prompt.begins_with("!")
	_prompt_box.visible = captured and prompt != ""
	_prompt.text = prompt.trim_prefix("!")
	_key.visible = not blocked
	var active := prompt != ""
	# Looking at a part that cannot be removed now is not a mistake; trying to fit one that does not go there is.
	var tint := (BAD if sim.held != "" else DIM) if blocked else GOOD if active else Color(1, 1, 1, 0.75)
	var size := Vector2.ONE * (18.0 if active else 8.0)
	_cross.size = size
	_cross.position = aim - size * 0.5
	if tint != _tint:
		_tint = tint
		_prompt.add_theme_color_override("font_color", tint if blocked else INK)
		var ring := _cross.get_theme_stylebox("panel") as StyleBoxFlat
		ring.border_color = tint
		ring.bg_color = Color(tint, 0.0 if active else 1.0)


func _update_status(sim: GameSim) -> void:
	var lines: Array[String] = []
	lines.append("$%s   %s$%.1f/min" % [_thousands(sim.money), "+" if sim.net() >= 0.0 else "-", absf(sim.net())])
	lines.append(Lang.t("Room %.0f °C    Power %d / %d W", [sim.temperature, int(sim.circuit_load()), int(sim.circuit_limit())]))
	if sim.compute("tf") > 0.0:
		lines.append(Lang.t("Compute %.1f TF    Memory %d GB", [sim.speed(), int(sim.compute("ram"))]))
	if sim.powered and sim.mode != "normal":
		lines.append(Lang.t("Eco mode") if sim.mode == "eco" else Lang.t("Turbo mode"))
	if sim.training:
		lines.append(Lang.t("Training %s: score %.1f", [sim.model().title, float(sim.rated().get("score", 0.0))]))
	elif sim.renting:
		lines.append(Lang.t("Rented out: $%.1f/min", [sim.rent_offer()]))
	if sim.mascot.quiet:
		lines.append(Lang.t("Blubi (E): sleeping"))
	elif sim.mascot.task == "tablet":
		lines.append(Lang.t("Blubi (E): +$%.1f/min", [sim.mascot.earning(sim.upkeep.online)]))
	else:
		lines.append(Lang.t({"clean": "Blubi (E): cleaning", "watch": "Blubi (E): on watch"}.get(sim.mascot.task, "Blubi (E): with you")))
	_stats.text = "\n".join(lines)
	_stats_box.visible = not lines.is_empty()
	var alerts: Array[String] = []
	if sim.tripped:
		alerts.append(Lang.t("Breaker tripped"))
	if sim.throttle() < 1.0:
		alerts.append(Lang.t("Too hot: running at %d%% speed", [int(sim.throttle() * 100)]))
	if not sim.upkeep.online:
		alerts.append(Lang.t("No internet: users are not paying"))
	if sim.broke:
		alerts.append(Lang.t("No money: half speed, the crew stopped"))
	if sim.upkeep.dust > 0.35:
		alerts.append(Lang.t("Dust: %d%% less cooling", [int(sim.upkeep.dust * Upkeep.DUST_LOSS * 100.0)]))
	if sim.upkeep.wear > 0.35:
		alerts.append(Lang.t("Wear: %d%% less speed", [int(sim.upkeep.wear * Upkeep.WEAR_LOSS * 100.0)]))
	_alerts.text = "\n".join(alerts)
	_alerts.visible = _alerts.text != ""
	_objective.text = sim.guide().text
	_update_steps(sim.checklist())

	_held_box.visible = sim.held != ""
	if sim.held != "":
		_held.text = Lang.t("%s    %s    Right click: put back", [PartDB.display_name(sim.held), PartDB.specs(sim.held)])


## Points to the marker while it is out of view.
func point_at(camera: Camera3D, target: Hotspot, active: bool) -> void:
	var side := 0.0
	if active and is_instance_valid(target) and not _hidden:
		var local := camera.global_transform.affine_inverse() * target.top()
		var spread := tan(deg_to_rad(camera.fov * 0.5)) * _root.size.x / _root.size.y
		if local.z > -0.05 or absf(local.x) > -local.z * spread * 0.95:
			side = 1.0 if local.x > 0.0 else -1.0
	_pointer.visible = side != 0.0
	_pointer.text = "»" if side > 0.0 else "«"
	_pointer.position = Vector2(_root.size.x - 60 if side > 0.0 else 36.0, _root.size.y * 0.5 - 30)


func set_overlay_hidden(hidden: bool) -> void:
	_hidden = hidden
	_root.visible = not hidden


func toast(message: String, good: bool = false) -> void:
	_toast.text = message
	_toast.add_theme_color_override("font_color", GOOD if good else BAD)
	_toast_left = 3.2


func _update_steps(steps: Array[Array]) -> void:
	var key := str(steps)
	if key == _steps_key:
		return
	_steps_key = key
	var pending := steps.filter(func(step: Array) -> bool: return not step[1]).size()
	_steps_box.visible = pending > 0
	if _steps.get_child_count() != steps.size():
		for child in _steps.get_children():
			child.free()
		for step in steps:
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			_steps.add_child(row)
			var dot := Panel.new()
			dot.custom_minimum_size = Vector2(12, 12)
			dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			dot.add_theme_stylebox_override("panel", StyleBoxFlat.new())
			row.add_child(dot)
			var label := Label.new()
			label.text = step[0]
			_style(label, 15, DIM, row)
	var current := true
	for i in steps.size():
		var done: bool = steps[i][1]
		var tint := GOOD if done else WARN if current else Color(DIM, 0.7)
		var box := (_steps.get_child(i).get_child(0) as Panel).get_theme_stylebox("panel") as StyleBoxFlat
		box.set_corner_radius_all(6)
		box.set_border_width_all(2)
		box.border_color = tint
		box.bg_color = tint if done else Color(tint, 0.0)
		(_steps.get_child(i).get_child(1) as Label).add_theme_color_override("font_color", DIM if done else INK if current else Color(DIM, 0.7))
		if not done:
			current = false


static func _thousands(value: float) -> String:
	var digits := str(int(value))
	var result := ""
	while digits.length() > 3:
		result = "," + digits.right(3) + result
		digits = digits.left(-3)
	return digits + result


static func box_style(color: Color = Color(0.05, 0.065, 0.08, 0.78)) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(6)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	return style


## Buttons that look like buttons, shared by the computer and the pause menu.
static func button_theme() -> Theme:
	var theme := Theme.new()
	for state: Array in [["normal", "25343f"], ["hover", "34495a"], ["pressed", "1d5f7d"], ["hover_pressed", "24708f"], ["disabled", "171f26"]]:
		theme.set_stylebox(state[0], "Button", box_style(Color(state[1])))
	theme.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	theme.set_color("font_color", "Button", INK)
	theme.set_color("font_disabled_color", "Button", Color(DIM, 0.6))
	return theme


## Marks the one button to press next.
static func set_primary(button: Button, primary: bool) -> void:
	for state: Array in [["normal", "1f8a50"], ["hover", "27a862"], ["pressed", "18703f"]]:
		if primary:
			button.add_theme_stylebox_override(state[0], box_style(Color(state[1])))
		else:
			button.remove_theme_stylebox_override(state[0])


func _panel(parent: Node) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", box_style())
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(panel)
	return panel


func _style(label: Label, size: int, color: Color, parent: Node) -> void:
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)


## Anchors a panel to a point of the screen and lets it grow around it.
func _pin(panel: Control, x: float, y: float, offset: Vector2) -> void:
	panel.anchor_left = x
	panel.anchor_right = x
	panel.anchor_top = y
	panel.anchor_bottom = y
	panel.offset_left = offset.x
	panel.offset_right = offset.x
	panel.offset_top = offset.y
	panel.offset_bottom = offset.y
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = [Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BEGIN][int(y * 2.0)]
