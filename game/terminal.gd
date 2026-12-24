class_name Terminal
extends CanvasLayer
## The in-game computer: a workbench of blocks joined by cables, with a window for each job.

const PIXEL := preload("res://assets/fonts/PixelifySans.ttf")
const SCREEN := preload("res://assets/fonts/VT323-Regular.ttf")
const TYPED := Paper.TYPED

signal closed
signal failed(reason: String)

const WINDOWS := { ## page -> [title, the colour of the block it belongs to]
	"teach": ["MEMORY  >  what it reads", "f0c651"],
	"train": ["TRAINING RIG  >  watch it learn", "df7638"],
	"tune": ["TRAINING RIG  >  power and money", "df7638"],
	"talk": ["YOUR AI  >  talk to it", "5a9a68"],
	"publish": ["THE INTERNET  >  release it", "c25470"],
}
const INK := Paper.INK
const FADED := Paper.FADED
const RED := Paper.RED
const CHALK := Paper.PEN ## What is written on the paper.
const PAPER := Paper.CREAM ## What the buttons are cut from.
const DIM := Paper.FADED
const GREEN := Paper.GREEN
const YELLOW := Paper.MAROON

var sim: GameSim
var station := "" ## The sheet on the desk: "teach", "talk", "publish", "shop" or none.
var _naming := false ## The "new AI" sheet is open although there are AIs already.
var _board := Board.new()
var _boot := Boot.new()
var _pages := {} ## page -> Control
var _paper := PanelContainer.new()
var _paper_title := Label.new()
var _paper_strip := PanelContainer.new()
var _cells := MemoryCells.new()
var _watch := TrainingView.new()
var _talk_view := TalkView.new()
var _crowd := Crowd.new()
var _babble := Label.new()
var _babble_left := 0.0
var _welcome := PanelContainer.new()
var _money := Label.new()
var _models := HBoxContainer.new()
var _name := LineEdit.new()
var _welcome_back := Button.new()
var _delete := Button.new()
var _data := TextEdit.new()
var _room := Label.new()
var _worth := Label.new()
var _pack := OptionButton.new()
var _cheap := Button.new()
var _premium := Button.new()
var _shop := Shop.new()
var _homes := Homes.new()
var _team := Team.new()
var _mail := Mailbox.new()
var _extras := Extras.new()
var _more_button := Button.new()
var _mail_button := Button.new()
var _team_button := Button.new()
var _tuning := Tuning.new()
var _memory_count := Label.new()
var _memory_preview := Label.new()
var _status := Label.new()
var _train := Button.new()
var _learned := ProgressBar.new()
var _graph := Control.new()
var _face := AIFace.new()
var _title := Label.new()
var _score := Label.new()
var _online := Label.new()
var _income := Label.new()
var _release := Button.new()
var _rating := Label.new()
var _stamp := Label.new()
var _publish := Button.new()
var _note := HBoxContainer.new()
var _party := Celebration.new()
var _seen := {} ## What was already celebrated, per AI.
var _narrow := false
var _goal := Label.new()
var _goal_bar := ProgressBar.new()
var _next := Label.new()
var _loaded: Array[String] = [] ## The AI's sentences as last seen by the editor.
var _shown: TextModel ## Whose data is in the editor.
var _listed := "" ## What the row of AI buttons was built from.
var _refresh_left := 0.0
var _assess_left := -1.0
var _learned_at := 0 ## When the learned bar is due again, in milliseconds.
var _learned_of: TextModel
var _potential := 0.0 ## What the AI's saved data is worth once learned.
var _potential_of := ""
var _score_now := 0.0


func setup(p_sim: GameSim) -> void:
	sim = p_sim
	layer = 2
	var root := Control.new()
	root.theme = _make_theme()
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var desk := Desk.new()
	root.add_child(desk)
	desk.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(_board)
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_board.offset_top = 56
	_board.offset_bottom = -40
	_board.plugged.connect(_plug)
	_board.unplugged.connect(_unplug)
	_build_blocks()
	_build_top(root)
	_build_paper(root)
	root.add_child(_shop)
	_shop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shop.offset_left = 14
	_shop.offset_right = -20
	_shop.offset_top = 68
	_shop.offset_bottom = -52
	_shop.setup(sim)
	_shop.chosen.connect(_report)
	root.add_child(_homes)
	_homes.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_homes.offset_left = 14
	_homes.offset_right = -20
	_homes.offset_top = 68
	_homes.offset_bottom = -52
	_homes.setup(sim)
	_homes.chosen.connect(_report)
	root.add_child(_team)
	_team.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_team.offset_left = 14
	_team.offset_right = -20
	_team.offset_top = 68
	_team.offset_bottom = -52
	_team.setup(sim)
	_team.chosen.connect(_report)
	root.add_child(_mail)
	_mail.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_mail.offset_left = 14
	_mail.offset_right = -20
	_mail.offset_top = 68
	_mail.offset_bottom = -52
	_mail.setup(sim)
	_mail.chosen.connect(_report)
	root.add_child(_extras)
	_extras.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_extras.offset_left = 14
	_extras.offset_right = -20
	_extras.offset_top = 68
	_extras.offset_bottom = -52
	_extras.setup(sim)
	_extras.chosen.connect(_report)
	_build_welcome(root)
	var foot := _strip(root, Control.PRESET_BOTTOM_WIDE, -40, 0)
	_label(_next, 24, PAPER, foot)
	root.add_child(_party)
	_party.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_boot.font = SCREEN
	_boot.visible = false
	_boot.finished.connect(_drop_blocks)
	root.add_child(_boot)
	_boot.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false


