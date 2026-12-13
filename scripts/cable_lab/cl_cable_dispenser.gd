class_name CLCableDispenser
extends Node3D

var catalog: Array[CableData] = []
var selected_idx: int = 0
var tray_point: Marker3D = null

var _screen_lbl: Label3D = null
var _spawn_count: int = 0


func _ready() -> void:
	catalog = PartRegistry.get_all_cables()
	_build_station()
	_refresh_screen()
	if GameEvents != null and not GameEvents.money_changed.is_connected(_on_money_changed):
		GameEvents.money_changed.connect(_on_money_changed)


func _on_money_changed(_new_amount: float) -> void:
	_refresh_screen()


func get_selected_cable() -> CableData:
	if catalog.is_empty():
		return null
	return catalog[posmod(selected_idx, catalog.size())]


func select_cable_by_id(cable_id: String) -> bool:
	for i in range(catalog.size()):
		if catalog[i].id == cable_id:
			selected_idx = i
			_refresh_screen()
			return true
	return false


func cycle_selection(delta_idx: int) -> void:
	if catalog.is_empty():
		return
	selected_idx = posmod(selected_idx + delta_idx, catalog.size())
	_refresh_screen()


## Charges GameState.money for the selected cable and spawns a coiled CLCableActor on the tray.
func dispense_selected(world_parent: Node3D) -> CLCableActor:
	var cab := get_selected_cable()
	if cab == null or world_parent == null:
		return null
	if not GameState.spend_money(float(cab.price)):
		GameEvents.notification_pushed.emit(
			"Not enough money: need $%d (have $%.0f)." % [cab.price, GameState.money],
			"warning"
		)
		GameEvents.sfx_requested.emit(&"error_reject", global_position, true, 1.0)
		return null

	_spawn_count += 1
	var actor := CLCableActor.new()
	actor.setup(cab, "disp_%s_%d" % [cab.id, _spawn_count])
	world_parent.add_child(actor)

	var jitter := Vector3(
		float((_spawn_count % 3) - 1) * 0.08,
		0.0,
		float(((_spawn_count / 3) % 2) * 0.08 - 0.04)
	)
	var spawn_pos := (tray_point.global_position if tray_point != null else global_position) + jitter
	actor.global_position = spawn_pos
	actor.play_settle_bounce()

	GameEvents.vfx_requested.emit(&"snap_confirm", spawn_pos, Vector3.UP)
	GameEvents.notification_pushed.emit("Dispensed %s (-$%d)" % [cab.display_name, cab.price], "success")
	_refresh_screen()
	return actor


func _build_station() -> void:
	var body_mat := CableMaterialCache.get_mat(Color(0.16, 0.18, 0.22), 0.45, 0.50)
	var tray_mat := CableMaterialCache.get_mat(Color(0.24, 0.27, 0.32), 0.35, 0.60)
	var screen_mat := CableMaterialCache.get_mat(Color(0.05, 0.08, 0.12), 0.1, 0.3, true, 0.35)

	# Main kiosk base + tray
	_add_static_box("CabinetBase", Vector3(0.0, 0.55, 0.0), Vector3(0.76, 1.10, 0.54), body_mat)
	_add_static_box("SpawnTray", Vector3(0.0, 0.80, 0.36), Vector3(0.68, 0.06, 0.34), tray_mat)
	_add_static_box("ScreenPanel", Vector3(0.0, 1.32, 0.08), Vector3(0.70, 0.42, 0.14), screen_mat)

	tray_point = Marker3D.new()
	tray_point.name = "TrayPoint"
	tray_point.position = Vector3(0.0, 0.835, 0.36)
	add_child(tray_point)

	_screen_lbl = Label3D.new()
	_screen_lbl.position = Vector3(0.0, 1.32, 0.16)
	_screen_lbl.font_size = 24
	_screen_lbl.pixel_size = 0.0022
	_screen_lbl.modulate = Color(0.32, 0.94, 1.0)
	_screen_lbl.outline_size = 4
	add_child(_screen_lbl)

	# 3 clickable 3D buttons: < PREV | BUY | NEXT >
	_add_button("prev", "< PREV", Vector3(-0.22, 1.00, 0.29), Color(0.24, 0.46, 0.72))
	_add_button("dispense", "BUY CABLE", Vector3(0.0, 1.00, 0.29), Color(0.18, 0.76, 0.42))
	_add_button("next", "NEXT >", Vector3(0.22, 1.00, 0.29), Color(0.24, 0.46, 0.72))


func _add_static_box(n_name: String, pos: Vector3, sz: Vector3, mat: Material) -> void:
	var sb := StaticBody3D.new()
	sb.name = n_name
	sb.position = pos
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = sz
	col.shape = box
	sb.add_child(col)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = mat
	sb.add_child(mi)
	add_child(sb)


func _add_button(action_id: String, text: String, pos: Vector3, col_tint: Color) -> void:
	var sb := StaticBody3D.new()
	sb.name = "Btn_" + action_id
	sb.collision_layer = 2
	sb.collision_mask = 0
	sb.position = pos
	sb.set_meta("cl_dispenser", self)
	sb.set_meta("cl_dispenser_action", action_id)
	sb.set_meta("cl_dispenser_label", text)

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.18, 0.08, 0.04)
	col.shape = box
	sb.add_child(col)

	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.17, 0.075, 0.032)
	mi.mesh = bm
	mi.material_override = CableMaterialCache.get_mat(col_tint, 0.2, 0.4, true, 0.55)
	sb.add_child(mi)

	var lbl := Label3D.new()
	lbl.text = text
	lbl.position = Vector3(0.0, 0.0, 0.020)
	lbl.font_size = 20
	lbl.pixel_size = 0.0022
	lbl.modulate = Color(0.95, 0.98, 1.0)
	lbl.outline_size = 4
	sb.add_child(lbl)

	add_child(sb)


func _refresh_screen() -> void:
	if _screen_lbl == null:
		return
	var cab := get_selected_cable()
	if cab == null:
		_screen_lbl.text = "CABLE DISPENSER\nNo cables loaded"
		return
	var fam := PortData.family_display_name(cab.family)
	var rating := cab.rating_label if not cab.rating_label.is_empty() else ("%.1fm" % cab.length_m)
	_screen_lbl.text = "CABLE DISPENSER (%d/%d)\n%s\n%s  |  %.2fm  |  %s\nPrice: $%d   |   Balance: $%.0f" % [
		selected_idx + 1,
		catalog.size(),
		cab.display_name,
		fam,
		cab.length_m,
		rating,
		cab.price,
		GameState.money
	]
