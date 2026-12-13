class_name AISandboxPanel
extends VBoxContainer

const VISION_CLASSES: Array[String] = ["O", "I", "X", "+", "T"]

var ai_manager: Node = null
var active_gen_id: String = "gen1_autocomplete"

var _current_model: RefCounted = null
var _ui_built: bool = false

var _header_label: Label

# Gen 1: Autocomplete
var _gen1_box: VBoxContainer
var _gen1_stream_label: RichTextLabel
var _gen1_prompt_edit: LineEdit
var _gen1_generate_btn: Button
var _gen1_output_label: Label

# Gen 2: Vision MLP (5x5 Grid)
var _gen2_box: VBoxContainer
var _gen2_buttons: Array[Button] = []
var _gen2_clear_btn: Button
var _gen2_classify_btn: Button
var _gen2_pred_label: Label
var _gen2_bars: Dictionary = {}
var _gen2_pct_labels: Dictionary = {}

# Gen 3: RL Maze Bot (6x6 Maze)
var _gen3_box: VBoxContainer
var _gen3_maze_canvas: MazeCanvas
var _gen3_rollout_btn: Button
var _gen3_status_label: Label


class MazeCanvas extends Control:
	var preview_data: Dictionary = {}

	func _ready() -> void:
		custom_minimum_size = Vector2(216, 216)

	func set_preview(data: Dictionary) -> void:
		preview_data = data
		queue_redraw()

	func _draw() -> void:
		var grid_n := 6
		var side := minf(size.x, size.y)
		if side < 36.0:
			return
		var origin := Vector2((size.x - side) * 0.5, (size.y - side) * 0.5)
		var cell_size := side / float(grid_n)

		draw_rect(Rect2(origin, Vector2(side, side)), Color(0.06, 0.08, 0.12), true)

		var walls: Array = preview_data.get("walls", [Vector2i(1, 1), Vector2i(1, 2), Vector2i(3, 3), Vector2i(4, 1)])
		var hazards: Array = preview_data.get("hazards", [Vector2i(2, 4), Vector2i(4, 3)])
		var goal := _to_vec2i(preview_data.get("goal", Vector2i(5, 5)))
		var start := _to_vec2i(preview_data.get("start", Vector2i(0, 0)))

		# Optional 2D grid override if model provides "grid"
		var grid_2d: Variant = preview_data.get("grid", null)
		if grid_2d is Array and (grid_2d as Array).size() == grid_n:
			walls = []
			hazards = []
			for y in range(grid_n):
				var row: Variant = grid_2d[y]
				if row is Array:
					for x in range(mini(grid_n, (row as Array).size())):
						var cell_val := int(row[x])
						if cell_val == 1:
							walls.append(Vector2i(x, y))
						elif cell_val == 2:
							hazards.append(Vector2i(x, y))
						elif cell_val == 3:
							goal = Vector2i(x, y)

		for y in range(grid_n):
			for x in range(grid_n):
				var cell_rect := Rect2(
					origin + Vector2(float(x) * cell_size + 2.0, float(y) * cell_size + 2.0),
					Vector2(cell_size - 4.0, cell_size - 4.0)
				)
				var pos := Vector2i(x, y)
				var fill := Color(0.11, 0.14, 0.20)
				if _has_cell(walls, pos):
					fill = Color(0.26, 0.30, 0.38)
				elif _has_cell(hazards, pos):
					fill = Color(0.68, 0.18, 0.22)
				elif pos == goal:
					fill = Color(0.12, 0.65, 0.42)
				elif pos == start:
					fill = Color(0.16, 0.32, 0.48)
				draw_rect(cell_rect, fill, true)
				draw_rect(cell_rect, Color(0.20, 0.26, 0.36), false, 1.0)

				if _has_cell(hazards, pos):
					draw_line(cell_rect.position + Vector2(5, 5), cell_rect.end - Vector2(5, 5), Color(1.0, 0.55, 0.45), 2.0)
					draw_line(Vector2(cell_rect.end.x - 5, cell_rect.position.y + 5), Vector2(cell_rect.position.x + 5, cell_rect.end.y - 5), Color(1.0, 0.55, 0.45), 2.0)
				elif pos == goal:
					draw_circle(cell_rect.get_center(), cell_size * 0.22, Color(0.35, 1.0, 0.72))

		# Draw greedy rollout path
		var raw_path: Variant = preview_data.get("path", [])
		if raw_path is Array and (raw_path as Array).size() > 0:
			var pts := PackedVector2Array()
			for step in raw_path:
				var p := _to_vec2i(step)
				pts.append(origin + Vector2((float(p.x) + 0.5) * cell_size, (float(p.y) + 0.5) * cell_size))
			if pts.size() >= 2:
				draw_polyline(pts, Color(0.22, 0.88, 1.0, 0.95), 3.0, true)
			for i in range(pts.size()):
				var col := Color(0.22, 0.88, 1.0) if i < pts.size() - 1 else Color(1.0, 0.88, 0.25)
				var rad := 3.5 if i < pts.size() - 1 else 6.0
				draw_circle(pts[i], rad, col)

	func _has_cell(arr: Array, target: Vector2i) -> bool:
		for item in arr:
			if _to_vec2i(item) == target:
				return true
		return false

	func _to_vec2i(val: Variant) -> Vector2i:
		if val is Vector2i:
			return val
		if val is Vector2:
			return Vector2i(int(val.x), int(val.y))
		if val is Array and (val as Array).size() >= 2:
			return Vector2i(int(val[0]), int(val[1]))
		if val is Dictionary:
			return Vector2i(int(val.get("x", 0)), int(val.get("y", 0)))
		return Vector2i.ZERO