func open() -> void:
	visible = true
	if sim.model() != null and sim.model().sentences.is_empty():
		station = "teach"
	refresh()
	_arrange(false)
	# The labels only know how tall they are once they have been laid out.
	get_tree().process_frame.connect(func() -> void: _arrange(false), CONNECT_ONE_SHOT)
	var who := sim.model().title if sim.model() != null else Lang.t("nobody")
	_boot.start(["AI EMPIRE BIOS v0.1", Lang.t("memory .............. ok"), Lang.t("cables .............. ok"), Lang.t("waking %s...", [who])] as Array[String])
	Sfx.play("power_on")
	# Unseen until the tube has warmed up, then they land on the desk.
	for block: BoardBlock in _board.blocks.values():
		block.modulate.a = 0.0


## The blocks land on the desk one after another.
func _drop_blocks() -> void:
	Sfx.play("shelve")
	var delay := 0.0
	for block: BoardBlock in _board.blocks.values():
		block.pivot_offset = block.size * 0.5
		block.scale = Vector2(1.2, 1.2)
		var tween := block.create_tween().set_parallel()
		tween.tween_property(block, "modulate:a", 1.0, 0.12).set_delay(delay)
		tween.tween_property(block, "scale", Vector2.ONE, 0.25).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		delay += 0.08


func close() -> void:
	if visible:
		# What was typed is kept even if the player forgot to save it.
		_apply_data()
		_boot.stop()
		visible = false
		closed.emit()


## After a change of language: what was written with numbers in it is written again.
func rebuild() -> void:
	_listed = ""
	_shop._cards.clear()
	_homes.rebuild()
	_team.build()
	_mail.rebuild()
	_extras.rebuild()
	if station == "publish":
		_rate()


func refresh() -> void:
	if not visible:
		return
	_money.text = "$%d" % int(sim.money)
	if station == "shop":
		_shop.refresh()
	elif station == "homes":
		_homes.refresh()
	elif station == "team":
		_team.refresh()
	elif station == "mail":
		_mail.refresh()
	elif station == "more":
		_extras.refresh()
	_refresh_models()
	if _shown != sim.model():
		_shown = sim.model()
		_load_editor()
		_talk_view.reset()
	_refresh_live()


## Puts a sheet on the desk, or clears it with "".
## The blocks spread over the whole desk, and squeeze left when a window is open.
func _arrange(animate: bool) -> void:
	var narrow := WINDOWS.has(station)
	if animate and narrow == _narrow:
		return
	_narrow = narrow
	var area := _board.size
	var width := 300.0 if narrow else minf(500.0, (area.x - 200.0) * 0.5)
	var left := 40.0 if narrow else (area.x - width * 2.0) / 3.0
	var right := 450.0 if narrow else left * 2.0 + width
	var height := (area.y - 92.0) * 0.5
	var spots := {"data": Vector2(left, 22), "rig": Vector2(right, 22), "ai": Vector2(right, 70 + height), "net": Vector2(left, 70 + height)}
	for id: String in spots:
		var block: BoardBlock = _board.blocks[id]
		if animate:
			var tween := block.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tween.tween_property(block, "position", spots[id], 0.22)
			tween.tween_property(block, "size", Vector2(width, height), 0.22)
			tween.tween_property(block, "custom_minimum_size", Vector2(width, height), 0.22)
		else:
			block.custom_minimum_size = Vector2(width, height)
			block.size = Vector2(width, height)
			block.position = spots[id]


## Big news gets a banner: a new level, the memory quality, the garage's goal.
func _celebrate_news(model: TextModel) -> void:
	var level := Rating.level(_score_now)
	if not _seen.has(model):
		_seen[model] = {"level": level, "memory": model.has_memory}
	var seen: Dictionary = _seen[model]
	if model.has_memory and not seen.memory:
		seen.memory = true
		_party.show_news(Lang.t("IT REMEMBERS!"), Lang.t("%s now recalls what you tell it. +%d score", [model.title, int(Rating.MEMORY_BONUS)]))
	elif level > int(seen.level):
		seen.level = level
		_party.show_news(Lang.t("LEVEL %d!", [level]), Lang.t("%s got smarter.", [model.title]))
	if sim.garage_done and not _seen.has("garage"):
		_seen["garage"] = true
		_party.show_news(Lang.t("GARAGE COMPLETE!"), Lang.t("Your AI is out in the world. Keep going: bigger PC, better AI, a server rack."))


