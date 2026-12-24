class_name Mailbox
extends PanelContainer
## The mail of the computer: strangers who want to use the PC for a while. The jobs under way and the letters are on the
## left; the open letter, with its conditions, on the right.

signal chosen(reason: String)

const INK := Paper.INK
const FADED := Paper.FADED

var sim: GameSim
var picked := "" ## The client whose letter is open.
var letters := {} ## client -> Button
var main_button: Button ## Accept, or collect.
var pass_button: Button ## Throw the letter away, or leave the job.
var slot_button: Button
var _listed := ""
var _open := ""
var _list := VBoxContainer.new()
var _bars := {} ## client -> [ProgressBar, Label]
var _use := Label.new()
var _page := VBoxContainer.new()
var _why := Label.new()
var _sure := false ## Leaving a job half done takes two presses.


func setup(p_sim: GameSim) -> void:
	sim = p_sim
	var casing := Paper.folder(Color("a9c7d6"), 0.0)
	casing.pad(16)
	add_theme_stylebox_override("panel", casing)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	add_child(row)
	var side := VBoxContainer.new()
	side.custom_minimum_size.x = 440
	side.add_theme_constant_override("separation", 8)
	row.add_child(side)
	_use = _line("", 22, INK, side)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(scroll)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 8)
	scroll.add_child(_list)
	slot_button = _button("", func() -> void:
		var reason := sim.buy_job_slot()
		if reason == "":
			Sfx.play("success")
		chosen.emit(reason), side, Paper.YELLOW)
	var sheet := PanelContainer.new()
	sheet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := Paper.sheet(0.0, 0.0, 12)
	style.tape = 1
	style.pad(28, 26)
	sheet.add_theme_stylebox_override("panel", style)
	row.add_child(sheet)
	_page.add_theme_constant_override("separation", 12)
	sheet.add_child(_page)


## Writes everything again, as after a change of language.
func rebuild() -> void:
	_listed = ""
	_open = ""


func refresh() -> void:
	var mail := sim.bounties
	var working := mail.working()
	_use.text = Lang.t("Jobs: %d of %d   ·   using %d%% of the PC", [mail.jobs.size(), mail.slots(), roundi(mail.share() * 100.0)])
	if sim.events.id != "":
		_use.text += "\n! " + Lang.t(Events.LIST[sim.events.id].notice)
	slot_button.visible = not mail.extra
	slot_button.text = Lang.t("A third job at the same time: $%d", [int(Bounties.EXTRA_SLOT)])
	slot_button.disabled = sim.money < Bounties.EXTRA_SLOT
	var key := "%s|%s|%s" % [mail.offers.map(func(item: Dictionary) -> String: return item.id), mail.jobs.map(func(item: Dictionary) -> String: return "%s%s" % [item.id, float(item.left) <= 0.0]), picked]
	if key != _listed:
		if mail.offer(picked).is_empty() and mail.job(picked).is_empty():
			picked = mail.jobs[0].id if not mail.jobs.is_empty() else mail.offers[0].id if not mail.offers.is_empty() else ""
		_listed = key
		_sure = false
		_build_list()
		_build_page()
	for id: String in _bars:
		var item := mail.job(id)
		(_bars[id][0] as ProgressBar).value = 100.0 * (1.0 - float(item.left) / Bounties.seconds(id))
		var pace := Bounties.pace(sim)
		(_bars[id][1] as Label).text = Lang.t("done: collect $%d", [int(item.pay)]) if float(item.left) <= 0.0 else Lang.t("waiting: the PC or the internet is off") if pace <= 0.0 else Lang.t("%d s left", [ceili(float(item.left) / pace)]) + "   ·   " + Lang.t("due in %d s", [ceili(float(item.due))])
	if picked != "" and not mail.offer(picked).is_empty():
		_why.text = _obstacle(picked)
		main_button.disabled = _why.text != ""
	elif not working.is_empty() and picked != "":
		_why.text = ""


func _obstacle(id: String) -> String:
	var mail := sim.bounties
	var lack := Bounties.missing(id, sim)
	if lack != "":
		return lack
	if not sim.powered:
		return Lang.t("The rig is off.")
	if mail.jobs.size() >= mail.slots():
		return Lang.t("Every job slot is taken. Finish one first.")
	if mail.share() + float(Bounties.clients()[id].share) > 1.0:
		return Lang.t("Only %d%% of the PC is free.", [roundi((1.0 - mail.share()) * 100.0)])
	return ""


func _build_list() -> void:
	_empty(_list)
	letters.clear()
	_bars.clear()
	var mail := sim.bounties
	if not mail.jobs.is_empty():
		_heading("WORKING ON IT", _list)
	for item in mail.jobs:
		var client: Dictionary = Bounties.clients()[item.id]
		var button := _letter(item.id, Lang.t(client.contract), Lang.t(client.from), Color("cfe6c4") if float(item.left) <= 0.0 else Paper.WHITE)
		button.custom_minimum_size.y = 120
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(bar)
		bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		bar.offset_left = 14
		bar.offset_right = -14
		bar.offset_top = -20
		bar.offset_bottom = -9
		var left := _line("", 18, Paper.GREEN, button)
		left.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		left.offset_left = 14
		left.offset_right = -14
		left.offset_top = -44
		left.offset_bottom = -20
		_bars[item.id] = [bar, left]
	_heading("LETTERS", _list)
	if mail.offers.is_empty():
		_line("No letters right now. They arrive while the PC works and the internet is on.", 21, FADED, _list)
	for item in mail.offers:
		var client: Dictionary = Bounties.clients()[item.id]
		_letter(item.id, ("" if item.read else "● ") + Lang.t(client.subject), "%s   ·   $%d" % [Lang.t(client.from), int(item.pay)], Paper.CREAM if item.read else Color("fff1b8"))


