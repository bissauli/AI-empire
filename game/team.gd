class_name Team
extends PanelContainer
## Everyone the player can hire: the problem each one takes care of, what she changes and what it costs.

signal chosen(reason: String)

const INK := Color("151815")
const CHALK := Color("e6e2d3")
const FADED := Color("9aa394")

var sim: GameSim
var _cards: Array[Dictionary] = [] ## {role, button, status}
var _blubi := Label.new()
var _quiet := Button.new()
var _job := OptionButton.new()


func setup(p_sim: GameSim) -> void:
	sim = p_sim
	var look := Theme.new()
	look.default_font = Terminal.SCREEN
	look.default_font_size = 20
	theme = look
	var casing := Terminal._casing(Color("d99aa8"))
	casing.set_content_margin_all(12)
	add_theme_stylebox_override("panel", casing)
	build()


func build() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_cards.clear()
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 9)
	scroll.add_child(column)
	_line("Everything they do, you can do by hand. They save you the trips and are paid by the minute.", 21, FADED, column)
	for role in Crew.ORDER:
		_add_card(role, column)
	var row := _card(Color(Speech.VOICES["Blubi"][0]), column)
	_blubi = _line("", 20, CHALK, row)
	_job = OptionButton.new()
	_job.custom_minimum_size.x = 260
	_job.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_job.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	Terminal._paint(_job, CHALK, INK)
	for task in Mascot.TASKS:
		_job.add_item(Lang.t(Mascot.TASK_NAMES[task]))
	_job.item_selected.connect(func(index: int) -> void: chosen.emit(sim.set_task(Mascot.TASKS[index])))
	row.add_child(_job)
	_quiet = _button("", func() -> void: chosen.emit(sim.set_quiet(not sim.mascot.quiet)), row)
	refresh()


func refresh() -> void:
	for card in _cards:
		var role: String = card.role
		var who: Dictionary = Crew.ROLES[role]
		var button: Button = card.button
		var known := role in sim.crew.known
		var hired := role in sim.crew.hired
		button.disabled = not known or (not hired and sim.money < float(who.fee))
		button.text = Lang.t("LET GO") if hired else Lang.t("HIRE $%d", [int(who.fee)]) if known else Lang.t("LOCKED")
		Terminal._paint(button, Color("c2473d") if hired else Color("7fd36b"), CHALK if hired else INK)
		(card.status as Label).text = Lang.t("Not working: there is no money.") if hired and sim.broke else Lang.t("Working for $%d/min", [int(who.wage)]) if hired else Lang.t("Available: $%d now and $%d/min", [int(who.fee), int(who.wage)]) if known else Lang.t("To meet her: %s", [Lang.t(who.unlock)])
	var next := Mascot.STAGES[sim.mascot.stage + 1] if sim.mascot.stage + 1 < Mascot.STAGES.size() else 0.0
	_blubi.text = "Blubi, %s.  %s" % [Lang.t(Mascot.TITLES[sim.mascot.stage]).to_lower(),
		Lang.t("She is as clever as your best AI. Next stage: score %d.", [int(next)]) if next > 0.0 else Lang.t("She is as clever as your best AI, and that is a lot.")]
	_job.select(Mascot.TASKS.find(sim.mascot.task))
	for i in Mascot.TASKS.size():
		_job.set_item_disabled(i, sim.mascot.stage < int(Mascot.TASK_STAGE.get(Mascot.TASKS[i], 0)))
	_quiet.text = Lang.t("WAKE UP") if sim.mascot.quiet else Lang.t("SLEEP")


func _add_card(role: String, parent: Node) -> void:
	var who: Dictionary = Crew.ROLES[role]
	var color := Color(Speech.VOICES[who.name][0])
	var row := _card(color, parent)
	var name_column := VBoxContainer.new()
	name_column.custom_minimum_size.x = 190
	row.add_child(name_column)
	_line(who.name, 30, color, name_column)
	_line(Lang.t(who.title), 20, CHALK, name_column)
	_line(Lang.t(who.category), 18, FADED, name_column)
	var facts := VBoxContainer.new()
	facts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	facts.add_theme_constant_override("separation", 0)
	row.add_child(facts)
	for fact: Array in [["Problem: %s", who.problem, Color("f08a7a")], ["With her: %s", who.effect, Color("7fd36b")], ["Without her: %s", who.without, FADED]]:
		_line(Lang.t(fact[0], [Lang.t(fact[1])]), 19, fact[2], facts)
	var status := _line("", 19, Color("f2d65c"), facts)
	var button := _button("", func() -> void:
		var reason := sim.dismiss(role) if role in sim.crew.hired else sim.hire(role)
		if reason == "":
			Sfx.play("hire" if role in sim.crew.hired else "remove")
		chosen.emit(reason), row)
	_cards.append({"role": role, "button": button, "status": status})


func _card(color: Color, parent: Node) -> HBoxContainer:
	var card := PanelContainer.new()
	var style := Terminal._box_style(Color("262c2a"))
	style.border_color = color
	style.border_width_left = 5
	card.add_theme_stylebox_override("panel", style)
	parent.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	card.add_child(row)
	return row


func _button(text: String, action: Callable, parent: Node) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.x = 150
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	Terminal._paint(button, CHALK, INK)
	Terminal.juice(button)
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _line(text: String, size_px: int, color: Color, parent: Node) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label