func go(to: String) -> void:
	if station == "teach" and to != "teach" and not _apply_data():
		return
	station = to
	_naming = false
	_learned_at = 0
	_arrange(true)
	if to == "talk":
		_talk_view.reset()
	if to == "publish":
		_rate()
	refresh()
	if WINDOWS.has(to):
		# A window pops open instead of just appearing.
		_paper.pivot_offset = _paper.size * 0.5
		_paper.scale = Vector2(0.92, 0.92)
		_paper.create_tween().tween_property(_paper, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _plug(link: String) -> void:
	Sfx.play("plug")
	if link == "train":
		if _apply_data():
			_report(sim.set_training(true))
			if sim.training:
				go("train")
	elif link == "net":
		_do_publish()
		go("publish")


func _unplug(link: String) -> void:
	Sfx.play("remove")
	if link == "train":
		_report(sim.set_training(false))
	elif link == "net":
		go("publish")


func _process(delta: float) -> void:
	if visible and station == "train":
		_watch.update(delta, sim.model(), _learned.value / 100.0)
	_babble_left -= delta
	if visible and _babble_left <= 0.0:
		_babble_left = 3.5
		_mumble()
	_refresh_left -= delta
	if _assess_left > 0.0:
		_assess_left -= delta
		if _assess_left <= 0.0:
			_show_worth()
	if visible and _refresh_left <= 0.0:
		_refresh_left = 0.25
		_money.text = "$%d" % int(sim.money)
		_refresh_live()
		if station == "shop":
			_shop.refresh()
		elif station == "homes":
			_homes.refresh()
		elif station == "team":
			_team.refresh()
		elif station == "mail":
			_mail.refresh()
		elif station == "more":
			_extras.refresh()


# --- Building ---

static func _box_style(color: Color, _border: Color = Color.TRANSPARENT, shadow: int = 0) -> Paper:
	var style := Paper.cut(color)
	style.shade = 0.3 if shadow > 0 else 0.0
	return style.pad(8)


static func _paint(button: Button, color: Color, ink: Color) -> void:
	Paper.dress(button, color, ink)


func _make_theme() -> Theme:
	return Paper.make_theme()


func _font(node: Control, font: Font) -> void:
	node.add_theme_font_override("font", font)


## The school sheet every window is written on, with a heading of its station's colour.
static func _casing(color: Color) -> Paper:
	var style := Paper.sheet(30.0, 88.0, 3)
	style.band = 50.0
	style.band_color = color
	style.tape = 1
	return style.pad(4)


## Room for the title over the heading that the sheet already has.
static func _heading() -> StyleBoxEmpty:
	var empty := StyleBoxEmpty.new()
	empty.content_margin_left = 16
	empty.content_margin_right = 6
	empty.content_margin_top = 4
	empty.content_margin_bottom = 4
	return empty


## The coloured strip with a window's name, as on the blocks.
func _window_strip(title: Label, color: Color, parent: Node) -> void:
	var strip := PanelContainer.new()
	strip.add_theme_stylebox_override("panel", _heading())
	parent.add_child(strip)
	_label(title, 27, PAPER, strip)
	_font(title, Paper.title())


func _padded(parent: Node) -> VBoxContainer:
	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 10)
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(margin)
	return _box(VBoxContainer.new(), 9, margin) as VBoxContainer


func _box(box: BoxContainer, separation: int, parent: Node) -> BoxContainer:
	box.add_theme_constant_override("separation", separation)
	parent.add_child(box)
	return box


func _label(label: Label, size: int, color: Color, parent: Node) -> Label:
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(label)
	return label


func _text(text: String, size: int, color: Color, parent: Node) -> Label:
	var label := Label.new()
	label.text = text
	return _label(label, size, color, parent)


func _strip(root: Control, preset: Control.LayoutPreset, top: int, bottom: int) -> HBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Paper.plank())
	root.add_child(panel)
	panel.set_anchors_and_offsets_preset(preset)
	panel.offset_top = top
	panel.offset_bottom = bottom
	return _box(HBoxContainer.new(), 10, panel) as HBoxContainer