func _letter(id: String, first: String, second: String, color: Color) -> Button:
	var button := _button("%s\n%s" % [first, second], func() -> void:
		picked = id
		var item := sim.bounties.offer(id)
		if not item.is_empty():
			item.read = true
		refresh(), _list, Color("ffd9a0") if id == picked else color)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.add_theme_font_override("font", Paper.hand())
	button.add_theme_font_size_override("font_size", 22)
	if not sim.bounties.job(id).is_empty():
		# The text goes at the top, over the bar.
		button.text = ""
		var label := _line("%s\n%s" % [first, second], 21, INK, button)
		label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		label.offset_left = 14
		label.offset_top = 3
	letters[id] = button
	return button


func _build_page() -> void:
	_empty(_page)
	main_button = null
	pass_button = null
	if picked == "":
		var none := _line("People who need a computer write here. A job uses part of the PC for a while and pays more than renting it out.", 26, Paper.PEN, _page)
		none.size_flags_vertical = Control.SIZE_EXPAND_FILL
		none.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		return
	var mail := sim.bounties
	var client: Dictionary = Bounties.clients()[picked]
	var job := mail.job(picked)
	var offer := mail.offer(picked)
	if not offer.is_empty():
		offer.read = true
	var finished := not job.is_empty() and float(job.left) <= 0.0
	var pay := int((offer if job.is_empty() else job).pay)
	_line(Lang.t("From: %s", [Lang.t(client.from)]), 21, FADED, _page)
	Paper.write(_line(Lang.t(client.subject), 34, Paper.MAROON, _page), Paper.title(), 34, Paper.MAROON)
	var letter := _line(Lang.t(client.thanks if finished else client.letter), 25, Paper.PEN, _page)
	letter.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", Paper.cut(Color("f7e6b5"), 5).pad(18, 12))
	_page.add_child(card)
	var terms := VBoxContainer.new()
	terms.add_theme_constant_override("separation", 2)
	card.add_child(terms)
	Paper.write(_line(Lang.t(client.contract), 26, INK, terms), Paper.title(), 26, INK)
	var rented := Bounties.rented(picked, sim.compute("tf"))
	if job.is_empty():
		_line(Lang.t("They wait %d min. Late: no pay, a fine of $%d and a worse name.", [roundi(Bounties.deadline(picked) / 60.0), roundi(pay * Bounties.LATE_FINE)]), 20, Paper.FADED, terms)
	if Bounties.is_shady(picked):
		_line(Lang.t("Shady: it costs you reputation and leaves its words in your AI."), 22, Paper.RED, terms)
	for fact: String in [
			Lang.t("Runs for %d min and uses %d%% of the PC.", [int(client.minutes), roundi(float(client.share) * 100.0)]),
			Lang.t("Pays $%d when it is done. Renting out the same part would give $%d.", [pay, roundi(rented)])]:
		_line(fact, 22, INK, terms)
	for need in Bounties.needs(picked, sim):
		var met := float(need[0]) >= float(need[1])
		_line(("✓ " if met else "✗ ") + str(need[2]), 22, Paper.GREEN if met else Paper.RED, terms)
	_why = _line("", 21, Paper.RED, _page)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_page.add_child(row)
	if finished:
		main_button = _button(Lang.t("COLLECT $%d", [pay]), _collect, row, Paper.GREEN)
	elif job.is_empty():
		main_button = _button(Lang.t("ACCEPT THE JOB"), _accept, row, Paper.GREEN)
		pass_button = _button(Lang.t("NOT INTERESTED"), _drop, row, Paper.CREAM)
	else:
		pass_button = _button(Lang.t("LEAVE THE JOB"), _drop, row, Paper.CREAM)
	for button in [main_button, pass_button]:
		if button != null:
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _accept() -> void:
	var reason := sim.accept_bounty(picked)
	if reason == "":
		Sfx.play("seat")
	chosen.emit(reason)


func _collect() -> void:
	var reason := sim.collect_bounty(picked)
	if reason == "":
		Sfx.play("success")
	chosen.emit(reason)


func _drop() -> void:
	if not sim.bounties.job(picked).is_empty() and not _sure:
		_sure = true
		pass_button.text = Lang.t("LEAVE IT WITHOUT PAY?")
		return
	var reason := sim.drop_bounty(picked)
	if reason == "":
		Sfx.play("remove")
	chosen.emit(reason)


func _heading(text: String, parent: Node) -> void:
	Paper.write(_line(Lang.t(text), 24, Paper.MAROON, parent), Paper.title(), 24, Paper.MAROON)


func _empty(box: Node) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()


func _button(text: String, action: Callable, parent: Node, color: Color) -> Button:
	var button := Button.new()
	button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	button.text = text
	button.custom_minimum_size.y = 50
	parent.add_child(button)
	Terminal._paint(button, color, Paper.ink_on(color))
	Terminal.juice(button)
	button.pressed.connect(action)
	return button


func _line(text: String, size_px: int, color: Color, parent: Node) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label
