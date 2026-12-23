class_name Terminal
extends CanvasLayer
## The in-game computer: shop, training lab and exams.

signal closed
signal failed(reason: String)

var sim: GameSim
var tabs := TabContainer.new()
var _money := Label.new()
var _shop := VBoxContainer.new()
var _models := HBoxContainer.new()
var _status := Label.new()
var _train := Button.new()
var _preview := Label.new()
var _results := Label.new()
var _graph := Control.new()
var _refresh_left := 0.0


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
	var column := VBoxContainer.new()
	panel.add_child(column)

	var header := HBoxContainer.new()
	column.add_child(header)
	_money.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_money)
	header.add_child(_button("Close [Esc]", close))
	column.add_child(tabs)
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build_lab()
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
	_money.text = "Money $%.0f    Income $%.0f/min while the rig is on" % [sim.money, sim.income_per_minute()]
	_refresh_shop()
	for i in sim.models.size():
		var button := _models.get_child(i) as Button
		var model := sim.models[i]
		button.button_pressed = i == sim.active_model
		button.text = "%s\n%d GB · %.1f TF · best %s · $%.0f/min max" % [model.title, int(model.required_ram), model.required_tf, GameSim.GRADES[int(sim.best.get(model.id, 0))], model.max_income]
	_refresh_live()


func _process(delta: float) -> void:
	_refresh_left -= delta
	if visible and _refresh_left <= 0.0:
		_refresh_left = 0.25
		_money.text = "Money $%.0f    Income $%.0f/min while the rig is on" % [sim.money, sim.income_per_minute()]
		_refresh_live()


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
	lab.add_child(_status)
	var actions := HBoxContainer.new()
	lab.add_child(actions)
	_train = _button("Start training", func() -> void: _report(sim.set_training(not sim.training)))
	actions.add_child(_train)
	actions.add_child(_button("Take exam", _exam))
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


func _refresh_shop() -> void:
	if _shop.get_child_count() == 0:
		for id: String in PartDB.all():
			_shop.add_child(_button("", func() -> void: _report(sim.buy(id))))
		_shop.add_child(_button("", func() -> void: _report(sim.buy_box_fan())))
		_shop.add_child(_button("", func() -> void: _report(sim.buy_circuit_upgrade())))
	var index := 0
	for id: String in PartDB.all():
		var button := _shop.get_child(index) as Button
		button.text = "$%d   %s   %s   (owned on shelf: %d)" % [int(PartDB.price(id)), PartDB.display_name(id), _specs(id), sim.inventory.count(id)]
		button.disabled = sim.money < PartDB.price(id)
		index += 1
	var fan := _shop.get_child(index) as Button
	fan.text = "$%d   Box Fan   +%d cooling, %d W   (%d/%d)" % [int(GameSim.BOX_FAN.price), int(GameSim.BOX_FAN.cooling), int(GameSim.BOX_FAN.watts), sim.box_fans, GameSim.BOX_FAN.max]
	fan.disabled = sim.money < float(GameSim.BOX_FAN.price) or sim.box_fans >= int(GameSim.BOX_FAN.max)
	var circuit := _shop.get_child(index + 1) as Button
	circuit.text = "$%d   240 V circuit   raises the breaker to 2400 W%s" % [int(GameSim.CIRCUIT_UPGRADE_PRICE), "   (installed)" if sim.circuit_upgraded else ""]
	circuit.disabled = sim.circuit_upgraded or sim.money < GameSim.CIRCUIT_UPGRADE_PRICE


func _specs(id: String) -> String:
	var parts: Array[String] = []
	for item: Array in [["tf", "%.1f TF"], ["ram", "%.0f GB"], ["capacity", "%.0f W supply"], ["watts", "%.0f W draw"], ["cooling", "+%.0f cooling"], ["gpu_slots", "%.0f GPU slot(s)"]]:
		var value := PartDB.stat(id, item[0])
		if value > 0.0:
			parts.append(str(item[1]) % value)
	return " · ".join(parts)


func _refresh_live() -> void:
	var model := sim.model()
	var blocker := sim.training_blocker()
	_train.text = "Stop training" if sim.training else "Start training"
	_status.text = "Step %d    loss %.3f    %s" % [model.steps, model.loss, blocker if blocker != "" else ("training..." if sim.training else "ready")]
	_preview.text = "What it does now:\n\n" + model.preview()
	_graph.queue_redraw()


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
	_graph.draw_polyline(points, Color(0.3, 0.9, 0.6), 2.0)


func _exam() -> void:
	var outcome := sim.take_exam()
	if outcome.error != "":
		_report(outcome.error)
		return
	var lines: Array[String] = ["Grade %s  (%d/%d)" % [outcome.grade, outcome.score, AIModel.EXAM_SIZE], ""]
	for result: Dictionary in outcome.results:
		lines.append("%s %s\n     -> %s" % ["PASS" if result.passed else "FAIL", result.question, result.answer])
	_results.text = "\n".join(lines)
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