func _build_top(root: Control) -> void:
	var top := _strip(root, Control.PRESET_TOP_WIDE, 0, 56)
	_box(_models, 8, top)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)
	_money.add_theme_font_size_override("font_size", 26)
	_note.add_theme_constant_override("separation", 10)
	top.add_child(_note)
	_label(_goal, 24, PAPER, _note)
	_font(_goal, Paper.title())
	_goal.autowrap_mode = TextServer.AUTOWRAP_OFF
	_goal_bar.max_value = 100.0
	_goal_bar.show_percentage = false
	_goal_bar.custom_minimum_size = Vector2(150, 16)
	_goal_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_note.add_child(_goal_bar)
	var gap := Control.new()
	gap.custom_minimum_size.x = 16
	top.add_child(gap)
	_money.add_theme_color_override("font_color", Paper.YELLOW)
	_font(_money, Paper.title())
	_money.add_theme_font_size_override("font_size", 34)
	top.add_child(_money)
	var shop := _button("SHOP", func() -> void: go("" if station == "shop" else "shop"))
	_paint(shop, Paper.YELLOW, INK)
	top.add_child(shop)
	var homes := _button("HOMES", func() -> void: go("" if station == "homes" else "homes"))
	_paint(homes, Paper.CREAM, INK)
	top.add_child(homes)
	_team_button = _button("", func() -> void: go("" if station == "team" else "team"))
	_paint(_team_button, Paper.PINK, INK)
	top.add_child(_team_button)
	_mail_button = _button("", func() -> void: go("" if station == "mail" else "mail"))
	_paint(_mail_button, Color("a9c7d6"), INK)
	top.add_child(_mail_button)
	_more_button = _button("", func() -> void: go("" if station == "more" else "more"))
	_paint(_more_button, Color("b9d3b0"), INK)
	top.add_child(_more_button)
	var leave := _button("X  ESC", close)
	_paint(leave, Paper.RED, PAPER)
	top.add_child(leave)


func _block(id: String, title: String, color: Color, at: Vector2) -> BoardBlock:
	var block := BoardBlock.new()
	block.setup(title, color)
	block.position = at
	block.custom_minimum_size = Vector2(300, 236)
	_board.add_child(block)
	_board.blocks[id] = block
	return block


func _build_blocks() -> void:
	var memory := _block("data", "1. MEMORY", Color("f0c651"), Vector2(40, 30))
	_label(_memory_count, 23, DIM, memory.body)
	_cells.custom_minimum_size.y = 68
	memory.body.add_child(_cells)
	_memory_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_memory_preview.clip_text = true
	_label(_memory_preview, 19, CHALK, memory.body)
	_font(_memory_preview, TYPED)
	_memory_preview.add_theme_font_size_override("font_size", 16)
	_memory_preview.autowrap_mode = TextServer.AUTOWRAP_OFF
	memory.body.add_child(_button("WRITE", func() -> void: go("teach")))

	var rig := _block("rig", "2. TRAINING RIG", Color("df7638"), Vector2(450, 30))
	_label(_status, 18, CHALK, rig.body)
	_status.add_theme_font_size_override("font_size", 21)
	_graph.custom_minimum_size.y = 56
	_graph.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_graph.draw.connect(_draw_graph)
	rig.body.add_child(_graph)
	_learned.max_value = 100.0
	_learned.custom_minimum_size.y = 26
	rig.body.add_child(_learned)
	_train = _button("START", func() -> void:
		if sim.training or _apply_data():
			_report(sim.set_training(not sim.training)))
	var row := _box(HBoxContainer.new(), 8, rig.body)
	_train.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_train)
	row.add_child(_button("WATCH", func() -> void: go("train")))
	row.add_child(_button("TUNE", func() -> void: go("tune")))
	rig.out_side = SIDE_BOTTOM

	var ai := _block("ai", "3. YOUR AI", GREEN, Vector2(450, 340))
	ai.in_side = SIDE_TOP
	ai.out_side = SIDE_LEFT
	_label(_title, 24, CHALK, ai.body).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label(_babble, 20, GREEN, ai.body).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_babble.custom_minimum_size.y = 40
	_babble.max_lines_visible = 2
	_face.custom_minimum_size = Vector2(200, 62)
	_face.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ai.body.add_child(_face)
	_label(_score, 16, YELLOW, ai.body).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_font(_score, Paper.title())
	_score.add_theme_font_size_override("font_size", 22)
	var actions := _box(HBoxContainer.new(), 8, ai.body)
	var talk := _button("TALK", func() -> void: go("talk"))
	talk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(talk)
	_delete = _button("DELETE", _ask_delete)
	actions.add_child(_delete)

	var net := _block("net", "4. THE INTERNET", Color("c25470"), Vector2(40, 340))
	net.in_side = SIDE_RIGHT
	_label(_online, 34, CHALK, net.body)
	_label(_income, 24, GREEN, net.body)
	_font(_online, Paper.title())
	_font(_income, Paper.title())
	_crowd.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_crowd.clip_contents = true
	net.body.add_child(_crowd)
	_release = _button("RELEASE", func() -> void: go("publish"))
	net.body.add_child(_release)

	_board.links = [
		{"id": "train", "from": "data", "to": "rig", "on": false, "flow": false},
		{"id": "model", "from": "rig", "to": "ai", "on": true, "flow": false},
		{"id": "net", "from": "ai", "to": "net", "on": false, "flow": false},
	]