func _ready() -> void:
	_ensure_ui()
	_switch_view(active_gen_id)


func _ensure_ui() -> void:
	if _ui_built:
		return
	_ui_built = true

	add_theme_constant_override("separation", 8)

	_header_label = Label.new()
	_header_label.text = "LIVE MODEL SANDBOX"
	_header_label.add_theme_font_size_override("font_size", 13)
	_header_label.add_theme_color_override("font_color", Color(0.45, 0.85, 1.0))
	add_child(_header_label)

	_build_gen1_ui()
	_build_gen2_ui()
	_build_gen3_ui()


func _build_gen1_ui() -> void:
	_gen1_box = VBoxContainer.new()
	_gen1_box.add_theme_constant_override("separation", 6)
	add_child(_gen1_box)

	var stream_title := Label.new()
	stream_title.text = "Live Training Sample Stream:"
	stream_title.add_theme_font_size_override("font_size", 12)
	stream_title.add_theme_color_override("font_color", Color(0.70, 0.78, 0.90))
	_gen1_box.add_child(stream_title)

	_gen1_stream_label = RichTextLabel.new()
	_gen1_stream_label.custom_minimum_size = Vector2(0, 74)
	_gen1_stream_label.fit_content = false
	_gen1_stream_label.scroll_following = true
	_gen1_stream_label.bbcode_enabled = true
	_gen1_stream_label.text = "[color=#88a0b8]Start training to see live next-token predictions...[/color]"
	_gen1_box.add_child(_gen1_stream_label)

	var prompt_row := HBoxContainer.new()
	prompt_row.add_theme_constant_override("separation", 6)
	_gen1_box.add_child(prompt_row)

	_gen1_prompt_edit = LineEdit.new()
	_gen1_prompt_edit.placeholder_text = "Enter prompt (e.g. 'the cat sat')..."
	_gen1_prompt_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_gen1_prompt_edit.text_submitted.connect(func(_t: String) -> void: _on_gen1_generate_pressed())
	prompt_row.add_child(_gen1_prompt_edit)

	_gen1_generate_btn = Button.new()
	_gen1_generate_btn.text = "Generate"
	_gen1_generate_btn.pressed.connect(_on_gen1_generate_pressed)
	prompt_row.add_child(_gen1_generate_btn)

	_gen1_output_label = Label.new()
	_gen1_output_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_gen1_output_label.text = "Output: —"
	_gen1_output_label.add_theme_color_override("font_color", Color(0.30, 0.95, 0.68))
	_gen1_box.add_child(_gen1_output_label)


