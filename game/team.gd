class_name Team
extends PanelContainer
## The team, and the résumés of whoever wants to join it. The first page has a card for each one who works here: the
## problem she takes care of, what she changes and what it costs. On the second one the player reads the résumés and invites.

signal chosen(reason: String)

const INK := Paper.INK
const CHALK := Paper.INK
const FADED := Paper.FADED

var sim: GameSim
var picked := "" ## Whose résumé is on the table.
var invite: Button
var tabs := {} ## "team" or "resumes" -> Button
var names := {} ## role -> Button
var _tab := ""
var _cards: Array[Dictionary] = [] ## {role, button, status}
var _listed := "" ## Who the cards were made for.
var _sheet := ResumeSheet.new()
var _shown_sheet: ScrollContainer
var _terms := Label.new()
var _state := Label.new()
var _blubi := Label.new()
var _quiet := Button.new()
var _job := OptionButton.new()


func setup(p_sim: GameSim) -> void:
	sim = p_sim
	var casing := Paper.folder(Color("d9a0a4"), 0.0)
	casing.pad(16)
	add_theme_stylebox_override("panel", casing)
	build()


func _exit_tree() -> void:
	if _sheet.get_parent() == null:
		_sheet.queue_free()


## Writes the open page again, as after a change of language.
func build() -> void:
	if _sheet.get_parent() != null:
		_sheet.get_parent().remove_child(_sheet)
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_cards.clear()
	names.clear()
	tabs.clear()
	invite = null
	if _tab == "":
		_tab = "team"
	_listed = str(sim.crew.hired)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 10)
	add_child(page)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	page.add_child(row)
	for entry: Array in [["team", "THE TEAM"], ["resumes", "RÉSUMÉS"]]:
		var button := _button(Lang.t(entry[1]), open_tab.bind(entry[0]), row)
		button.custom_minimum_size.x = 200
		tabs[entry[0]] = button
		Terminal._paint(button, Paper.ORANGE if entry[0] == _tab else Paper.CREAM, Paper.WHITE if entry[0] == _tab else INK)
	if _tab == "team":
		_line("Everything they do, you can do by hand. They save you the trips and are paid by the minute.", 20, INK, row)
		_build_cards(page)
	else:
		_line("They write to you when they hear that you need them. Read, invite, and ask before you sign.", 20, INK, row)
		_build_resumes(page)
	refresh()


func open_tab(tab: String) -> void:
	_tab = tab
	build()


func _build_cards(page: Node) -> void:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 9)
	scroll.add_child(column)
	for role in Crew.ORDER:
		if role in sim.crew.hired:
			_add_card(role, column)
	if sim.crew.hired.is_empty():
		var empty := _card(Paper.ORANGE, column)
		_line("Nobody works here yet. The résumés that arrive are on the other page.", 24, CHALK, empty)
	var row := _card(Color(Speech.VOICES["Blubi"][0]), column)
	_photo("blubi", "calm", "Blubi", row)
	_blubi = _line("", 20, CHALK, row)
	_job = OptionButton.new()
	_job.custom_minimum_size.x = 260
	_job.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_job.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	Terminal._paint(_job, Paper.CREAM, INK)
	for task in Mascot.TASKS:
		_job.add_item(Lang.t(Mascot.TASK_NAMES[task]))
	_job.item_selected.connect(func(index: int) -> void: chosen.emit(sim.set_task(Mascot.TASKS[index])))
	row.add_child(_job)
	_quiet = _button("", func() -> void: chosen.emit(sim.set_quiet(not sim.mascot.quiet)), row)


