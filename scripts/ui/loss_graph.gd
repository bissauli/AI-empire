class_name LossGraph
extends Control

var loss_values: PackedFloat32Array = PackedFloat32Array()

const BG_COLOR := Color(0.06, 0.08, 0.12, 0.96)
const BORDER_COLOR := Color(0.18, 0.25, 0.36, 1.0)
const GRID_COLOR := Color(0.14, 0.19, 0.28, 0.75)
const CURVE_START_COLOR := Color(0.18, 0.84, 0.98, 1.0)
const CURVE_END_COLOR := Color(0.16, 0.94, 0.64, 1.0)
const FILL_COLOR := Color(0.16, 0.86, 0.80, 0.18)
const TEXT_COLOR := Color(0.68, 0.76, 0.88, 0.95)
const ACCENT_TEXT_COLOR := Color(0.24, 0.94, 0.74, 1.0)


func _ready() -> void:
	custom_minimum_size = Vector2(280, 140)
	clip_contents = true


func set_loss_data(values: PackedFloat32Array) -> void:
	loss_values = values.duplicate()
	queue_redraw()


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	if rect.size.x < 16.0 or rect.size.y < 16.0:
		return

	draw_rect(rect, BG_COLOR, true)
	draw_rect(rect, BORDER_COLOR, false, 1.5)

	var pad_left := 44.0
	var pad_right := 14.0
	var pad_top := 24.0
	var pad_bottom := 14.0
	var plot_rect := Rect2(
		Vector2(pad_left, pad_top),
		Vector2(maxf(10.0, rect.size.x - pad_left - pad_right), maxf(10.0, rect.size.y - pad_top - pad_bottom))
	)

	# Subtle grid lines
	var h_lines := 4
	for i in range(h_lines + 1):
		var t := float(i) / float(h_lines)
		var y := plot_rect.position.y + t * plot_rect.size.y
		draw_line(Vector2(plot_rect.position.x, y), Vector2(plot_rect.end.x, y), GRID_COLOR, 1.0)

	var v_lines := 6
	for i in range(v_lines + 1):
		var t := float(i) / float(v_lines)
		var x := plot_rect.position.x + t * plot_rect.size.x
		draw_line(Vector2(x, plot_rect.position.y), Vector2(x, plot_rect.end.y), GRID_COLOR, 1.0)

	var font := ThemeDB.fallback_font
	var font_size := 11

	if loss_values.is_empty():
		draw_string(
			font,
			Vector2(plot_rect.position.x + 12.0, plot_rect.get_center().y + 4.0),
			"Waiting for training steps...",
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			font_size,
			TEXT_COLOR
		)
		return

	var min_val := loss_values[0]
	var max_val := loss_values[0]
	for v in loss_values:
		min_val = minf(min_val, v)
		max_val = maxf(max_val, v)

	var val_range := max_val - min_val
	if val_range < 0.0001:
		val_range = 0.0001

	var count := loss_values.size()
	var points := PackedVector2Array()
	var colors := PackedColorArray()

	if count == 1:
		var y_mid := plot_rect.position.y + plot_rect.size.y * 0.5
		points.append(Vector2(plot_rect.position.x, y_mid))
		points.append(Vector2(plot_rect.end.x, y_mid))
		colors.append(CURVE_START_COLOR)
		colors.append(CURVE_END_COLOR)
	else:
		for i in range(count):
			var tx := float(i) / float(count - 1)
			var norm_y := (loss_values[i] - min_val) / val_range
			var px := plot_rect.position.x + tx * plot_rect.size.x
			var py := plot_rect.end.y - norm_y * plot_rect.size.y
			points.append(Vector2(px, py))
			colors.append(CURVE_START_COLOR.lerp(CURVE_END_COLOR, tx))

	# Translucent area fill under the curve
	var fill_poly := PackedVector2Array()
	fill_poly.append(Vector2(points[0].x, plot_rect.end.y))
	for p in points:
		fill_poly.append(p)
	fill_poly.append(Vector2(points[points.size() - 1].x, plot_rect.end.y))
	draw_colored_polygon(fill_poly, FILL_COLOR)

	# Cyan-to-emerald loss curve
	draw_polyline_colors(points, colors, 2.5, true)

	# Latest point highlight
	var last_pt := points[points.size() - 1]
	draw_circle(last_pt, 4.0, CURVE_END_COLOR)

	# Min / Max Y labels
	draw_string(
		font,
		Vector2(6.0, plot_rect.position.y + 9.0),
		"%.3f" % max_val,
		HORIZONTAL_ALIGNMENT_LEFT,
		int(pad_left - 8.0),
		font_size,
		TEXT_COLOR
	)
	draw_string(
		font,
		Vector2(6.0, plot_rect.end.y),
		"%.3f" % min_val,
		HORIZONTAL_ALIGNMENT_LEFT,
		int(pad_left - 8.0),
		font_size,
		TEXT_COLOR
	)

	# Header & latest loss readout
	draw_string(
		font,
		Vector2(plot_rect.position.x, 16.0),
		"TRAINING LOSS",
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		11,
		TEXT_COLOR
	)
	var latest := loss_values[count - 1]
	var latest_text := "Loss: %.4f" % latest
	draw_string(
		font,
		Vector2(plot_rect.end.x - 110.0, 16.0),
		latest_text,
		HORIZONTAL_ALIGNMENT_RIGHT,
		110,
		11,
		ACCENT_TEXT_COLOR
	)
