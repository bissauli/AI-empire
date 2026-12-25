class_name Hud
extends CanvasLayer
## Only what is needed now, on scraps of paper: the money, one line of news, a passing hint or message, and the aim prompt.
## The state of the garage and the checklist are in the folder (Notebook).

const INK := Paper.INK
const DIM := Paper.FADED
const GOOD := Paper.GREEN
const WARN := Paper.ORANGE
const BAD := Paper.RED
const AIM := Color("7fe0a0") ## Over the garage, not on paper.
const STATUS_MS := 100
const OBJECTIVE_SECONDS := 8.0 ## The next step shows this long when it changes; the marker in the garage stays.

var _root := Control.new()
var _money := Label.new()
var _note := Label.new()
var _objective := Label.new()
var _objective_box: PanelContainer
var _objective_left := 0.0
var _urgent := false ## The next step is a fault: its text stays until it is fixed.
var _cross := Panel.new() ## A square, turned into a diamond over something to use.
var _aiming := false
var _title_box: PanelContainer ## The name of what is being looked at, just under the crosshair.
var _title := Label.new()
var _prompt_box: PanelContainer
var _key := Label.new()
var _prompt := Label.new()
var _pointer := Label.new()
var _held_box: PanelContainer
var _held := Label.new()
var _toast_box: PanelContainer
var _toast := Label.new()
var _toast_left := 0.0
var _intro: Control
var _left := VBoxContainer.new()
var _hidden := false
var _status_at := 0 ## When the slow-changing texts are due again, in milliseconds.
var _tint := Color.TRANSPARENT


func _ready() -> void:
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = Paper.make_theme()

	var left := _left
	left.position = Vector2(16, 14)
	_root.add_child(left)
	var status := Paper.card(Paper.GREEN, 44.0, 2)
	status.tape = 2
	status.pad(16, 5, 10)
	var money := _panel(left, status)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	money.add_child(column)
	_style(_money, 31, Paper.CREAM, column)
	Paper.write(_money, Paper.title(), 31, Paper.CREAM)
	_money.custom_minimum_size.y = 42
	_style(_note, 20, BAD, column)

	_objective_box = _panel(_root, Paper.strip(Paper.CREAM, 3))
	_style(_objective, 25, Paper.MAROON, _objective_box)
	Paper.write(_objective, Paper.title(), 25, Paper.MAROON)
	_pin(_objective_box, 0.5, 0.0, Vector2(0, 14))

	var ring := StyleBoxFlat.new()
	ring.set_border_width_all(2)
	_cross.add_theme_stylebox_override("panel", ring)
	_cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_cross)

	_title_box = _panel(_root, Paper.strip(Paper.CREAM, 5))
	_style(_title, 20, INK, _title_box)

	_prompt_box = _panel(_root)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_prompt_box.add_child(row)
	_style(_key, 19, WARN, row)
	Paper.write(_key, Paper.title(), 19, Paper.ORANGE)
	_key.text = "LEFT CLICK"
	_style(_prompt, 23, INK, row)
	# Below the crosshair, clear of what is being aimed at.
	_pin(_prompt_box, 0.5, 0.72, Vector2.ZERO)
	_style(_pointer, 60, Paper.YELLOW, _root)
	Paper.write(_pointer, Paper.ROUND, 60, Paper.YELLOW)
	_pointer.add_theme_color_override("font_outline_color", INK)
	_pointer.add_theme_constant_override("outline_size", 10)

	_held_box = _panel(_root)
	_style(_held, 21, INK, _held_box)
	_pin(_held_box, 0.5, 1.0, Vector2(0, -16))
	var note := Paper.cut(Paper.YELLOW, 6)
	note.tape = 1
	note.pad(20, 14, 10)
	_toast_box = _panel(_root, note)
	_style(_toast, 24, INK, _toast_box)
	_pin(_toast_box, 0.5, 0.0, Vector2(0, 14))

	var card := VBoxContainer.new()
	card.add_theme_constant_override("separation", 16)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(card)
	_intro = card
	card.add_child(Cutout.make("AI EMPIRE", 104))
	for line: Array in [["Build a computer. Power it. Teach it to think.", 30, Paper.MAROON, Paper.CREAM, true], ["Click to play", 38, Paper.CREAM, Paper.GREEN, true]]:
		var scrap := _panel(card, Paper.strip(line[3], line[1]))
		scrap.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var label := Label.new()
		label.text = line[0]
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_style(label, line[1], line[2], scrap)
		if line[4]:
			Paper.write(label, Paper.title(), line[1], line[2])
	var corner := Control.new() # Containers move what is inside them, so the stickers go on this.
	corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(corner)
	card.move_child(corner, 0)
	Paper.sticker(corner, "chip", Vector2(-108, 60), 108, -14.0)
	Paper.sticker(corner, "star", Vector2(-30, 212), 76, 10.0)
	_pin(_intro, 0.5, 0.5, Vector2.ZERO)


func _process(delta: float) -> void:
	_toast_left -= delta
	_toast_box.visible = _toast_left > 0.0 and not _hidden
	_toast_box.modulate.a = clampf(_toast_left * 3.0, 0.0, 1.0)
	# They share the top of the screen, one at a time.
	var free := _left.visible and _toast_left <= 0.0
	if free:
		_objective_left -= delta
	_objective_box.visible = free and _objective.text != "" and (_urgent or _objective_left > 0.0)
	_objective_box.modulate.a = 1.0 if _urgent else clampf(_objective_left * 3.0, 0.0, 1.0)


