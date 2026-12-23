extends RefCounted

signal item_selected(item: Node3D)

var _bench_title_lbl: Label = null
var _search_edit: LineEdit = null
var _cat_buttons: Dictionary = {}
var _compat_toggle: CheckButton = null
var _orbit_hint_lbl: Label = null
var _inspect_tray_box: HBoxContainer = null

# The room replaces its actors on load and reset. Never retain a stale node in a button.
var _items: Array[WeakRef] = []
var _target: WeakRef
var _selected_id: int = 0
var _tray_search: String = ""
var _tray_category: String = "all"
var _tray_compatible_only: bool = false


func setup(root: Node) -> void:
	_bench_title_lbl = root.get_node_or_null("InspectBottomBar/VBox/FilterRow/BenchTitleLabel") as Label
	_search_edit = root.get_node_or_null("InspectBottomBar/VBox/FilterRow/SearchEdit") as LineEdit
	_cat_buttons = {
		"all": root.get_node_or_null("InspectBottomBar/VBox/FilterRow/CatAll") as Button,
		"chassis": root.get_node_or_null("InspectBottomBar/VBox/FilterRow/CatChassis") as Button,
		"gpu": root.get_node_or_null("InspectBottomBar/VBox/FilterRow/CatGpu") as Button,
		"cooling": root.get_node_or_null("InspectBottomBar/VBox/FilterRow/CatCooling") as Button,
		"cable": root.get_node_or_null("InspectBottomBar/VBox/FilterRow/CatCable") as Button
	}
	_compat_toggle = root.get_node_or_null("InspectBottomBar/VBox/FilterRow/CompatibleToggle") as CheckButton
	_orbit_hint_lbl = root.get_node_or_null("InspectBottomBar/VBox/FilterRow/OrbitHintLabel") as Label
	_inspect_tray_box = root.get_node_or_null("InspectBottomBar/VBox/Scroll/InspectTrayBox") as HBoxContainer
	if _search_edit != null:
		_search_edit.text_changed.connect(_on_search_changed)
	if _compat_toggle != null:
		_compat_toggle.toggled.connect(_on_compatible_toggled)
	for key in _cat_buttons:
		var button := _cat_buttons[key] as Button
		if button != null:
			button.pressed.connect(_on_category_pressed.bind(str(key)))
	_update_cat_button_highlights()


func refresh_labels() -> void:
	if _bench_title_lbl != null:
		_bench_title_lbl.text = Loc.t("TRAY_TITLE")
	if _search_edit != null:
		_search_edit.placeholder_text = Loc.t("TRAY_SEARCH_PLACEHOLDER")
	if _compat_toggle != null:
		_compat_toggle.text = Loc.t("TRAY_COMPATIBLE_ONLY")
	if _orbit_hint_lbl != null:
		_orbit_hint_lbl.text = Loc.t("INSPECT_ORBIT_HINT")
	var cat_keys := {"all": "TRAY_CAT_ALL", "chassis": "TRAY_CAT_CHASSIS", "gpu": "TRAY_CAT_GPU", "cooling": "TRAY_CAT_COOLING", "cable": "TRAY_CAT_CABLE"}
	for ck in cat_keys.keys():
		var cb := _cat_buttons.get(ck) as Button
		if cb != null:
			cb.text = Loc.t(str(cat_keys[ck]))


func _on_search_changed(query: String) -> void:
	_tray_search = query.strip_edges().to_lower()
	_rebuild_tray_buttons()


func _on_compatible_toggled(enabled: bool) -> void:
	_tray_compatible_only = enabled
	_rebuild_tray_buttons()


func _on_category_pressed(category: String) -> void:
	_tray_category = category
	_update_cat_button_highlights()
	_rebuild_tray_buttons()


func clear_items() -> void:
	_items.clear()
	_target = null
	_selected_id = 0
	_clear_buttons()


func set_bench_parts(
	actors: Array[VSPartActor],
	selected_actor: VSPartActor,
	inspect_target: VSPartActor = null,
	loose_cables: Array[CLCableActor] = [],
	held_cable: CLCableActor = null
) -> void:
	_items.clear()
	_target = weakref(inspect_target) if is_instance_valid(inspect_target) else null
	_selected_id = selected_actor.get_instance_id() if is_instance_valid(selected_actor) else 0
	for actor in actors:
		if is_instance_valid(actor):
			_items.append(weakref(actor))
	if is_instance_valid(held_cable):
		_selected_id = held_cable.get_instance_id()
		_items.append(weakref(held_cable))
	for cable in loose_cables:
		if is_instance_valid(cable) and cable != held_cable:
			_items.append(weakref(cable))
	_rebuild_tray_buttons()