## The window that opens on the right.
func _build_paper(root: Control) -> void:
	root.add_child(_paper)
	_paper.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	_paper.offset_left = -500
	_paper.offset_right = -14
	_paper.offset_top = 68
	_paper.offset_bottom = -52
	var framed := _box(VBoxContainer.new(), 0, _paper)
	framed.add_child(_paper_strip)
	var head_row := _box(HBoxContainer.new(), 8, _paper_strip)
	_label(_paper_title, 27, PAPER, head_row)
	_font(_paper_title, Paper.title())
	head_row.add_child(_button("X", func() -> void: go("")))
	var column := _padded(framed)
	_build_teach(_page("teach", column))
	_watch.setup(sim)
	_page("train", column).add_child(_watch)
	_tuning.setup(sim)
	_tuning.chosen.connect(_report)
	_page("tune", column).add_child(_tuning)
	_build_talk(_page("talk", column))
	_build_publish(_page("publish", column))


func _page(key: String, parent: Node) -> VBoxContainer:
	var page := _box(VBoxContainer.new(), 8, parent) as VBoxContainer
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_pages[key] = page
	return page


func _build_welcome(root: Control) -> void:
	_welcome.add_theme_stylebox_override("panel", _casing(GREEN))
	var centre := CenterContainer.new()
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(centre)
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	centre.add_child(_welcome)
	_welcome.custom_minimum_size = Vector2(520, 0)
	var framed := _box(VBoxContainer.new(), 0, _welcome)
	var heading := Label.new()
	heading.text = "NEW AI"
	_window_strip(heading, GREEN, framed)
	var page := _padded(framed)
	var egg := AIFace.new()
	egg.custom_minimum_size = Vector2(0, 110)
	page.add_child(egg)
	_text("It knows nothing.\nAll it will ever say, it learns from you.", 24, CHALK, page).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.placeholder_text = "Name of the newborn"
	_name.max_length = 24
	_name.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.add_theme_font_size_override("font_size", 24)
	_name.text_submitted.connect(func(_value: String) -> void: _create())
	page.add_child(_name)
	var start := _button("SWITCH IT ON", _create)
	_paint(start, GREEN, PAPER)
	start.add_theme_font_size_override("font_size", 22)
	page.add_child(start)
	_welcome_back = _button("not now", func() -> void:
		_naming = false
		refresh())
	_welcome_back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	page.add_child(_welcome_back)


func _build_teach(page: VBoxContainer) -> void:
	_text("One sentence per line. Pick a topic and repeat patterns, changing one or two words.", 20, FADED, page)
	_data.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_data.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_data.placeholder_text = "my dog likes to run\nmy dog likes to sleep\nmy cat likes to run"
	_data.text_changed.connect(func() -> void:
		_refresh_room()
		_assess_left = 0.5)
	_font(_data, TYPED)
	_data.add_theme_font_size_override("font_size", 18)
	page.add_child(_data)
	_label(_room, 20, FADED, page)
	_label(_worth, 20, RED, page)
	var save := _button("SAVE", func() -> void: go(""))
	_paint(save, Paper.YELLOW, INK)
	page.add_child(save)
	_text("Out of ideas? Buy sentences:", 20, FADED, page)
	for id: String in DataPacks.all():
		_pack.add_item(str(DataPacks.all()[id].name))
		_pack.set_item_metadata(_pack.item_count - 1, id)
	page.add_child(_pack)
	var row := _box(HBoxContainer.new(), 10, page)
	_cheap = _button("", func() -> void: _buy_data(false))
	_cheap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_cheap)
	_premium = _button("", func() -> void: _buy_data(true))
	_premium.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_premium)


func _build_talk(page: VBoxContainer) -> void:
	_talk_view.setup(sim)
	page.add_child(_talk_view)


func _build_publish(page: VBoxContainer) -> void:
	_text("People pay by the minute and drift away with time. New sentences and a better score bring new ones.", 20, FADED, page)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(scroll)
	_label(_rating, 17, CHALK, scroll)
	_font(_rating, TYPED)
	_stamp.text = "* ONLINE *"
	_font(_stamp, Paper.title())
	_stamp.add_theme_font_size_override("font_size", 38)
	_stamp.rotation = -0.03
	_stamp.add_theme_color_override("font_color", GREEN)
	_stamp.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_child(_stamp)
	_publish = _button("PUBLISH", func() -> void: _do_publish())
	_paint(_publish, Color("c25470"), PAPER)
	_publish.add_theme_font_size_override("font_size", 22)
	page.add_child(_publish)


func _refresh_models() -> void:
	var key := "%d|%d|" % [sim.active_model, sim.model_slots()]
	for model in sim.models:
		key += "%s;" % model.title
	if key == _listed:
		return
	_listed = key
	for child in _models.get_children():
		_models.remove_child(child)
		child.queue_free()
	for i in sim.models.size():
		var button := _button(sim.models[i].title, func() -> void:
			if _apply_data():
				_naming = false
				_report(sim.select_model(i)))
		if i == sim.active_model:
			_paint(button, GREEN, PAPER)
		_models.add_child(button)
	if not sim.models.is_empty() and sim.models.size() < sim.model_slots():
		_models.add_child(_button("+", func() -> void:
			if _apply_data():
				_naming = true
				refresh()))


