class_name Extras
extends PanelContainer
## The rest of the computer, one tab each: the ranking, what users write, how things have gone, used
## parts, odd jobs and the two labs.

signal chosen(reason: String)

const TABS := [["rank", "RANKING"], ["inbox", "INBOX"], ["stats", "HISTORY"], ["used", "USED PARTS"], ["odd", "ODD JOB"], ["vision", "VISION"], ["maze", "MAZE"]]
const GRAPHS := {"money": "Money", "users": "Users", "score": "Best score online"}

var sim: GameSim
var tab := "rank"
var buttons := {} ## tab -> Button
var labs := {} ## "vision", "maze" -> LabView
var _pages := {} ## tab -> VBoxContainer
var _keys := {} ## tab -> what its list was built from
var _graphs := {}
var _old: TextModel ## The archived AI being talked to.
var _ask := LineEdit.new()
var _reply := Label.new()


func setup(p_sim: GameSim) -> void:
	sim = p_sim
	var casing := Paper.folder(Color("b9d3b0"), 0.0)
	casing.pad(16)
	add_theme_stylebox_override("panel", casing)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	add_child(row)
	var rail := VBoxContainer.new()
	rail.custom_minimum_size.x = 180
	rail.add_theme_constant_override("separation", 7)
	row.add_child(rail)
	for entry: Array in TABS:
		var button := Button.new()
		button.text = entry[1]
		button.custom_minimum_size.y = 46
		Terminal.juice(button)
		button.pressed.connect(open_tab.bind(entry[0]))
		rail.add_child(button)
		buttons[entry[0]] = button
	var sheet := PanelContainer.new()
	sheet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := Paper.sheet(0.0, 0.0, 9)
	style.pad(24, 18)
	sheet.add_theme_stylebox_override("panel", style)
	row.add_child(sheet)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sheet.add_child(scroll)
	var stack := VBoxContainer.new()
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(stack)
	for entry: Array in TABS:
		var page := VBoxContainer.new()
		page.add_theme_constant_override("separation", 8)
		stack.add_child(page)
		_pages[entry[0]] = page
	for kind: String in ["vision", "maze"]:
		var view := LabView.new()
		view.setup(sim, kind)
		view.chosen.connect(func(reason: String) -> void: chosen.emit(reason))
		_pages[kind].add_child(view)
		labs[kind] = view
	_ask.placeholder_text = "Say something to it and press Enter"
	_ask.text_submitted.connect(func(text: String) -> void:
		if _old != null:
			_reply.text = "> %s %s" % [TextModel.clean(text), _old.complete(text)])
	open_tab(tab)


func open_tab(to: String) -> void:
	tab = to
	for key: String in _pages:
		(_pages[key] as Control).visible = key == tab
		Terminal._paint(buttons[key], Paper.ORANGE if key == tab else Paper.CREAM, Paper.WHITE if key == tab else Paper.INK)
	_keys.clear()
	refresh()


## After a change of language.
func rebuild() -> void:
	_keys.clear()
	refresh()


## What waits to be seen: lines to read and parts to sell.
func unread() -> int:
	return sim.inbox.lines.size()


func refresh() -> void:
	if sim == null or not _pages.has(tab):
		return
	if labs.has(tab):
		(labs[tab] as LabView).refresh()
		return
	match tab:
		"rank": _refresh_rank()
		"inbox": _refresh_inbox()
		"stats": _refresh_stats()
		"used": _refresh_used()
		"odd": _refresh_odd()


## Clears the page and returns it when `key` differs from what it shows; otherwise null.
func _fresh(key: Variant) -> VBoxContainer:
	var text := "%s|%s" % [Lang.code, str(key)]
	if _keys.get(tab) == text:
		return null
	_keys[tab] = text
	var page: VBoxContainer = _pages[tab]
	for child in page.get_children():
		page.remove_child(child)
		if child != _ask and child != _reply:
			child.queue_free()
	return page