## The list on the left, the paper in the middle and what can be done with it on the right.
func _build_resumes(page: Node) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(row)
	var list := VBoxContainer.new()
	list.custom_minimum_size.x = 236
	list.add_theme_constant_override("separation", 6)
	row.add_child(list)
	if picked == "" or sim.hiring.status(picked, sim) in ["hired", "locked"]:
		picked = ""
		for role in Crew.ORDER:
			if picked == "" and not sim.hiring.status(role, sim) in ["hired", "locked"]:
				picked = role
	for role in Crew.ORDER:
		if role in sim.crew.hired:
			continue
		var button := _button("", func() -> void:
			picked = role
			_shown_sheet.scroll_vertical = 0
			refresh(), list)
		button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.size_flags_vertical = Control.SIZE_EXPAND_FILL
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.add_theme_font_size_override("font_size", 19)
		names[role] = button
	_shown_sheet = ScrollContainer.new()
	_shown_sheet.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_shown_sheet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_shown_sheet)
	var room := MarginContainer.new()
	room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side: String in ["left", "right", "top", "bottom"]:
		room.add_theme_constant_override("margin_" + side, 12)
	_shown_sheet.add_child(room)
	room.add_child(_sheet)
	var side := VBoxContainer.new()
	side.custom_minimum_size.x = 268
	side.add_theme_constant_override("separation", 12)
	row.add_child(side)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", Paper.sheet(0.0, 0.0, 7))
	side.add_child(card)
	_terms = _line("", 20, CHALK, card)
	_terms.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_state = _line("", 22, Paper.PEN, side)
	_state.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	invite = _button("INVITE HER", func() -> void:
		var reason := sim.invite(picked)
		if reason == "":
			Sfx.play("done", -3.0)
		chosen.emit(reason), side)
	invite.custom_minimum_size.y = 54
	Terminal._paint(invite, Paper.GREEN, Paper.CREAM)


## How many résumés have not been read.
func unread() -> int:
	return sim.hiring.fresh.size()


func refresh() -> void:
	if _tab == "team" and _listed != str(sim.crew.hired):
		build()
		return
	tabs.resumes.text = Lang.t("RÉSUMÉS") + (" (%d)" % unread() if unread() > 0 else "")
	if _tab == "resumes":
		_refresh_resumes()
		return
	for card in _cards:
		var role: String = card.role
		(card.status as Label).text = Lang.t("Not working: there is no money.") if sim.broke else Lang.t("Working for $%d/min", [int(sim.crew.wage(role))]) + ("   ·   " + Lang.t("Improved: she does 25% more") if sim.crew.has_better(role, "skill") else "")
	var next := Mascot.STAGES[sim.mascot.stage + 1] if sim.mascot.stage + 1 < Mascot.STAGES.size() else 0.0
	_blubi.text = "Blubi, %s.  %s" % [Lang.t(Mascot.TITLES[sim.mascot.stage]).to_lower(),
		Lang.t("She is as clever as your best AI. Next stage: score %d.", [int(next)]) if next > 0.0 else Lang.t("She is as clever as your best AI, and that is a lot.")]
	_job.select(Mascot.TASKS.find(sim.mascot.task))
	for i in Mascot.TASKS.size():
		_job.set_item_disabled(i, sim.mascot.stage < int(Mascot.TASK_STAGE.get(Mascot.TASKS[i], 0)))
	_quiet.text = Lang.t("WAKE UP") if sim.mascot.quiet else Lang.t("SLEEP")