func _refresh_live() -> void:
	_take_new_sentences()
	var model := sim.model()
	var full := station in ["shop", "homes", "team", "mail", "more"]
	var unread := sim.bounties.unread()
	_mail_button.text = Lang.t("MAIL") + (" (%d)" % unread if unread > 0 else "")
	_team_button.text = Lang.t("TEAM") + (" (%d)" % _team.unread() if _team.unread() > 0 else "")
	var welcome := not full and (model == null or _naming)
	_welcome.visible = welcome
	_welcome_back.visible = model != null
	_note.visible = not welcome and model != null
	_paper.visible = WINDOWS.has(station) and not welcome
	_shop.visible = station == "shop"
	_homes.visible = station == "homes"
	_team.visible = station == "team"
	_mail.visible = station == "mail"
	_extras.visible = station == "more"
	_more_button.text = Lang.t("MORE") + (" (%d)" % _extras.unread() if _extras.unread() > 0 else "")
	if station == "tune":
		_tuning.refresh()
	for block: BoardBlock in _board.blocks.values():
		block.visible = model != null and not welcome and not full
	for key: String in _pages:
		(_pages[key] as Control).visible = key == station
	if WINDOWS.has(station):
		var color := Color(WINDOWS[station][1])
		_paper_title.text = Lang.t(WINDOWS[station][0])
		_paper.add_theme_stylebox_override("panel", _casing(color))
		_paper_strip.add_theme_stylebox_override("panel", _heading())
		_paper_title.add_theme_color_override("font_color", Paper.ink_on(color))

	var learned := 0.0
	if model != null:
		# Measuring costs a few frames' worth of work with a lot of data, so not on every refresh.
		if model != _learned_of or Time.get_ticks_msec() >= _learned_at:
			_learned_of = model
			_learned_at = Time.get_ticks_msec() + 1500
			_learned.value = Rating.learned(model) * 100.0
		learned = _learned.value / 100.0
		var data := "|".join(model.sentences)
		if data != _potential_of:
			_potential_of = data
			_potential = float(Rating.assess(model.sentences).potential)
	_score_now = Rating.total(model, _potential, learned) if model != null else 0.0

	var blocker := sim.training_blocker()
	_delete.visible = model != null
	_data.editable = model != null
	_train.text = Lang.t("STOP") if sim.training else Lang.t("START")
	_paint(_train, Paper.YELLOW if sim.training else PAPER, INK)
	_publish.disabled = model == null
	_cheap.text = Lang.t("used, with junk $%d", [int(DataPacks.price(false))])
	_premium.text = Lang.t("clean $%d", [int(DataPacks.price(true))])
	_cheap.disabled = model == null or sim.money < DataPacks.price(false)
	_premium.disabled = model == null or sim.money < DataPacks.price(true)

	var released := model != null and model.published_score > 0.0
	_stamp.visible = released
	_board.links[0].on = sim.training
	_board.links[0].flow = sim.training
	_board.links[1].flow = sim.training
	_board.links[2].on = released
	_board.links[2].flow = released and sim.users() >= 1.0
	(_board.blocks["data"] as BoardBlock).active = sim.training
	(_board.blocks["rig"] as BoardBlock).active = sim.training
	(_board.blocks["ai"] as BoardBlock).active = sim.training
	(_board.blocks["net"] as BoardBlock).active = _board.links[2].flow
	if model != null:
		_refresh_blocks(model, blocker)
		_celebrate_news(model)
	_refresh_guide(model, blocker)
	_refresh_room()
	_graph.queue_redraw()


## It talks to itself on its block: nonsense at first, better as it learns.
func _mumble() -> void:
	var model := sim.model()
	if model == null or model.sentences.is_empty():
		_babble.text = "..."
		return
	var first: String = model.sentences.pick_random().get_slice(" ", 0)
	_babble.text = "\"%s %s\"" % [first, model.complete(first)]


func _refresh_blocks(model: TextModel, blocker: String) -> void:
	var limit := sim.memory_limit()
	_memory_count.text = Lang.t("%d / %d sentences", [model.sentences.size(), limit.sentences])
	_cells.show_use(model.sentences.size(), int(limit.sentences))
	_crowd.users = int(sim.users())
	var lines: Array[String] = []
	for line in model.sentences.slice(maxi(0, model.sentences.size() - 2)):
		lines.append("> " + line)
	_memory_preview.text = Lang.t("(empty)") if lines.is_empty() else "\n".join(lines)
	_status.text = Lang.t("learning...") if sim.training else blocker if blocker != "" else Lang.t("rented out: not training") if sim.renting else Lang.t("plug the cable to start")
	var level := Rating.level(_score_now)
	_title.text = model.title
	_face.level = level
	_talk_view.set_look(level, "asleep" if model.sentences.is_empty() else "learning" if sim.training else "idle")
	_face.mood = "asleep" if model.sentences.is_empty() else "learning" if sim.training else "idle"
	_score.text = Lang.t("SCORE %.1f   LVL %d", [_score_now, level]) + ("   + " + Lang.t("MEMORY") if model.has_memory else "")
	_online.text = Lang.t("%d users", [int(sim.users())])
	_income.text = Lang.t("no internet") if not sim.upkeep.online else Lang.t("+$%d / min", [int(sim.earning())])


