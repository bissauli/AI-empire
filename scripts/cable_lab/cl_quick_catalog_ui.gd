class_name CLQuickCatalogUI
extends RefCounted

var catalog_open: bool = false

var _layer: CanvasLayer = null
var _list: VBoxContainer = null
var _balance_lbl: Label = null
var _on_buy: Callable = Callable()


func build(parent: Node, on_close: Callable, on_buy: Callable) -> void:
	_on_buy = on_buy
	_layer = CanvasLayer.new()
	_layer.layer = 25
	_layer.visible = false
	parent.add_child(_layer)

	var bg := PanelContainer.new()
	bg.set_anchors_preset(Control.PRESET_CENTER)
	bg.offset_left = -280
	bg.offset_right = 280
	bg.offset_top = -240
	bg.offset_bottom = 240
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.08, 0.12, 0.94)
	sb.border_color = Color(0.28, 0.76, 1.0, 0.85)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(12)
	bg.add_theme_stylebox_override("panel", sb)
	_layer.add_child(bg)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	bg.add_child(vb)

	var hdr := HBoxContainer.new()
	vb.add_child(hdr)
	var title := Label.new()
	title.text = "QUICK CABLE CATALOG [Tab]"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_color_override("font_color", Color(0.32, 0.94, 1.0))
	hdr.add_child(title)

	_balance_lbl = Label.new()
	_balance_lbl.add_theme_color_override("font_color", Color(0.35, 0.98, 0.55))
	hdr.add_child(_balance_lbl)

	var close_b := Button.new()
	close_b.text = "X"
	close_b.pressed.connect(on_close)
	hdr.add_child(close_b)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(scroll)

	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 5)
	scroll.add_child(_list)


func toggle() -> bool:
	catalog_open = not catalog_open
	if _layer != null:
		_layer.visible = catalog_open
		if catalog_open:
			_populate()
	return catalog_open


func _populate() -> void:
	if _list == null:
		return
	if _balance_lbl != null:
		_balance_lbl.text = "Balance: $%.0f  " % GameState.money
	for c in _list.get_children():
		c.queue_free()

	for cab in PartRegistry.get_all_cables():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		_list.add_child(row)

		var lbl := Label.new()
		lbl.text = "%s  (%.2fm | %s)" % [cab.display_name, cab.length_m, cab.rating_label]
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 12)
		row.add_child(lbl)

		var buy_b := Button.new()
		buy_b.text = "Buy $%d" % cab.price
		var target_cab := cab
		buy_b.pressed.connect(func() -> void:
			if _on_buy.is_valid():
				_on_buy.call(target_cab.id)
			if _balance_lbl != null:
				_balance_lbl.text = "Balance: $%.0f  " % GameState.money
		)
		row.add_child(buy_b)