func _refresh_rank() -> void:
	var table := sim.market.ranking(sim)
	var page := _fresh([table, roundi(sim.market.reputation)])
	if page == null:
		return
	_title(Lang.t("The AIs out there"), page)
	for i in table.size():
		var entry := table[i]
		_line("%d.  %s   —   %.1f%s" % [i + 1, entry.name, entry.score, "   " + Lang.t("(yours)") if entry.you else ""], 30 if entry.you else 26, Paper.MAROON if entry.you else Paper.PEN, page)
	if sim.published.is_empty():
		_line(Lang.t("Publish an AI to enter. The rivals wait for you to start."), 22, Paper.FADED, page)
	else:
		_line(Lang.t("Behind the best one your users leave faster."), 22, Paper.FADED, page)
	_title(Lang.t("Your reputation: %d of 100", [roundi(sim.market.reputation)]), page)
	_line(Lang.t("Jobs done on time raise it; late, dropped or shady ones lower it. It brings users and better clients."), 22, Paper.FADED, page)


func _refresh_inbox() -> void:
	var page := _fresh([sim.inbox.lines, sim.inbox.review, sim.crew.working("curator", sim)])
	if page == null:
		return
	_title(Lang.t("What your users write"), page)
	if sim.crew.working("curator", sim):
		_line(Lang.t("Your data curator reads it all for you."), 24, Paper.GREEN, page)
		return
	_button(Lang.t("CHECK IT MYSELF: ON") if sim.inbox.review else Lang.t("CHECK IT MYSELF: OFF"), func() -> void: chosen.emit(sim.set_review(not sim.inbox.review)), page)
	_line(Lang.t("Keep what makes sense and throw out the rubbish. With checking off, everything goes into the AI you are working on."), 21, Paper.FADED, page)
	if sim.inbox.lines.is_empty():
		_line(Lang.t("Nothing to read. Users write while your AI is online."), 24, Paper.PEN, page)
	for i in sim.inbox.lines.size():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		page.add_child(row)
		_line(sim.inbox.lines[i], 25, Paper.PEN, row).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_button(Lang.t("KEEP"), func() -> void: chosen.emit(sim.accept_line(i)), row, Paper.GREEN)
		_button(Lang.t("THROW OUT"), func() -> void: chosen.emit(sim.reject_line(i)), row, Paper.RED)


func _refresh_stats() -> void:
	var page := _fresh([sim.history.archive.size()])
	if page != null:
		_graphs.clear()
		_old = null
		_reply.text = ""
		_title(Lang.t("The last hour"), page)
		for key: String in GRAPHS:
			_graphs[key] = [_line("", 22, Paper.PEN, page), Control.new()]
			var graph: Control = _graphs[key][1]
			graph.custom_minimum_size.y = 74
			graph.draw.connect(_draw_graph.bind(key, graph))
			page.add_child(graph)
		_title(Lang.t("AIs you deleted"), page)
		if sim.history.archive.is_empty():
			_line(Lang.t("Delete an AI and it stays here: you can talk to it again."), 22, Paper.FADED, page)
		for i in sim.history.archive.size():
			_button(str(sim.history.archive[i].get("name", "?")), func() -> void:
				_old = sim.history.recall(i)
				_reply.text = "" if _old == null else Lang.t("%s is listening.", [_old.title])
				_ask.grab_focus(), page)
		if not sim.history.archive.is_empty():
			page.add_child(_ask)
			_reply.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_reply.add_theme_font_size_override("font_size", 26)
			_reply.add_theme_color_override("font_color", Paper.MAROON)
			page.add_child(_reply)
	for key: String in _graphs:
		var list: Array = sim.history.samples[key]
		(_graphs[key][0] as Label).text = "%s: %s" % [Lang.t(GRAPHS[key]), "-" if list.is_empty() else str(snappedf(float(list[-1]), 0.1))]
		(_graphs[key][1] as Control).queue_redraw()


