class_name CLQuickCatalogUI
extends RefCounted

const THEME_PATH: String = "res://resources/ui/ai_empire_theme.tres"

var catalog_open: bool = false

var _layer: CanvasLayer = null
var _title_lbl: Label = null
var _list: VBoxContainer = null
var _balance_lbl: Label = null
var _search_edit: LineEdit = null
var _filter_buttons: Dictionary = {}
var _family_filter: String = "all"
var _search_text: String = ""
var _on_buy: Callable = Callable()


func build(parent: Node, on_close: Callable, on_buy: Callable) -> void:
	_on_buy = on_buy
	_layer = CanvasLayer.new()
	_layer.layer = 25
	_layer.visible = false
	parent.add_child(_layer)

	var bg := PanelContainer.new()
	bg.set_anchors_preset(Control.PRESET_CENTER)
	bg.offset_left = -310
	bg.offset_right = 310
	bg.offset_top = -260
	bg.offset_bottom = 260
	if ResourceLoader.exists(THEME_PATH):
		bg.theme = ResourceLoader.load(THEME_PATH) as Theme
	_layer.add_child(bg)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	bg.add_child(vb)

	var hdr := HBoxContainer.new()
	vb.add_child(hdr)
	_title_lbl = Label.new()
	_title_lbl.text = Loc.t("CAT_TITLE", [BuildInput.get_action_key_label(&"toggle_tray")])
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_lbl.add_theme_color_override("font_color", Color(0.32, 0.94, 1.0))
	hdr.add_child(_title_lbl)

	_balance_lbl = Label.new()
	_balance_lbl.add_theme_color_override("font_color", Color(0.35, 0.98, 0.55))
	hdr.add_child(_balance_lbl)

	var close_b := Button.new()
	close_b.text = "X"
	close_b.pressed.connect(on_close)
	hdr.add_child(close_b)

	var f_row := HBoxContainer.new()
	f_row.add_theme_constant_override("separation", 6)
	vb.add_child(f_row)

	_search_edit = LineEdit.new()
	_search_edit.placeholder_text = Loc.t("TRAY_SEARCH_PLACEHOLDER")
	_search_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search_edit.text_changed.connect(func(txt: String) -> void:
		_search_text = txt.strip_edges().to_lower()
		_populate()
	)
	f_row.add_child(_search_edit)

	for pair in [
		["all", "CAT_FILTER_ALL"],
		["power", "CAT_FILTER_POWER"],
		["copper", "CAT_FILTER_COPPER"],
		["fiber", "CAT_FILTER_FIBER"],
		["internal", "CAT_FILTER_INTERNAL"]
	]:
		var btn := Button.new()
		btn.text = Loc.t(pair[1])
		var fk: String = pair[0]
		btn.pressed.connect(func() -> void:
			_family_filter = fk
			_populate()
		)
		f_row.add_child(btn)
		_filter_buttons[fk] = btn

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
			if _title_lbl != null:
				_title_lbl.text = Loc.t("CAT_TITLE", [BuildInput.get_action_key_label(&"toggle_tray")])
			_populate()
	return catalog_open


func _matches_family(cab: CableData) -> bool:
	if _family_filter == "all":
		return true
	if _family_filter == "power":
		return cab.family == PortData.Family.POWER_AC
	if _family_filter == "copper":
		return cab.family == PortData.Family.NETWORK_COPPER
	if _family_filter == "fiber":
		return cab.family == PortData.Family.NETWORK_FIBER
	if _family_filter == "internal":
		return cab.family == PortData.Family.POWER_DC_INTERNAL or cab.family == PortData.Family.STORAGE or cab.family == PortData.Family.VIDEO
	return true


func _populate() -> void:
	if _list == null:
		return
	if _balance_lbl != null:
		_balance_lbl.text = Loc.t("CAT_BALANCE_FMT", [GameState.money]) + "  "
	for fk in _filter_buttons.keys():
		var fb := _filter_buttons[fk] as Button
		if fb != null:
			fb.add_theme_color_override("font_color", Color(0.35, 0.96, 1.0) if str(fk) == _family_filter else Color(0.9, 0.95, 1.0))

	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()

	for cab in PartRegistry.get_all_cables():
		if not _matches_family(cab):
			continue
		if not _search_text.is_empty():
			var hay := (cab.display_name + " " + cab.id + " " + cab.rating_label).to_lower()
			if hay.find(_search_text) == -1:
				continue

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		_list.add_child(row)

		var lbl := Label.new()
		lbl.text = "%s  (%.2fm | %s)" % [cab.display_name, cab.length_m, cab.rating_label]
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 12)
		row.add_child(lbl)

		var buy_b := Button.new()
		buy_b.text = Loc.t("CAT_BUY_FMT", [cab.price])
		var target_cab := cab
		buy_b.pressed.connect(func() -> void:
			if _on_buy.is_valid():
				_on_buy.call(target_cab.id)
			if _balance_lbl != null:
				_balance_lbl.text = Loc.t("CAT_BALANCE_FMT", [GameState.money]) + "  "
		)
		row.add_child(buy_b)