## The note on the desk: the long goal, and the next thing to do in the bottom bar.
func _refresh_guide(model: TextModel, blocker: String) -> void:
	if sim.garage_done:
		var level := Rating.level(_score_now)
		var target: float = Rating.LEVELS[mini(level, Rating.LEVELS.size()) - 1]
		_goal.text = Lang.t("NEXT: score %d", [int(target)])
		_goal_bar.value = clampf(_score_now / target, 0.0, 1.0) * 100.0
	else:
		_goal.text = Lang.t("GOAL: publish with %d", [int(GameSim.GOAL_SCORE)])
		_goal_bar.value = clampf(_score_now / GameSim.GOAL_SCORE, 0.0, 1.0) * 100.0
	var why := Lang.t("Name your AI.")
	if model != null:
		if model.sentences.size() < Rating.MIN_SENTENCES and TextModel.parse(_data.text).size() >= Rating.MIN_SENTENCES:
			why = Lang.t("Press SAVE.")
		elif model.sentences.size() < Rating.MIN_SENTENCES:
			why = Lang.t("Press WRITE and teach %s at least %d sentences.", [model.title, Rating.MIN_SENTENCES])
		elif _potential <= 0.0:
			why = Lang.t("Your sentences have nothing in common yet. Repeat a pattern.")
		elif _learned.value < 80.0:
			why = blocker if blocker != "" else Lang.t("Let it train. It keeps going if you leave the computer.") if sim.training else Lang.t("Drag a cable from MEMORY to the TRAINING RIG.")
		elif model.published_score <= 0.0:
			why = Lang.t("It is ready. Drag a cable from YOUR AI to THE INTERNET.")
		else:
			why = Lang.t("Talk to it, teach it more, or buy better parts in the SHOP.")
	if station == "shop":
		why = Lang.t("What you buy waits on the shelf. Press SHOP again to go back.")
	elif station == "homes":
		why = Lang.t("Press HOMES again to go back.")
	elif station == "team":
		why = Lang.t("Press TEAM again to go back.")
	elif station == "more":
		why = Lang.t("Press MORE again to go back.")
	elif not sim.upkeep.online:
		why = Lang.t("The internet is down. Restart the router, next to this computer.")
	_next.text = ">  " + why


func _refresh_room() -> void:
	var lines := TextModel.parse(_data.text)
	var limit := sim.memory_limit()
	var words := TextModel.word_count(lines)
	_room.text = Lang.t("%d / %d sentences    %d / %d words", [lines.size(), limit.sentences, words, limit.words])
	_room.add_theme_color_override("font_color", RED if lines.size() > int(limit.sentences) or words > int(limit.words) else FADED)


func _load_editor() -> void:
	_loaded = _shown.sentences.duplicate() if _shown != null else ([] as Array[String])
	_data.text = "\n".join(_loaded)
	_show_worth()


## Users write while the computer is open: their sentences join what is being edited.
func _take_new_sentences() -> void:
	if _shown == null or _shown != sim.model() or _shown.sentences == _loaded:
		return
	for line in _shown.sentences:
		if not line in _loaded:
			_data.text += ("" if _data.text == "" or _data.text.ends_with("\n") else "\n") + line
	_loaded = _shown.sentences.duplicate()
	_show_worth()


func _show_worth() -> void:
	_assess_left = -1.0
	var lines := TextModel.parse(_data.text)
	var worth := Rating.assess(lines)
	if lines.is_empty():
		_worth.text = ""
	elif int(worth.counted) < Rating.MIN_SENTENCES:
		_worth.text = Lang.t("Worth nothing yet: %d of %d different sentences needed.", [worth.counted, Rating.MIN_SENTENCES])
	else:
		_worth.text = Lang.t("Data worth %.1f when fully learned · %d of %d sentences count", [worth.potential, worth.counted, lines.size()])
		if float(worth.potential) <= 0.0:
			_worth.text += "\n" + Lang.t("Repeat patterns, changing one or two words.")


func _buy_data(premium: bool) -> void:
	if sim.model() == null or not _apply_data():
		return
	var reason := sim.buy_pack(str(_pack.get_selected_metadata()), premium)
	if reason == "":
		Sfx.play("success")
		_load_editor()
	_report(reason)


## Sends the editor to the AI. False if it does not fit, so nothing typed gets lost by moving on.
func _apply_data() -> bool:
	if _shown == null or _shown != sim.model():
		return true
	_take_new_sentences()
	var reason := sim.set_data(_data.text)
	if reason == "":
		_loaded = _shown.sentences.duplicate()
	else:
		_report(reason)
	return reason == ""