func _refresh_resumes() -> void:
	if picked == "" or picked in sim.crew.hired:
		if names.keys().any(func(role: String) -> bool: return role in sim.crew.hired or (picked == "" and sim.hiring.status(role, sim) != "locked")):
			build()
			return
	for role: String in names:
		var status := sim.hiring.status(role, sim)
		var button: Button = names[role]
		button.disabled = status == "locked"
		var note: String = {"locked": Lang.t(Crew.ROLES[role].unlock), "coming": Lang.t("on her way"), "here": Lang.t("waiting for you"),
			"away": Lang.t("back in %d s", [ceili(float(sim.hiring.away.get(role, 0.0)))]), "declined": Lang.t("you said no"),
			"applied": Lang.t("NEW") if role in sim.hiring.fresh else Lang.t("asks for work")}[status]
		button.text = "%s\n%s" % ["? ? ?" if status == "locked" else Crew.ROLES[role].name, note]
		var color := Color(Speech.VOICES[Crew.ROLES[role].name][0])
		Terminal._paint(button, color.lerp(Paper.WHITE, 0.25) if role == picked else Paper.CREAM, INK)
	_shown_sheet.visible = picked != ""
	invite.visible = picked != ""
	(_terms.get_parent() as Control).visible = picked != ""
	if picked == "":
		_state.text = Lang.t("No résumés yet.") if names.size() > 0 else Lang.t("Everyone works here already.")
		return
	sim.hiring.fresh.erase(picked)
	_sheet.show_role(picked, sim)
	var who: Dictionary = Crew.ROLES[picked]
	_terms.text = "%s\n\n%s\n\n%s" % [Lang.t("Problem: %s", [Lang.t(who.problem)]), Lang.t("With her: %s", [Lang.t(who.effect)]), Lang.t("$%d when she signs, then $%d/min", [int(who.fee), int(sim.crew.wage(picked))])]
	var status := sim.hiring.status(picked, sim)
	var busy := sim.hiring.visitor
	_state.text = {"coming": Lang.t("%s is on her way to the garage.", [who.name]), "here": Lang.t("%s is sitting in the garage. Go and talk to her.", [who.name]),
		"away": Lang.t("She is working on what you told her. She will write to you.")}.get(status, Lang.t("One at a time: %s comes first.", [Crew.ROLES[busy].name]) if busy != "" else "")
	invite.disabled = busy != "" or status == "away"


func _add_card(role: String, parent: Node) -> void:
	var who: Dictionary = Crew.ROLES[role]
	var color := Color(Speech.VOICES[who.name][0])
	var row := _card(color, parent)
	_photo(role, "calm", who.name, row)
	var name_column := VBoxContainer.new()
	name_column.custom_minimum_size.x = 170
	row.add_child(name_column)
	Paper.write(_line(who.name, 34, color, name_column), Paper.title(), 34, color.darkened(0.5))
	_line(Lang.t(who.title), 23, CHALK, name_column)
	_line(Lang.t(who.category), 18, FADED, name_column)
	var facts := VBoxContainer.new()
	facts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	facts.add_theme_constant_override("separation", 0)
	row.add_child(facts)
	for fact: Array in [["Problem: %s", who.problem, Paper.RED], ["With her: %s", who.effect, Paper.GREEN], ["Without her: %s", who.without, FADED]]:
		_line(Lang.t(fact[0], [Lang.t(fact[1])]), 20, fact[2], facts)
	var status := _line("", 19, Paper.PEN, facts)
	var button := _button("LET GO", func() -> void:
		var reason := sim.dismiss(role)
		if reason == "":
			Sfx.play("remove")
		chosen.emit(reason), row)
	Terminal._paint(button, Paper.RED, Paper.CREAM)
	_cards.append({"role": role, "button": button, "status": status})


func _card(color: Color, parent: Node) -> HBoxContainer:
	var card := PanelContainer.new()
	var style := Paper.sheet(0.0, 0.0, int(color.h * 90.0))
	style.color = Paper.WHITE.lerp(color, 0.10)
	style.pad(12, 10)
	card.add_theme_stylebox_override("panel", style)
	parent.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	card.add_child(row)
	return row


func _photo(who: String, mood: String, name: String, row: Node) -> void:
	var photo := Polaroid.make(96.0, -0.04 if row.get_parent().get_index() % 2 == 0 else 0.04)
	photo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	photo.show_photo(who, mood, name)
	row.add_child(photo)


func _button(text: String, action: Callable, parent: Node) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.x = 150
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	Terminal._paint(button, Paper.CREAM, INK)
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
