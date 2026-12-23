extends VBoxContainer

const MAX_VISIBLE := 4
const REPEAT_WINDOW_MS := 600
var _last_toast_msg := ""
var _last_toast_msec := 0
var _last_severity := ""


func _ready() -> void:
	GameEvents.notification_pushed.connect(_on_notification_pushed)


func _on_notification_pushed(message: String, severity: String) -> void:
	var now_ms := Time.get_ticks_msec()
	if severity == _last_severity and message == _last_toast_msg and (now_ms - _last_toast_msec) < REPEAT_WINDOW_MS:
		return
	_last_severity = severity
	_last_toast_msg = message
	_last_toast_msec = now_ms

	var border_col := Color(0.24, 0.84, 1.0, 0.92)
	var tag := Loc.t("TOAST_INFO")
	if severity == "success":
		border_col = Color(0.25, 0.94, 0.62, 0.95)
		tag = Loc.t("TOAST_OK")
	elif severity == "warning":
		border_col = Color(0.98, 0.78, 0.24, 0.95)
		tag = Loc.t("TOAST_WARN")
	elif severity == "error" or severity == "danger":
		border_col = Color(1.0, 0.30, 0.30, 0.95)
		tag = Loc.t("TOAST_ERR")

	var toast := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.08, 0.13, 0.92)
	sb.border_color = border_col
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(8)
	toast.add_theme_stylebox_override("panel", sb)
	toast.custom_minimum_size = Vector2(290, 0)
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(toast)

	var lbl := Label.new()
	lbl.text = "%s %s" % [tag, message]
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", Color(0.92, 0.95, 1.0))
	toast.add_child(lbl)

	while get_child_count() > MAX_VISIBLE:
		var oldest := get_child(0)
		remove_child(oldest)
		oldest.queue_free()

	var tw := toast.create_tween()
	tw.tween_interval(3.0)
	tw.tween_property(toast, "modulate:a", 0.0, 0.4)
	tw.tween_callback(toast.queue_free)