func _build_gen2_ui() -> void:
	_gen2_box = VBoxContainer.new()
	_gen2_box.add_theme_constant_override("separation", 8)
	add_child(_gen2_box)

	var content_row := HBoxContainer.new()
	content_row.add_theme_constant_override("separation", 16)
	_gen2_box.add_child(content_row)

	# Left: 5x5 interactive grid + Clear/Classify buttons
	var left_col := VBoxContainer.new()
	left_col.add_theme_constant_override("separation", 6)
	content_row.add_child(left_col)

	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 3)
	grid.add_theme_constant_override("v_separation", 3)
	left_col.add_child(grid)

	_gen2_buttons.clear()
	for i in range(25):
		var btn := Button.new()
		btn.toggle_mode = true
		btn.custom_minimum_size = Vector2(30, 30)
		btn.text = ""
		btn.toggled.connect(func(pressed: bool) -> void:
			btn.modulate = Color(0.25, 0.95, 0.95) if pressed else Color(0.55, 0.60, 0.68)
		)
		btn.modulate = Color(0.55, 0.60, 0.68)
		grid.add_child(btn)
		_gen2_buttons.append(btn)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 6)
	left_col.add_child(btn_row)

	_gen2_clear_btn = Button.new()
	_gen2_clear_btn.text = "Clear"
	_gen2_clear_btn.pressed.connect(_on_gen2_clear_pressed)
	btn_row.add_child(_gen2_clear_btn)

	_gen2_classify_btn = Button.new()
	_gen2_classify_btn.text = "Classify Drawing"
	_gen2_classify_btn.pressed.connect(_on_gen2_classify_pressed)
	btn_row.add_child(_gen2_classify_btn)

	# Right: Softmax confidence bars for O, I, X, +, T
	var right_col := VBoxContainer.new()
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.add_theme_constant_override("separation", 5)
	content_row.add_child(right_col)

	_gen2_pred_label = Label.new()
	_gen2_pred_label.text = "Draw a shape (O, I, X, +, T) and classify"
	_gen2_pred_label.add_theme_color_override("font_color", Color(0.85, 0.92, 1.0))
	right_col.add_child(_gen2_pred_label)

	_gen2_bars.clear()
	_gen2_pct_labels.clear()
	for cls_name in VISION_CLASSES:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		right_col.add_child(row)

		var lbl := Label.new()
		lbl.text = cls_name
		lbl.custom_minimum_size = Vector2(20, 0)
		row.add_child(lbl)

		var bar := ProgressBar.new()
		bar.min_value = 0.0
		bar.max_value = 100.0
		bar.value = 0.0
		bar.show_percentage = false
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.custom_minimum_size = Vector2(100, 18)
		row.add_child(bar)
		_gen2_bars[cls_name] = bar

		var pct := Label.new()
		pct.text = "0%"
		pct.custom_minimum_size = Vector2(44, 0)
		pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(pct)
		_gen2_pct_labels[cls_name] = pct


func _build_gen3_ui() -> void:
	_gen3_box = VBoxContainer.new()
	_gen3_box.add_theme_constant_override("separation", 8)
	add_child(_gen3_box)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	_gen3_box.add_child(row)

	_gen3_maze_canvas = MazeCanvas.new()
	row.add_child(_gen3_maze_canvas)

	var info_col := VBoxContainer.new()
	info_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_col.add_theme_constant_override("separation", 8)
	row.add_child(info_col)

	var legend := Label.new()
	legend.text = "6x6 Gridworld Policy\n• Blue: Start  • Green: Goal\n• Red: Hazard  • Cyan: Greedy Path"
	legend.add_theme_font_size_override("font_size", 12)
	legend.add_theme_color_override("font_color", Color(0.72, 0.80, 0.90))
	info_col.add_child(legend)

	_gen3_rollout_btn = Button.new()
	_gen3_rollout_btn.text = "Run Live Rollout"
	_gen3_rollout_btn.pressed.connect(_on_gen3_rollout_pressed)
	info_col.add_child(_gen3_rollout_btn)

	_gen3_status_label = Label.new()
	_gen3_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_gen3_status_label.text = "Rollout: Waiting for policy..."
	_gen3_status_label.add_theme_color_override("font_color", Color(0.30, 0.95, 0.70))
	info_col.add_child(_gen3_status_label)


func refresh(model: RefCounted) -> void:
	_ensure_ui()
	_current_model = model

	var target_gen := active_gen_id
	if model != null and model.get("gen_id") != null:
		target_gen = str(model.get("gen_id"))
	elif ai_manager != null and ai_manager.get("active_gen_id") != null:
		target_gen = str(ai_manager.get("active_gen_id"))

	if target_gen != active_gen_id:
		_switch_view(target_gen)
	else:
		_apply_visibility()

	if model == null or not model.has_method("get_live_preview"):
		return

	var preview: Variant = model.call("get_live_preview")
	match active_gen_id:
		"gen1_autocomplete":
			if preview is Dictionary:
				var d: Dictionary = preview
				var txt := str(d.get("stream", d.get("text", d.get("output", ""))))
				if txt != "":
					_gen1_stream_label.text = txt
			elif preview != null:
				var s := str(preview)
				if s != "":
					_gen1_stream_label.text = s
		"gen2_vision":
			if preview is Dictionary and (preview as Dictionary).has("probs"):
				_update_vision_bars((preview as Dictionary)["probs"])
		"gen3_rl_bot":
			if preview is Dictionary:
				_gen3_maze_canvas.set_preview(preview)
				var reached := bool(preview.get("reached_goal", false))
				var steps := int(preview.get("steps", (preview.get("path", []) as Array).size()))
				if steps > 0:
					_gen3_status_label.text = "Policy Path: %d steps (%s)" % [steps, "GOAL REACHED" if reached else "Exploring"]


