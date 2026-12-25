class_name Notebook
extends CanvasLayer
## The folder: a sheet with how the garage is doing and what comes next, and one of tasks per part of the game,
## with a box to tick and a sticker for each prize collected.
## The jobs and their prizes are in sim/tasks.gd.

signal closed
signal claimed(id: String)

const TABS := ["df7638", "3f62ae", "2f7f8f", "2e7a4d", "7d1a38", "b98a1e", "5b6470"]
const GARAGE := 6 ## The page after those of Tasks.PAGES; its tab goes first.
const REFRESH := 0.5 ## Seconds between looks at the garage while its page is open.
const STICKERS := ["chip", "bolt", "paw", "star", "heart", "coin"]

var sim: GameSim
var _page := GARAGE
var _wait := 0.0
var _shown := "" ## What the garage page says now.
var _tabs: Array[Button] = []
var _list := VBoxContainer.new()
var _sheet := PanelContainer.new()
var _count := Label.new()
var _title: Cutout
var _scroll := ScrollContainer.new()


func _ready() -> void:
	layer = 4
	visible = false
	var back := ColorRect.new()
	back.color = Color(0.09, 0.06, 0.04, 0.55)
	add_child(back)
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			close())
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.theme = Paper.make_theme()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var folder := PanelContainer.new()
	folder.add_theme_stylebox_override("panel", Paper.folder())
	folder.custom_minimum_size = Vector2(900, 610)
	center.add_child(folder)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	folder.add_child(column)
	var head := HBoxContainer.new()
	column.add_child(head)
	_title = Cutout.make(Lang.t("Tasks"), 44, false)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title)
	Paper.write(_count, Paper.title(), 26, Paper.MAROON)
	head.add_child(_count)
	var leave := Button.new()
	leave.text = "X"
	leave.custom_minimum_size = Vector2(44, 40)
	leave.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	Paper.dress(leave, Paper.RED, Paper.CREAM)
	leave.pressed.connect(close)
	head.add_child(leave)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	column.add_child(row)
	for i in Tasks.PAGES.size() + 1:
		var button := Button.new()
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.focus_mode = Control.FOCUS_NONE
		button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		button.pressed.connect(func() -> void:
			_page = i
			_scroll.scroll_vertical = 0
			Sfx.play("click")
			refresh())
		row.add_child(button)
		_tabs.append(button)
	row.move_child(_tabs[GARAGE], 0)
	var paper := Paper.sheet(30.0, 40.0, 4)
	paper.margin_at = 46.0
	paper.holes = true
	paper.pad(16, 14)
	paper.content_margin_left = 56
	_sheet.add_theme_stylebox_override("panel", paper)
	_sheet.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_sheet)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_sheet.add_child(_scroll)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 10)
	_scroll.add_child(_list)


func open(p_sim: GameSim) -> void:
	sim = p_sim
	visible = true
	# It opens where there is a prize to collect, or on the state of the garage.
	var waiting := sim.tasks.waiting()
	_page = GARAGE if waiting.is_empty() else int(Tasks.find(waiting[0]).page)
	refresh()


func close() -> void:
	if visible:
		visible = false
		closed.emit()


func refresh() -> void:
	if not visible:
		return
	_title.text = Lang.t("Tasks")
	_count.text = "%d / %d   " % [sim.tasks.done.size(), Tasks.LIST.size()]
	for i in _tabs.size():
		var waiting := sim.tasks.waiting().filter(func(id: String) -> bool: return int(Tasks.find(id).page) == i).size()
		_tabs[i].text = Lang.t("Garage") if i == GARAGE else Lang.t(Tasks.PAGES[i]) + ("  (%d)" % waiting if waiting > 0 else "")
		Paper.dress(_tabs[i], Color(TABS[i]) if i == _page else Color(TABS[i]).lerp(Paper.CREAM, 0.62), Paper.CREAM if i == _page else Paper.INK)
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	_shown = ""
	if _page == GARAGE:
		_show_garage()
		return
	for task in Tasks.LIST:
		if int(task.page) == _page:
			_add(task)


func _process(delta: float) -> void:
	if not visible or _page != GARAGE:
		return
	_wait -= delta
	if _wait <= 0.0 and _shown != str(_garage_state()):
		refresh()
	elif _wait <= 0.0:
		_wait = REFRESH


