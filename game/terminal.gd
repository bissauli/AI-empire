class_name Terminal
extends CanvasLayer
## The in-game computer: training lab, exams and, outside the demo, the shop.

signal closed
signal failed(reason: String)

const SECTIONS := {
	"mobo": "Motherboards", "cpu": "Processors", "cooler": "Coolers", "ram": "Memory", "ssd": "Storage", "gpu": "Graphics cards",
	"psu": "Power supplies", "fan": "Case fans", "switch": "Server rack", "node": "Servers", "accel": "Server cards",
}

var sim: GameSim
var tabs := TabContainer.new()
var _money := Label.new()
var _shop := VBoxContainer.new()
var _models := HBoxContainer.new()
var _status := Label.new()
var _train := Button.new()
var _test := Button.new()
var _preview := Label.new()
var _results := Label.new()
var _graph := Control.new()
var _refresh_left := 0.0
var _offers: Array[Array] = [] ## [button, text callable, disabled callable]
var _score := ProgressBar.new()


func setup(p_sim: GameSim) -> void:
	sim = p_sim
	layer = 2
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.72)
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 60)
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	margin.add_child(panel)
	var style := Hud.box_style(Color("12181d"))
	style.set_content_margin_all(20)
	panel.add_theme_stylebox_override("panel", style)
	panel.theme = Hud.button_theme()
	var column := VBoxContainer.new()
	panel.add_child(column)

	var header := HBoxContainer.new()
	column.add_child(header)
	_money.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_money)
	header.add_child(_button("Close [Esc]", close))
	column.add_child(tabs)
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 10)
	_build_lab()
	if sim.demo:
		tabs.tabs_visible = false
	else:
		_build_shop()
	visible = false


func open() -> void:
	visible = true
	refresh()


func close() -> void:
	if visible:
		visible = false
		closed.emit()


func refresh() -> void:
	if not visible:
		return
	_refresh_money()
	for offer in _offers:
		var button: Button = offer[0]
		button.text = offer[1].call()
		button.disabled = offer[2].call()
	for i in sim.models.size():
		var button := _models.get_child(i) as Button
		var model := sim.models[i]
		button.button_pressed = i == sim.active_model
		if sim.demo:
			button.disabled = i > 0
			button.text = "%s\n%s" % [model.title, "In the full game" if i > 0 else "Best grade: " + GameSim.GRADES[int(sim.best.get(model.id, 0))]]
		else:
			button.text = "%s\nNeeds %d GB · %.1f TF\nBest grade %s · pays up to $%.0f/min" % [model.title, int(model.required_ram), model.required_tf, GameSim.GRADES[int(sim.best.get(model.id, 0))], model.max_income]
	_refresh_live()


func _process(delta: float) -> void:
	_refresh_left -= delta
	if visible and _refresh_left <= 0.0:
		_refresh_left = 0.25
		_refresh_money()
		_refresh_live()


func _refresh_money() -> void:
	_money.text = "Training lab" if sim.demo else "Money $%.0f    Earning $%.0f/min" % [sim.money, sim.earning()]


func _build_lab() -> void:
	var lab := VBoxContainer.new()
	lab.name = "Lab"
	tabs.add_child(lab)
	lab.add_child(_models)
	for i in sim.models.size():
		var button := _button("", func() -> void:
			_results.text = ""
			_report(sim.select_model(i)))
		button.toggle_mode = true
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_models.add_child(button)
	lab.add_theme_constant_override("separation", 10)
	lab.add_child(_status)
	_status.add_theme_font_size_override("font_size", 19)
	var meter := HBoxContainer.new()
	meter.add_theme_constant_override("separation", 12)
	lab.add_child(meter)
	var caption := Label.new()
	caption.text = "Practice questions right"
	meter.add_child(caption)
	_score.max_value = AIModel.EXAM_SIZE
	_score.custom_minimum_size = Vector2(0, 24)
	_score.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_score.show_percentage = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = Hud.GOOD
	fill.set_corner_radius_all(4)
	_score.add_theme_stylebox_override("fill", fill)
	meter.add_child(_score)
	var actions := HBoxContainer.new()
	lab.add_child(actions)
	actions.add_theme_constant_override("separation", 12)
	_train = _button("1. Start training", func() -> void: _report(sim.set_training(not sim.training)))
	actions.add_child(_train)
	_test = _button("", func() -> void:
		if _finished():
			close()
		else:
			_exam())
	actions.add_child(_test)
	for button: Button in actions.get_children():
		button.custom_minimum_size = Vector2(210, 46)
		button.add_theme_font_size_override("font_size", 19)
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lab.add_child(body)
	_graph.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_graph.draw.connect(_draw_graph)
	body.add_child(_graph)
	var mono := SystemFont.new()
	mono.font_names = PackedStringArray(["monospace"])
	for label: Label in [_preview, _results]:
		label.custom_minimum_size.x = 330
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(label)
	_preview.add_theme_font_override("font", mono)