func _switch_view(gen_id: String) -> void:
	active_gen_id = gen_id
	_apply_visibility()


func _apply_visibility() -> void:
	if not _ui_built:
		return
	_gen1_box.visible = (active_gen_id == "gen1_autocomplete")
	_gen2_box.visible = (active_gen_id == "gen2_vision")
	_gen3_box.visible = (active_gen_id == "gen3_rl_bot")

	match active_gen_id:
		"gen1_autocomplete":
			_header_label.text = "SANDBOX — GEN 1: AUTOCOMPLETE"
		"gen2_vision":
			_header_label.text = "SANDBOX — GEN 2: 5x5 VISION MLP"
		"gen3_rl_bot":
			_header_label.text = "SANDBOX — GEN 3: 6x6 RL MAZE BOT"


func _on_gen1_generate_pressed() -> void:
	if _current_model == null or not _current_model.has_method("infer"):
		_gen1_output_label.text = "Output: No active model loaded."
		return
	var prompt := _gen1_prompt_edit.text.strip_edges()
	var res: Variant = _current_model.call("infer", prompt)
	if res is Dictionary:
		var d: Dictionary = res
		_gen1_output_label.text = "Output: " + str(d.get("completion", d.get("output", d.get("text", str(d)))))
	else:
		_gen1_output_label.text = "Output: " + str(res)


func _on_gen2_clear_pressed() -> void:
	for btn in _gen2_buttons:
		btn.button_pressed = false
	_gen2_pred_label.text = "Draw a shape (O, I, X, +, T) and classify"
	for cls_name in VISION_CLASSES:
		(_gen2_bars[cls_name] as ProgressBar).value = 0.0
		(_gen2_pct_labels[cls_name] as Label).text = "0%"


func _on_gen2_classify_pressed() -> void:
	var grid: Array[float] = []
	grid.resize(25)
	for i in range(25):
		grid[i] = 1.0 if _gen2_buttons[i].button_pressed else 0.0

	if _current_model == null or not _current_model.has_method("infer"):
		_gen2_pred_label.text = "No active Vision model loaded."
		return

	var res: Variant = _current_model.call("infer", grid)
	_update_vision_bars(res)


func _update_vision_bars(res: Variant) -> void:
	var probs: Dictionary = {}
	var best_cls := ""
	var best_val := -1.0

	if res is Dictionary:
		var d: Dictionary = res
		var source: Variant = d.get("probs", d.get("confidences", d))
		if source is Dictionary:
			for cls_name in VISION_CLASSES:
				var v := float((source as Dictionary).get(cls_name, 0.0))
				probs[cls_name] = v
		elif source is Array:
			var arr: Array = source
			for i in range(mini(VISION_CLASSES.size(), arr.size())):
				probs[VISION_CLASSES[i]] = float(arr[i])
		if d.has("prediction"):
			best_cls = str(d["prediction"])
	elif res is Array:
		var arr: Array = res
		for i in range(mini(VISION_CLASSES.size(), arr.size())):
			probs[VISION_CLASSES[i]] = float(arr[i])

	for cls_name in VISION_CLASSES:
		var p := float(probs.get(cls_name, 0.0))
		if p <= 1.0:
			p *= 100.0
		p = clampf(p, 0.0, 100.0)
		(_gen2_bars[cls_name] as ProgressBar).value = p
		(_gen2_pct_labels[cls_name] as Label).text = "%d%%" % int(round(p))
		if p > best_val:
			best_val = p
			if best_cls == "":
				best_cls = cls_name

	if best_cls != "":
		_gen2_pred_label.text = "Predicted: %s (%.1f%%)" % [best_cls, best_val]


func _on_gen3_rollout_pressed() -> void:
	if _current_model == null:
		_gen3_status_label.text = "Rollout: No active RL model."
		return

	var data: Variant = null
	if _current_model.has_method("infer"):
		data = _current_model.call("infer", {})
	elif _current_model.has_method("get_live_preview"):
		data = _current_model.call("get_live_preview")

	if data is Dictionary:
		var d: Dictionary = data
		_gen3_maze_canvas.set_preview(d)
		var reached := bool(d.get("reached_goal", false))
		var steps := int(d.get("steps", (d.get("path", []) as Array).size()))
		var reward := float(d.get("reward", 0.0))
		_gen3_status_label.text = "Rollout: %s in %d steps (Reward: %.1f)" % [
			"GOAL REACHED!" if reached else "Did not reach goal",
			steps,
			reward
		]