## [next step, state, what is wrong, title of the list, its steps]
func _garage_state() -> Array:
	var steps := sim.checklist()
	var building := steps.any(func(step: Array) -> bool: return not step[1])
	if not building:
		steps.assign(sim.tasks.next(3).map(func(task: Dictionary) -> Array: return [Lang.t(task.text), false]))
	return [sim.guide().text, Hud.report(sim), Hud.alerts(sim), Lang.t("Build your PC") if building else Lang.t("Next tasks"), steps]


func _show_garage() -> void:
	var state := _garage_state()
	_shown = str(state)
	_wait = REFRESH
	_line(_list, state[0], Paper.title(), 27, Paper.MAROON)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 30)
	_list.add_child(columns)
	var sides: Array[VBoxContainer] = []
	for i in 2:
		var side := VBoxContainer.new()
		side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		side.add_theme_constant_override("separation", 2)
		columns.add_child(side)
		sides.append(side)
	for trouble: String in state[2]:
		_line(sides[0], trouble, Paper.hand(), 24, Paper.RED)
	for text: String in state[1]:
		_line(sides[0], text, Paper.hand(), 24, Paper.INK)
	if state[4].is_empty():
		return
	_line(sides[1], state[3], Paper.title(), 25, Paper.MAROON)
	for step: Array in state[4]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		sides[1].add_child(row)
		var box := Control.new()
		box.custom_minimum_size = Vector2(22, 20)
		box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		box.draw.connect(func() -> void: Notebook.draw_tick(box, 18.0, step[1]))
		row.add_child(box)
		_line(row, step[0], Paper.hand(), 23, Paper.FADED if step[1] else Paper.PEN)


func _line(parent: Node, text: String, font: Font, size: int, ink: Color) -> void:
	var label := Label.new()
	label.text = text
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Paper.write(label, font, size, ink)
	parent.add_child(label)


func _add(task: Dictionary) -> void:
	var done: bool = task.id in sim.tasks.done
	var paid: bool = task.id in sim.tasks.claimed
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.custom_minimum_size.y = 62
	_list.add_child(row)
	var box := Control.new()
	box.custom_minimum_size = Vector2(30, 30)
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.draw.connect(func() -> void: Notebook.draw_tick(box, 26.0, done))
	row.add_child(box)
	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	texts.add_theme_constant_override("separation", -3)
	row.add_child(texts)
	for entry: Array in [[Lang.t(task.text), 27, Paper.FADED if paid else Paper.PEN], [Lang.t(task.how), 19, Paper.FADED]]:
		var label := Label.new()
		label.text = entry[0]
		label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		Paper.write(label, Paper.hand(), entry[1], entry[2])
		texts.add_child(label)
	var side := Control.new()
	side.custom_minimum_size = Vector2(150, 54)
	side.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(side)
	if paid:
		Paper.sticker(side, STICKERS[_page], Vector2(48, 0), 56, -8.0 + float(hash(task.id) % 17))
	elif done:
		var button := Button.new()
		button.text = Lang.t("COLLECT $%d", [int(task.prize)])
		button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		Paper.dress(button, Paper.YELLOW, Paper.MAROON)
		Terminal.juice(button)
		side.add_child(button)
		button.position = Vector2(0, 6)
		button.size = Vector2(146, 42)
		button.pressed.connect(func() -> void: claimed.emit(task.id))
	else:
		var tag := Label.new()
		tag.text = "$%d" % int(task.prize)
		Paper.write(tag, Paper.title(), 26, Color(Paper.GREEN, 0.75))
		side.add_child(tag)
		tag.size = Vector2(150, 54)
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


## A box drawn by hand, with its tick.
static func draw_tick(on: CanvasItem, size: float, done: bool) -> void:
	var k := size / 26.0
	var box := PackedVector2Array([Vector2(2, 3), Vector2(22, 1), Vector2(24, 22), Vector2(3, 24), Vector2(1.5, 2)])
	on.draw_polyline(Transform2D(0.0, Vector2(k, k), 0.0, Vector2.ZERO) * box, Paper.PEN, 2.0, true)
	if done:
		on.draw_polyline(Transform2D(0.0, Vector2(k, k), 0.0, Vector2.ZERO) * PackedVector2Array([Vector2(4, 12), Vector2(11, 20), Vector2(27, -3)]), Paper.GREEN, 4.0 * k, true)