func _build_shop() -> void:
	var scroll := ScrollContainer.new()
	scroll.name = "Shop"
	tabs.add_child(scroll)
	_shop.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_shop)
	for category: String in SECTIONS:
		if category == "switch":
			_heading("Room")
			_offer(func() -> String: return "$%d    Box fan    cooling +%d · uses %d W    (%d/%d)" % [int(GameSim.BOX_FAN.price), int(GameSim.BOX_FAN.cooling), int(GameSim.BOX_FAN.watts), sim.box_fans, GameSim.BOX_FAN.max],
				func() -> bool: return sim.money < float(GameSim.BOX_FAN.price) or sim.box_fans >= int(GameSim.BOX_FAN.max), sim.buy_box_fan)
			_offer(func() -> String: return "$%d    Cooling unit    cooling +%d · uses %d W%s" % [int(GameSim.COOLING_UNIT.price), int(GameSim.COOLING_UNIT.cooling), int(GameSim.COOLING_UNIT.watts), "    (installed)" if sim.cooling_unit else ""],
				func() -> bool: return sim.cooling_unit or sim.money < float(GameSim.COOLING_UNIT.price), sim.buy_cooling_unit)
			_offer(func() -> String: return "$%d    240 V circuit    raises the breaker to 2400 W%s" % [int(GameSim.CIRCUIT_UPGRADE_PRICE), "    (installed)" if sim.circuit_upgraded else ""],
				func() -> bool: return sim.circuit_upgraded or sim.money < GameSim.CIRCUIT_UPGRADE_PRICE, sim.buy_circuit_upgrade)
		_heading(SECTIONS[category])
		if category == "switch":
			_offer(func() -> String: return "$%d    42U server rack    four server bays · its own %d W line%s" % [int(GameSim.RACK_PRICE), int(Rack.FEED_WATTS), "    (installed)" if sim.rack.owned else ""],
				func() -> bool: return sim.rack.owned or sim.money < GameSim.RACK_PRICE, sim.buy_rack)
		for id: String in PartDB.all():
			if PartDB.category(id) == category:
				_offer(_part_offer.bind(id), func() -> bool: return sim.money < PartDB.price(id), sim.buy.bind(id))


func _heading(title: String) -> void:
	var label := Label.new()
	label.text = title
	label.add_theme_font_size_override("font_size", 19)
	label.add_theme_color_override("font_color", Hud.WARN)
	_shop.add_child(label)


func _offer(text: Callable, disabled: Callable, action: Callable) -> void:
	var button := _button("", func() -> void:
		var reason: String = action.call()
		if reason == "":
			Sfx.play("success")
		_report(reason))
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_shop.add_child(button)
	_offers.append([button, text, disabled])


func _part_offer(id: String) -> String:
	var note := ""
	var owned := sim.inventory.count(id)
	if owned > 0:
		note = "    (%d on the shelf)" % owned
	var socket := PartDB.text(sim.rig.part_in("mobo"), "socket")
	if PartDB.category(id) == "cpu" and socket != "" and PartDB.text(id, "socket") != socket:
		note += "    does not fit your board (%s)" % socket
	return "$%d    %s    %s%s" % [int(PartDB.price(id)), PartDB.display_name(id), PartDB.specs(id), note]


func _refresh_live() -> void:
	var model := sim.model()
	var blocker := sim.training_blocker()
	_train.text = "1. Stop training" if sim.training else "1. Start training"
	_score.value = sim.practice_score()
	var ready_for_exam := _score.value == AIModel.EXAM_SIZE and not (sim.demo and sim.training)
	_test.text = "3. Finish" if _finished() else "2. Take the exam"
	Hud.set_primary(_train, not ready_for_exam and not sim.training and blocker == "")
	Hud.set_primary(_test, ready_for_exam)
	var advice := "Press Start training and watch it learn."
	if blocker != "":
		advice = "Cannot train: " + blocker
	elif _finished():
		advice = "Your first AI passed its exam!"
	elif ready_for_exam:
		advice = "It gets every question right. Take the exam!"
	elif sim.training:
		advice = "Learning... step %d, error %.3f" % [model.steps, model.loss]
	_status.text = advice
	_status.add_theme_color_override("font_color", Hud.BAD if blocker != "" else Hud.GOOD if ready_for_exam else Hud.INK)
	_preview.text = "What it does now:\n\n" + model.preview()
	_graph.queue_redraw()


## The demo is over once the first AI has a perfect exam.
func _finished() -> bool:
	return sim.demo and int(sim.best.get(sim.model().id, 0)) == AIModel.EXAM_SIZE


func _draw_graph() -> void:
	var size := _graph.size
	_graph.draw_rect(Rect2(Vector2.ZERO, size), Color(0.07, 0.08, 0.1))
	var history := sim.model().history
	if history.size() < 2:
		return
	var top := 0.001
	for value in history:
		top = maxf(top, value)
	var points := PackedVector2Array()
	for i in history.size():
		points.append(Vector2(size.x * i / float(history.size() - 1), size.y * (1.0 - history[i] / top * 0.95)))
	_graph.draw_polyline(points, Color(0.3, 0.9, 0.6), 2.0, true)
	_graph.draw_string(ThemeDB.fallback_font, Vector2(12, size.y - 12), "Errors made while learning (lower is better)", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Hud.DIM)


func _exam() -> void:
	var outcome := sim.take_exam()
	if outcome.error != "":
		_report(outcome.error)
		return
	var lines: Array[String] = ["Grade %s  (%d/%d)" % [outcome.grade, outcome.score, AIModel.EXAM_SIZE], ""]
	for result: Dictionary in outcome.results:
		lines.append("%s %s\n     -> %s" % ["PASS" if result.passed else "FAIL", result.question, result.answer])
	_results.text = "\n".join(lines)
	_results.add_theme_color_override("font_color", Hud.GOOD if outcome.score > 0 else Hud.BAD)
	Sfx.play("done" if outcome.score > 0 else "error", -2.0)
	refresh()


func _report(reason: String) -> void:
	if reason != "":
		failed.emit(reason)
	refresh()


func _button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.pressed.connect(action)
	return button