## Runs every frame, so it touches a control only when what it shows has changed.
func update(sim: GameSim, prompt: String, captured: bool, aim: Vector2, title: String = "") -> void:
	if Time.get_ticks_msec() >= _status_at:
		_status_at = Time.get_ticks_msec() + STATUS_MS
		_update_status(sim)
	_intro.visible = not captured and not _hidden
	_left.visible = captured
	_cross.visible = captured
	_title_box.visible = captured and title != ""
	if _title.text != title:
		_title.text = title
		_title_box.reset_size()
	_title_box.position = aim + Vector2(-_title_box.size.x * 0.5, 20.0)
	var blocked := prompt.begins_with("!")
	_prompt_box.visible = captured and prompt != ""
	_prompt.text = prompt.trim_prefix("!")
	_key.visible = not blocked
	var active := prompt != ""
	# Looking at a part that cannot be removed now is not a mistake; trying to fit one that does not go there is.
	var tint := (BAD if sim.held != "" else DIM) if blocked else AIM if active else Color(1, 1, 1, 0.75)
	var size := Vector2.ONE * (14.0 if active else 8.0)
	_cross.size = size
	_cross.pivot_offset = size * 0.5
	_cross.position = aim - size * 0.5
	if active != _aiming:
		_aiming = active
		_cross.create_tween().tween_property(_cross, "rotation", PI * 0.25 if active else 0.0, 0.12)
	if tint != _tint:
		_tint = tint
		_prompt.add_theme_color_override("font_color", BAD if blocked else INK)
		var ring := _cross.get_theme_stylebox("panel") as StyleBoxFlat
		ring.border_color = tint
		ring.bg_color = Color(tint, 0.0 if active else 1.0)


func _update_status(sim: GameSim) -> void:
	_money.text = "$%s   %s$%.1f/min" % [_thousands(sim.money), "+" if sim.net() >= 0.0 else "-", absf(sim.net())]
	var guide := sim.guide()
	_urgent = guide.target in ["breaker", "router"]
	if guide.text != _objective.text:
		_objective.text = guide.text
		# The message that has just said the same is enough.
		_objective_left = 0.0 if _toast_left > 0.0 and _toast.text == guide.text else OBJECTIVE_SECONDS
	# One line at most: what goes wrong first, then prizes. The rest is in the folder.
	var troubles := alerts(sim)
	if _urgent and not troubles.is_empty():
		troubles.remove_at(0) # The strip above already says it.
	var waiting := sim.tasks.waiting().size()
	var building := sim.checklist().any(func(step: Array) -> bool: return not step[1])
	_note.text = troubles[0] if not troubles.is_empty() else Lang.t("Prizes to collect: %d (key T)", [waiting]) if waiting > 0 else Lang.t("Garage and tasks (key T)") if building else ""
	_note.add_theme_color_override("font_color", BAD if not troubles.is_empty() else GOOD if waiting > 0 else DIM)
	_note.visible = _note.text != ""

	_held_box.visible = sim.held != "" or sim.tool != ""
	if sim.tool == "duster":
		_held.text = Lang.t("Air duster    Dust: %d%%", [ceili(sim.upkeep.dust * 100.0)])
	elif sim.tool == "paste":
		_held.text = Lang.t("Thermal paste    Wear: %d%%", [ceili(sim.upkeep.wear * 100.0)])
	elif sim.tool != "":
		_held.text = Lang.t("Rubbish    Right click: throw")
	elif sim.held != "":
		var named := PartDB.display_name(sim.held)
		if sim.extra != "":
			named += " x2" if sim.extra == sim.held else "  +  " + PartDB.display_name(sim.extra)
		_held.text = Lang.t("%s    %s    Right click: put back", [named, PartDB.specs(sim.held)])


## How the garage is doing, for the folder.
static func report(sim: GameSim) -> Array[String]:
	var lines: Array[String] = []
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
	return lines


## What is wrong, the most pressing first.
static func alerts(sim: GameSim) -> Array[String]:
	var found: Array[String] = []
	if sim.tripped:
		found.append(Lang.t("Breaker tripped"))
	if not sim.upkeep.online:
		found.append(Lang.t("No internet: users are not paying"))
	if sim.throttle() < 1.0:
		found.append(Lang.t("Too hot: running at %d%% speed", [int(sim.throttle() * 100)]))
	if sim.broke:
		found.append(Lang.t("No money: half speed, the crew stopped"))
	if sim.upkeep.dust > 0.35:
		found.append(Lang.t("Dust: %d%% less cooling", [int(sim.upkeep.dust * Upkeep.DUST_LOSS * 100.0)]))
	if sim.upkeep.wear > 0.35:
		found.append(Lang.t("Wear: %d%% less speed", [int(sim.upkeep.wear * Upkeep.WEAR_LOSS * 100.0)]))
	return found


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


static func _thousands(value: float) -> String:
	var digits := str(int(value))
	var result := ""
	while digits.length() > 3:
		result = "," + digits.right(3) + result
		digits = digits.left(-3)
	return digits + result


func _panel(parent: Node, style: StyleBox = Paper.strip(Paper.WHITE)) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", style)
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
