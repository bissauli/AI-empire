class_name Tuning
extends VBoxContainer
## How hard the PC works, how the AI studies, renting the PC out, and where the money goes.

signal chosen(reason: String)

const CHALK := Paper.PEN
const FADED := Paper.FADED
const INK := Paper.INK
const ON := Paper.YELLOW
const MODES := {"eco": "ECO", "normal": "NORMAL", "turbo": "TURBO", "overclock": "OVERCLOCK"}
const STYLES := {"careful": "CAREFUL", "normal": "NORMAL", "bold": "BOLD"}

var sim: GameSim
var buttons := {} ## "mode:eco", "style:bold", "rent" -> Button
var _mode_note: Label
var _style_note: Label
var _rent_note: Label
var _money: Label


func setup(p_sim: GameSim) -> void:
	sim = p_sim
	add_theme_constant_override("separation", 3)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_line("How hard the PC works", 22, CHALK)
	_choices("mode", MODES, sim.set_mode)
	_mode_note = _line("", 19, FADED)
	_line("How it studies", 22, CHALK)
	_choices("style", STYLES, sim.set_style)
	_style_note = _line("", 19, FADED)
	_line("Rent the PC out", 22, CHALK)
	var rent := Button.new()
	Terminal.juice(rent)
	rent.pressed.connect(func() -> void: chosen.emit(sim.set_renting(not sim.renting)))
	add_child(rent)
	buttons["rent"] = rent
	_rent_note = _line("Others pay for your PC, but it cannot train meanwhile.", 19, FADED)
	_line("Money per minute", 22, CHALK)
	_money = _line("", 19, CHALK)


func refresh() -> void:
	for key: String in buttons:
		var on := sim.renting
		if key.begins_with("mode:"):
			on = key == "mode:" + sim.mode
		elif key.begins_with("style:"):
			on = sim.model() != null and key == "style:" + sim.model().style
		Terminal._paint(buttons[key], ON if on else Paper.CREAM, INK)
	var watts := int(sim.rig_watts())
	_mode_note.text = {
		"eco": Lang.t("60%% speed for half the power: %d W. Cool and cheap.", [watts]),
		"normal": Lang.t("Full speed: %d W.", [watts]),
		"turbo": Lang.t("35%% faster, but %d W, much hotter, and it wears out three times faster.", [watts]),
		"overclock": Lang.t("70%% faster at %d W. Very hot, six times the wear, and parts can die.", [watts]),
	}[sim.mode]
	_style_note.text = {
		"careful": Lang.t("Slower, but it makes fewer mistakes: its users stay longer."),
		"normal": Lang.t("A bit of everything."),
		"bold": Lang.t("Twice as fast, but it slips: its users leave sooner."),
	}[sim.model().style if sim.model() != null else "normal"]
	(buttons["rent"] as Button).text = Lang.t("STOP RENTING") if sim.renting else Lang.t("RENT FOR $%.1f/min", [sim.rent_offer()])
	var lines: Array[String] = [
		Lang.t("Users    +$%.1f", [sim.income_per_minute() if sim.powered and sim.upkeep.online else 0.0]),
		Lang.t("Rent    +$%.1f", [(sim.rent_offer() if sim.renting and sim.upkeep.online else 0.0) + sim.rack.total("rent")]),
		Lang.t("Electricity    -$%.1f", [sim.bill()]),
		Lang.t("Wages    -$%.1f", [sim.wages()]),
		Lang.t("Total    %s$%.1f", ["+" if sim.net() >= 0.0 else "-", absf(sim.net())]),
	]
	_money.text = "\n".join(lines)


func _choices(kind: String, options: Dictionary, action: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	add_child(row)
	for id: String in options:
		var button := Button.new()
		button.text = options[id]
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		Terminal.juice(button)
		button.pressed.connect(func() -> void: chosen.emit(action.call(id)))
		row.add_child(button)
		buttons["%s:%s" % [kind, id]] = button


func _line(text: String, size_px: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", color)
	add_child(label)
	return label