func set_tray_filter(query: String, category_filter: String = "all", compatible_only: bool = false) -> void:
	_tray_search = query.strip_edges().to_lower()
	_tray_category = category_filter.to_lower()
	_tray_compatible_only = compatible_only
	if _search_edit != null and _search_edit.text != query:
		_search_edit.text = query
	if _compat_toggle != null and _compat_toggle.button_pressed != compatible_only:
		_compat_toggle.set_pressed_no_signal(compatible_only)
	_update_cat_button_highlights()
	_rebuild_tray_buttons()


func get_visible_bench_part_ids() -> Array[String]:
	var ids: Array[String] = []
	if _inspect_tray_box == null:
		return ids
	for c in _inspect_tray_box.get_children():
		if c is Button and c.has_meta("part_id"):
			ids.append(str(c.get_meta("part_id")))
	return ids


func _update_cat_button_highlights() -> void:
	for ck in _cat_buttons.keys():
		var b := _cat_buttons[ck] as Button
		if b != null:
			b.add_theme_color_override(
				"font_color",
				Color(0.35, 0.96, 1.0) if str(ck) == _tray_category else Color(0.88, 0.92, 0.98)
			)


func _matches_category(pd: PartData) -> bool:
	if _tray_category == "all":
		return true
	if _tray_category == "chassis":
		return pd.category == PartData.Category.CHASSIS or pd.category == PartData.Category.RACK
	if _tray_category == "gpu":
		return pd.category == PartData.Category.GPU
	if _tray_category == "cooling":
		return pd.category == PartData.Category.CPU_COOLER or pd.category == PartData.Category.FAN or pd.category == PartData.Category.COOLING_PROP
	if _tray_category == "cable":
		return pd.category == PartData.Category.CABLE
	return true


func _is_compatible_with_target(pd: PartData, target: VSPartActor) -> bool:
	if target == null or target.model == null:
		return true
	var target_model := target.model
	for slot_id in target_model.get_all_slot_ids():
		if target_model.is_slot_occupied(slot_id):
			continue
		var sd := target_model.get_slot_def(slot_id)
		if sd != null and pd.has_any_tag(sd.accepted_tags):
			return true
	return false


func _clear_buttons() -> void:
	if not is_instance_valid(_inspect_tray_box):
		return
	for child in _inspect_tray_box.get_children():
		_inspect_tray_box.remove_child(child)
		child.queue_free()


func _rebuild_tray_buttons() -> void:
	if not is_instance_valid(_inspect_tray_box):
		return
	_clear_buttons()
	var target: VSPartActor = null
	if _target != null:
		target = _target.get_ref() as VSPartActor
		if target != null and target.is_queued_for_deletion():
			target = null
	var has_items := false
	for ref in _items:
		var item := ref.get_ref() as Node3D
		if item == null or item.is_queued_for_deletion():
			continue
		var selected := item.get_instance_id() == _selected_id
		var id: String
		var title: String
		if item is VSPartActor:
			var pd := (item as VSPartActor).part_data
			if pd == null:
				continue
			has_items = true
			if not _matches_category(pd) or (_tray_compatible_only and not _is_compatible_with_target(pd, target)):
				continue
			id = pd.id
			title = pd.display_name
		elif item is CLCableActor:
			var cable := item as CLCableActor
			if cable.cable_data == null or (not cable.is_loose and not selected):
				continue
			has_items = true
			if _tray_category not in ["all", "cable"]:
				continue
			if _tray_compatible_only and target != null and target.get_best_open_port_for_cable(cable.cable_data) == null:
				continue
			id = cable.cable_data.id
			title = cable.cable_data.display_name
		else:
			continue
		if not _tray_search.is_empty() and not (title + " " + id).to_lower().contains(_tray_search):
			continue
		_add_tray_button(ref, id, title, selected)

	if _inspect_tray_box.get_child_count() == 0:
		var empty := Label.new()
		empty.text = Loc.t("TRAY_NO_MATCH" if has_items else "TRAY_EMPTY")
		empty.add_theme_color_override("font_color", Color(0.70, 0.76, 0.84))
		_inspect_tray_box.add_child(empty)


func _add_tray_button(ref: WeakRef, item_id: String, title: String, selected: bool) -> void:
	var btn := Button.new()
	btn.text = ("▶ " if selected else "") + title
	btn.set_meta("part_id", item_id)
	if selected:
		btn.add_theme_color_override("font_color", Color(0.30, 0.98, 0.55))
	btn.pressed.connect(_on_item_pressed.bind(ref))
	_inspect_tray_box.add_child(btn)


func _on_item_pressed(ref: WeakRef) -> void:
	var item := ref.get_ref() as Node3D
	if item != null and not item.is_queued_for_deletion():
		item_selected.emit(item)