func _create() -> void:
	if not _apply_data():
		return
	var reason := sim.create_model(_name.text)
	if reason == "":
		_name.text = ""
		_naming = false
		station = "teach"
		_face.cheer()
	_report(reason)


func _ask_delete() -> void:
	var dialog := ConfirmationDialog.new()
	dialog.theme = Paper.make_theme()
	dialog.dialog_text = Lang.t("Delete %s? What it learned is lost.", [sim.model().title])
	dialog.confirmed.connect(func() -> void: _report(sim.delete_model()))
	dialog.visibility_changed.connect(func() -> void:
		if not dialog.visible:
			dialog.queue_free())
	add_child(dialog)
	dialog.popup_centered()


func _rate() -> void:
	if sim.model() == null or not _apply_data():
		return
	var rating := Rating.rate(sim.model())
	var users := int(float(rating.score) * GameSim.USERS_PER_POINT)
	var lines: Array[String] = [
		Lang.t("SCORE ............... %.1f", [rating.score]),
		Lang.t("Unseen sentences .... %d%%", [roundi(float(rating.accuracy) * 100.0)]),
		Lang.t("Words guessed ....... %d", [rating.words]),
		Lang.t("Learned ............. %d%%", [roundi(float(rating.learned) * 100.0)]),
		Lang.t("Your own writing .... %d%% (bought counts half)", [roundi(float(rating.own) * 100.0)]),
		Lang.t("Memory bonus ........ %s", ["+%.1f" % Rating.MEMORY_BONUS if sim.model().has_memory else Lang.t("needs 8 GB and score 3")]),
		Lang.t("Garage goal ......... %s", [Lang.t("DONE") if sim.garage_done else Lang.t("publish with %d", [int(GameSim.GOAL_SCORE)])]),
		"",
		Lang.t("Expected: %d users, $%d per minute.", [users, int(users * GameSim.PAY_PER_USER)]),
	]
	if int(rating.counted) < Rating.MIN_SENTENCES:
		lines.append(Lang.t("Needs %d different sentences to score.", [Rating.MIN_SENTENCES]))
	if not rating.ignored.is_empty():
		lines.append("\n" + Lang.t("Rejected (repeated pattern):"))
		for line: String in rating.ignored:
			lines.append("  x " + line)
	_rating.text = "\n".join(lines)


func _do_publish() -> void:
	if not _apply_data():
		return
	var reason := sim.publish()
	if reason == "":
		_rate()
		_face.cheer()
		Sfx.play("done", -2.0)
		_party.show_news(Lang.t("ONLINE!"), Lang.t("%d people are using %s.", [int(sim.users()), sim.model().title]))
	_report(reason)


func _draw_graph() -> void:
	var area := _graph.size
	_graph.draw_rect(Rect2(Vector2.ZERO, area), Paper.WHITE)
	for x in range(0, int(area.x), 16):
		_graph.draw_line(Vector2(x, 0), Vector2(x, area.y), Color(Paper.RULE, 0.45), 1.0)
	for y in range(0, int(area.y), 16):
		_graph.draw_line(Vector2(0, y), Vector2(area.x, y), Color(Paper.RULE, 0.45), 1.0)
	_graph.draw_rect(Rect2(Vector2.ZERO, area), Color(Paper.INK, 0.5), false, 1.5)
	if sim.model() == null or sim.model().history.size() < 2:
		return
	var history := sim.model().history
	var top := 0.001
	var smooth := PackedFloat32Array()
	for i in history.size():
		var sum := 0.0
		var from := maxi(0, i - 11)
		for j in range(from, i + 1):
			sum += history[j]
		smooth.append(sum / (i - from + 1))
		top = maxf(top, smooth[i])
	var points := PackedVector2Array()
	for i in smooth.size():
		points.append(Vector2(10.0 + (area.x - 20.0) * i / float(smooth.size() - 1), area.y - 8.0 - (area.y - 16.0) * smooth[i] / top))
	_graph.draw_polyline(points, Paper.RED, 3.0, true)


func _report(reason: String) -> void:
	if reason != "":
		failed.emit(reason)
	refresh()


## Buttons grow under the mouse and give when clicked.
static func juice(button: Button) -> void:
	var scale_to := func(amount: float, time: float) -> void:
		if button.is_inside_tree() and not button.disabled:
			button.pivot_offset = button.size * 0.5
			button.create_tween().tween_property(button, "scale", Vector2.ONE * amount, time)
	button.mouse_entered.connect(func() -> void: scale_to.call(1.04, 0.08))
	button.mouse_exited.connect(func() -> void:
		button.create_tween().tween_property(button, "scale", Vector2.ONE, 0.1))
	button.button_down.connect(func() -> void:
		Sfx.play("click")
		scale_to.call(0.95, 0.05))
	button.button_up.connect(func() -> void: scale_to.call(1.04, 0.1))


func _button(text: String, action: Callable) -> Button:
	var button := Button.new()
	juice(button)
	button.text = text
	button.pressed.connect(action)
	return button