func _draw_graph(key: String, graph: Control) -> void:
	var area := graph.size
	graph.draw_rect(Rect2(Vector2.ZERO, area), Paper.WHITE)
	graph.draw_rect(Rect2(Vector2.ZERO, area), Color(Paper.INK, 0.5), false, 1.5)
	var list: Array = sim.history.samples[key]
	if list.size() < 2:
		return
	var top := 1.0
	for value: float in list:
		top = maxf(top, value)
	var points := PackedVector2Array()
	for i in list.size():
		points.append(Vector2(8.0 + (area.x - 16.0) * i / float(list.size() - 1), area.y - 6.0 - (area.y - 12.0) * float(list[i]) / top))
	graph.draw_polyline(points, Paper.RED, 2.5, true)


func _refresh_used() -> void:
	var used := sim.used
	var page := _fresh([used.offers, used.scrap, sim.money >= 0.0, used.offers.map(func(item: Dictionary) -> bool: return sim.money >= float(item.price))])
	if page == null:
		return
	_title(Lang.t("Used parts"), page)
	_line(Lang.t("Cheap, and nobody knows if they work. Fit one and turn the PC on to find out."), 22, Paper.FADED, page)
	if used.offers.is_empty():
		_line(Lang.t("Sold out. More will turn up."), 24, Paper.PEN, page)
	for i in used.offers.size():
		var offer := used.offers[i]
		var row := HBoxContainer.new()
		page.add_child(row)
		_line(Lang.t("%s  (new: $%d)", [PartDB.display_name(offer.id), int(PartDB.price(offer.id))]), 25, Paper.PEN, row).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_button(Lang.t("BUY $%d", [int(offer.price)]), func() -> void: chosen.emit(sim.buy_used(i)), row, Paper.GREEN).disabled = sim.money < float(offer.price)
	_title(Lang.t("Dead parts"), page)
	if used.scrap.is_empty():
		_line(Lang.t("None. Overclocking, neglect and bad luck with used parts make them."), 22, Paper.FADED, page)
	for i in used.scrap.size():
		var row := HBoxContainer.new()
		page.add_child(row)
		_line(PartDB.display_name(used.scrap[i]), 25, Paper.PEN, row).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_button(Lang.t("SELL FOR $%d", [Used.worth(used.scrap[i])]), func() -> void: chosen.emit(sim.sell_scrap(i)), row)


func _refresh_odd() -> void:
	var odd := sim.odd
	var open := odd.open_for(sim)
	if open and odd.line == "":
		odd.next(sim._rng)
	var page := _fresh([open, odd.line, odd.right, odd.wrong])
	if page == null:
		return
	_title(Lang.t("Labelling data for others"), page)
	if not open:
		_line(Lang.t("This work is only offered when you have less than $%d.", [int(OddJob.UNDER)]), 24, Paper.PEN, page)
		return
	_line(Lang.t("Is this a real sentence or rubbish? Right: +$%d. Wrong: -$%d.", [int(OddJob.PAY), int(OddJob.FINE)]), 22, Paper.FADED, page)
	_line("\"%s\"" % odd.line, 34, Paper.MAROON, page)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	page.add_child(row)
	_button(Lang.t("REAL"), func() -> void: chosen.emit(sim.answer_odd(false)), row, Paper.GREEN)
	_button(Lang.t("RUBBISH"), func() -> void: chosen.emit(sim.answer_odd(true)), row, Paper.RED)
	_line(Lang.t("Right: %d   Wrong: %d", [odd.right, odd.wrong]), 22, Paper.PEN, page)


func _title(text: String, parent: Node) -> void:
	Paper.write(_line(text, 28, Paper.MAROON, parent), Paper.title(), 28, Paper.MAROON)


func _line(text: String, size_px: int, color: Color, parent: Node) -> Label:
	var label := Label.new()
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if parent is HBoxContainer:
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func _button(text: String, action: Callable, parent: Node, color: Color = Paper.CREAM) -> Button:
	var button := Button.new()
	button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	button.text = text
	button.custom_minimum_size.y = 40
	Terminal._paint(button, color, Paper.ink_on(color))
	Terminal.juice(button)
	button.pressed.connect(action)
	parent.add_child(button)
	return button
