class_name VSPartActor
extends Node3D

var model: ContainerModel = null
var part_data: PartData = null
var feel: FeelConfig = null
var connection_graph: ConnectionGraph = null

var is_loose: bool = true
var parent_actor: VSPartActor = null
var parent_slot_id: String = ""

var visual_root: Node3D = null
var body: StaticBody3D = null
var panel_picker: StaticBody3D = null
var power_btn_picker: StaticBody3D = null

var slots: Dictionary = {}        # slot_id (String) -> BuildSlot
var slot_pickers: Dictionary = {} # slot_id (String) -> StaticBody3D (layer 8)
var slot_beacons: Dictionary = {} # slot_id (String) -> MeshInstance3D
var ports: Dictionary = {}        # connector_id (String) -> CLPortNode
var child_actors: Dictionary = {} # slot_id (String) -> VSPartActor

var _access_panel_node: Node3D = null
var _panel_rest_pos: Vector3 = Vector3.ZERO
var _has_panel_rest_pos: bool = false
var _power_led_node: MeshInstance3D = null
var _power_btn_node: Node3D = null
var _fan_speed: float = 0.0
var _led_pulse_time: float = 0.0
var _snap_tween: Tween = null
var _panel_tween: Tween = null
var _shake_tween: Tween = null
var _led_boot_tween: Tween = null
var _place_tween: Tween = null
var _body_cols: Array[CollisionShape3D] = []
var _parsed_asset: PartAssetLoader.ParsedAsset = null


func _ready() -> void:
	add_to_group("vs_part_actors")


func setup(p_model: ContainerModel, p_feel: FeelConfig, p_loose: bool = true, p_graph: ConnectionGraph = null) -> void:
	model = p_model
	feel = p_feel
	is_loose = p_loose
	connection_graph = p_graph
	part_data = model.get_part_data() if model != null else null
	if part_data == null:
		return

	name = "Actor_" + model.instance_id
	position = model.world_position
	rotation_degrees = model.world_rotation_deg

	_parsed_asset = PartAssetLoader.load_part_visual(part_data)
	visual_root = _parsed_asset.root
	add_child(visual_root)

	_access_panel_node = _parsed_asset.panel_node if _parsed_asset.panel_node != null else visual_root.find_child("AccessPanel", true, false) as Node3D
	if _access_panel_node != null:
		_panel_rest_pos = _access_panel_node.position
		_has_panel_rest_pos = true
	_power_led_node = _parsed_asset.power_led if _parsed_asset.power_led != null else visual_root.find_child("PowerLED", true, false) as MeshInstance3D
	_power_btn_node = visual_root.find_child("PowerButtonMesh", true, false) as Node3D

	_build_body_collider()
	_build_slots()
	_build_ports()
	_build_panel_and_power_pickers()

	sync_panel_visual(false)
	sync_power_visual()


func _process(delta: float) -> void:
	var target_speed := 18.0 if (model != null and model.is_powered) else 0.0
	var ramp_rate := 30.0 if target_speed > _fan_speed else 22.0
	_fan_speed = move_toward(_fan_speed, target_speed, delta * ramp_rate)
	if _fan_speed > 0.01 and visual_root != null:
		_spin_fans_recursive(visual_root, delta * _fan_speed)
	if model != null and model.is_powered and _power_led_node != null and (_led_boot_tween == null or not _led_boot_tween.is_valid()):
		var pulse_spd := feel.led_pulse_speed if feel != null else 2.6
		_led_pulse_time += delta * pulse_spd
		var lmat := _power_led_node.material_override as StandardMaterial3D
		if lmat != null and lmat.emission_enabled:
			lmat.emission_energy_multiplier = 2.15 + sin(_led_pulse_time) * 0.35


func _spin_fans_recursive(node: Node, angle_step: float) -> void:
	if node is Node3D and node.has_meta("spin_fan"):
		(node as Node3D).rotate_y(angle_step)
	for child in node.get_children():
		_spin_fans_recursive(child, angle_step)


func _build_body_collider() -> void:
	body = StaticBody3D.new()
	body.name = "BodyCollider"
	body.collision_layer = 2
	body.collision_mask = 0
	body.set_meta("vs_actor", self)
	add_child(body)

	if _parsed_asset != null and not _parsed_asset.collision_shapes.is_empty():
		for entry in _parsed_asset.collision_shapes:
			var col := CollisionShape3D.new()
			col.shape = entry["shape"] as Shape3D
			col.transform = entry["transform"] as Transform3D
			body.add_child(col)
			_body_cols.append(col)
	else:
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = part_data.bounds_size
		col.shape = box
		col.position = part_data.bounds_offset
		body.add_child(col)
		_body_cols.append(col)


func _build_slots() -> void:
	if model == null:
		return
	var slot_ids: Array[String] = []
	if part_data.is_rack():
		# Create clean 2U-stepped rack bays (U1, U3, U5, ..., U39)
		for u in range(1, part_data.rack_unit_capacity - 1, 2):
			slot_ids.append(ContainerModel.make_rack_slot_id(u))
	else:
		slot_ids = model.get_all_slot_ids()

	for sid in slot_ids:
		var sdef := model.get_slot_def(sid)
		if sdef == null:
			continue
		var slot_node := BuildSlot.new()
		slot_node.name = "Slot_" + sid
		slot_node.configure_from_def(sdef, model, feel)
		if _parsed_asset != null and not sdef.socket_empty_name.is_empty() and _parsed_asset.sockets.has(sdef.socket_empty_name):
			slot_node.transform = _parsed_asset.sockets[sdef.socket_empty_name] as Transform3D
		add_child(slot_node)
		slots[sid] = slot_node

		# Layer-8 Inspect Mode picker
		var picker := StaticBody3D.new()
		picker.name = "SlotPicker_" + sid
		picker.collision_layer = 8
		picker.collision_mask = 0
		picker.set_meta("vs_slot_actor", self)
		picker.set_meta("vs_slot_id", sid)
		var pcol := CollisionShape3D.new()
		var pbox := BoxShape3D.new()
		if part_data.is_rack():
			pbox.size = Vector3(0.46, part_data.rack_u_height_m * 1.9, 0.72)
			pcol.position = Vector3(0.0, part_data.rack_u_height_m * 0.95, 0.0)
		else:
			pbox.size = Vector3(0.14, 0.08, 0.30)
		pcol.shape = pbox
		picker.add_child(pcol)
		slot_node.add_child(picker)
		slot_pickers[sid] = picker

		# Subtle slot beacon indicator (shown when carrying a matching part)
		var beacon := MeshInstance3D.new()
		var bm := BoxMesh.new()
		if part_data.is_rack():
			bm.size = Vector3(0.45, part_data.rack_u_height_m * 3.6, 0.70)
			beacon.position = Vector3(0.0, part_data.rack_u_height_m * 1.8, 0.0)
		else:
			bm.size = Vector3(0.12, 0.044, 0.28)
		beacon.mesh = bm
		var bmat := StandardMaterial3D.new()
		bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bmat.albedo_color = Color(0.22, 0.90, 1.0, 0.14)
		bmat.emission_enabled = true
		bmat.emission = Color(0.22, 0.90, 1.0)
		bmat.emission_energy_multiplier = 0.6
		beacon.material_override = bmat
		beacon.visible = false
		slot_node.add_child(beacon)
		slot_beacons[sid] = beacon


func _build_ports() -> void:
	if part_data == null or model == null:
		return
	for cdef in part_data.connectors:
		if cdef == null:
			continue
		var pdata := cdef.get_effective_port_data()
		if connection_graph != null:
			connection_graph.register_port(model.instance_id, cdef.connector_id, pdata)
		var port := CLPortNode.new()
		port.configure(model.instance_id, cdef.connector_id, pdata, connection_graph)
		port.owner_actor = self
		port.position = cdef.local_position
		port.rotation_degrees = cdef.local_rotation_deg
		if _parsed_asset != null and not cdef.socket_empty_name.is_empty() and _parsed_asset.ports.has(cdef.socket_empty_name):
			port.transform = _parsed_asset.ports[cdef.socket_empty_name] as Transform3D
		add_child(port)
		ports[cdef.connector_id] = port


func bind_connection_graph(p_graph: ConnectionGraph) -> void:
	connection_graph = p_graph
	for p_v in ports.values():
		var p := p_v as CLPortNode
		if p != null:
			p.bind_graph(p_graph)
	for child_v in child_actors.values():
		var child := child_v as VSPartActor
		if child != null:
			child.bind_connection_graph(p_graph)


func _build_panel_and_power_pickers() -> void:
	if part_data.has_access_panel and _access_panel_node != null:
		panel_picker = StaticBody3D.new()
		panel_picker.name = "AccessPanelPicker"
		panel_picker.collision_layer = 8
		panel_picker.collision_mask = 0
		panel_picker.set_meta("vs_panel_actor", self)
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		if _access_panel_node.name.to_upper().contains("SIDE"):
			box.size = Vector3(0.032, part_data.bounds_size.y - 0.04, part_data.bounds_size.z - 0.04)
			var side_sign := -1.0 if _panel_rest_pos.x < 0.0 else 1.0
			col.position = Vector3(side_sign * (part_data.bounds_size.x * 0.5), part_data.bounds_size.y * 0.5, 0.0)
		else:
			box.size = Vector3(part_data.bounds_size.x - 0.02, 0.032, part_data.bounds_size.z - 0.04)
			col.position = Vector3(0.0, part_data.bounds_size.y - 0.006, 0.0)
		col.shape = box
		panel_picker.add_child(col)
		add_child(panel_picker)

	if part_data.category == PartData.Category.CHASSIS:
		power_btn_picker = StaticBody3D.new()
		power_btn_picker.name = "PowerButtonPicker"
		power_btn_picker.collision_layer = 8 | 2
		power_btn_picker.collision_mask = 0
		power_btn_picker.set_meta("vs_power_actor", self)
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.065, 0.065, 0.045)
		col.shape = box
		col.position = Vector3(-0.18, part_data.bounds_size.y * 0.5 + 0.02, part_data.bounds_size.z * 0.5 + 0.01)
		power_btn_picker.add_child(col)
		add_child(power_btn_picker)


func attach_child_actor(slot_id: String, child_actor: VSPartActor, animate: bool = true) -> void:
	if child_actor == null or not slots.has(slot_id):
		return
	var slot_node := slots[slot_id] as BuildSlot
	if child_actor.get_parent() != null:
		child_actor.reparent(slot_node)
	else:
		slot_node.add_child(child_actor)

	child_actor.is_loose = false
	child_actor.parent_actor = self
	child_actor.parent_slot_id = slot_id
	child_actors[slot_id] = child_actor
	child_actor.set_colliders_enabled(true)
	child_actor.set_hovered(false)

	var target_pos := Vector3.ZERO
	var slide_offset := Vector3(0.0, 0.0, 0.22) if part_data.is_rack() else Vector3(0.0, 0.14, 0.0)
	var overshoot_pos := Vector3(0.0, 0.0, -0.008) if part_data.is_rack() else Vector3(0.0, -0.005, 0.0)
	child_actor.rotation = Vector3.ZERO

	if animate and is_inside_tree():
		if _snap_tween != null and _snap_tween.is_valid():
			_snap_tween.kill()
		child_actor.position = slide_offset
		var slide_dur := feel.snap_slide_duration_s if feel != null else 0.14
		var settle_dur := feel.snap_settle_duration_s if feel != null else 0.04
		var trans := feel.get_snap_transition_type() if feel != null else Tween.TRANS_CUBIC
		_snap_tween = create_tween()
		_snap_tween.set_trans(trans).set_ease(Tween.EASE_OUT)
		_snap_tween.tween_property(child_actor, "position", overshoot_pos, slide_dur)
		_snap_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_snap_tween.tween_property(child_actor, "position", target_pos, settle_dur)
		GameEvents.vfx_requested.emit(&"snap_confirm", child_actor.global_position, Vector3.UP)
	else:
		child_actor.position = target_pos

	if slot_pickers.has(slot_id):
		var sp := slot_pickers[slot_id] as StaticBody3D
		for c in sp.get_children():
			if c is CollisionShape3D:
				(c as CollisionShape3D).disabled = true


func detach_child_actor(slot_id: String, world_parent: Node3D, world_pos: Vector3) -> VSPartActor:
	if not child_actors.has(slot_id):
		return null
	var child_actor := child_actors[slot_id] as VSPartActor
	child_actors.erase(slot_id)
	if child_actor == null or not is_instance_valid(child_actor):
		return null

	child_actor.is_loose = true
	child_actor.parent_actor = null
	child_actor.parent_slot_id = ""
	if world_parent != null:
		child_actor.reparent(world_parent)
		child_actor.global_position = world_pos
		child_actor.rotation = Vector3.ZERO

	if slot_pickers.has(slot_id):
		var sp := slot_pickers[slot_id] as StaticBody3D
		for c in sp.get_children():
			if c is CollisionShape3D:
				(c as CollisionShape3D).disabled = false
	return child_actor


func detach_all_children_recursive(world_parent: Node3D) -> void:
	for sid_v in child_actors.keys().duplicate():
		var child := child_actors[sid_v] as VSPartActor
		if child != null:
			child.detach_all_children_recursive(world_parent)
			detach_child_actor(str(sid_v), world_parent, global_position)


func sync_panel_visual(animate: bool = true) -> void:
	if _access_panel_node == null or model == null:
		return
	var is_open := model.panel_open
	if panel_picker != null:
		for c in panel_picker.get_children():
			if c is CollisionShape3D:
				(c as CollisionShape3D).disabled = is_open

	var rest_pos := _panel_rest_pos if _has_panel_rest_pos else Vector3(0.0, part_data.bounds_size.y - 0.006, 0.0)
	var is_side := _access_panel_node.name.to_upper().contains("SIDE")
	var side_sign := -1.0 if rest_pos.x <= 0.0 else 1.0
	var lift_pos := rest_pos + (Vector3(side_sign * 0.025, 0.0, 0.0) if is_side else Vector3(0.0, 0.008, 0.0))
	var open_pos := lift_pos + Vector3(0.0, 0.0, -0.45)
	if animate and is_inside_tree():
		if _panel_tween != null and _panel_tween.is_valid():
			_panel_tween.kill()
		_access_panel_node.visible = true
		var dur := feel.panel_slide_duration_s if feel != null else 0.24
		_panel_tween = create_tween()
		if is_open:
			_panel_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			_panel_tween.tween_property(_access_panel_node, "position", lift_pos, 0.045)
			_panel_tween.tween_property(_access_panel_node, "position", open_pos, dur)
		else:
			_panel_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			_panel_tween.tween_property(_access_panel_node, "position", rest_pos, dur)
		if is_open:
			_panel_tween.tween_callback(func() -> void:
				if is_instance_valid(_access_panel_node) and model != null and model.panel_open:
					_access_panel_node.visible = false
			)
	else:
		_access_panel_node.position = open_pos if is_open else rest_pos
		_access_panel_node.visible = not is_open


func sync_power_visual() -> void:
	if _power_led_node == null or model == null:
		return
	var mat := _power_led_node.material_override as StandardMaterial3D
	if mat == null:
		mat = StandardMaterial3D.new()
		_power_led_node.material_override = mat
	if model.is_powered:
		mat.albedo_color = Color(0.22, 1.0, 0.42)
		mat.emission_enabled = true
		mat.emission = Color(0.22, 1.0, 0.42)
		mat.emission_energy_multiplier = 2.2
	else:
		if _led_boot_tween != null and _led_boot_tween.is_valid():
			_led_boot_tween.kill()
		mat.albedo_color = Color(0.18, 0.18, 0.22)
		mat.emission_enabled = false


func play_power_boot_sequence() -> void:
	if not is_inside_tree():
		return
	if _power_btn_node != null:
		var rest_z := _power_btn_node.position.z
		var btn_tw := create_tween()
		btn_tw.tween_property(_power_btn_node, "position:z", rest_z - 0.004, 0.045)
		btn_tw.tween_property(_power_btn_node, "position:z", rest_z, 0.075)
	if _power_led_node != null:
		var mat := _power_led_node.material_override as StandardMaterial3D
		if mat == null:
			mat = StandardMaterial3D.new()
			_power_led_node.material_override = mat
		if _led_boot_tween != null and _led_boot_tween.is_valid():
			_led_boot_tween.kill()
		mat.emission_enabled = true
		mat.albedo_color = Color(1.0, 0.72, 0.18)
		mat.emission = Color(1.0, 0.72, 0.18)
		mat.emission_energy_multiplier = 2.4
		_led_boot_tween = create_tween()
		_led_boot_tween.tween_interval(0.08)
		_led_boot_tween.tween_callback(func() -> void:
			mat.emission_energy_multiplier = 0.2
		)
		_led_boot_tween.tween_interval(0.06)
		_led_boot_tween.tween_callback(func() -> void:
			mat.albedo_color = Color(0.22, 1.0, 0.42)
			mat.emission = Color(0.22, 1.0, 0.42)
			mat.emission_energy_multiplier = 2.8
		)
		GameEvents.vfx_requested.emit(&"power_boot", _power_led_node.global_position, Vector3.UP)


func play_place_settle() -> void:
	if visual_root == null or not is_inside_tree():
		return
	if _place_tween != null and _place_tween.is_valid():
		_place_tween.kill()
	var dur := feel.place_settle_duration_s if feel != null else 0.11
	visual_root.position = Vector3(0.0, 0.028, 0.0)
	_place_tween = create_tween()
	_place_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_place_tween.tween_property(visual_root, "position", Vector3(0.0, -0.003, 0.0), dur * 0.65)
	_place_tween.tween_property(visual_root, "position", Vector3.ZERO, dur * 0.35)


func play_error_shake() -> void:
	if visual_root == null or not is_inside_tree():
		return
	if _shake_tween != null and _shake_tween.is_valid():
		_shake_tween.kill()
	visual_root.position = Vector3.ZERO
	var amp := feel.error_shake_amplitude_m if feel != null else 0.004
	var dur := feel.error_shake_duration_s if feel != null else 0.15
	var step_t := dur / 4.0
	_shake_tween = create_tween()
	_shake_tween.tween_property(visual_root, "position:x", amp, step_t)
	_shake_tween.tween_property(visual_root, "position:x", -amp, step_t)
	_shake_tween.tween_property(visual_root, "position:x", amp * 0.5, step_t)
	_shake_tween.tween_property(visual_root, "position:x", 0.0, step_t)


func set_hovered(hovered: bool) -> void:
	VSGreyboxMesh.apply_hover_overlay(visual_root, hovered)


func set_colliders_enabled(enabled: bool) -> void:
	for col in _body_cols:
		if is_instance_valid(col):
			col.disabled = not enabled
	for port_v in ports.values():
		var port := port_v as CLPortNode
		if port != null:
			port.set_collider_enabled(enabled)
	if power_btn_picker != null:
		for c in power_btn_picker.get_children():
			if c is CollisionShape3D:
				(c as CollisionShape3D).disabled = not enabled
	if panel_picker != null:
		var enable_panel := enabled and (model == null or not model.panel_open)
		for c in panel_picker.get_children():
			if c is CollisionShape3D:
				(c as CollisionShape3D).disabled = not enable_panel


func set_slot_beacons_for_part(carried_part: PartData, highlighted_slot_id: String = "") -> void:
	for sid_v in slot_beacons.keys():
		var sid := str(sid_v)
		var beacon := slot_beacons[sid] as MeshInstance3D
		if beacon == null:
			continue
		if carried_part == null or model == null:
			beacon.visible = false
			continue
		var res := CompatibilityEngine.can_install_in_slot(model, sid, carried_part)
		if res.ok or sid == highlighted_slot_id:
			beacon.visible = true
			var bmat := beacon.material_override as StandardMaterial3D
			if bmat != null:
				var col := Color(0.22, 1.0, 0.45, 0.35) if res.ok else Color(1.0, 0.25, 0.25, 0.32)
				if sid == highlighted_slot_id and res.ok:
					col = Color(0.22, 1.0, 0.45, 0.55)
				bmat.albedo_color = col
				bmat.emission = Color(col.r, col.g, col.b)
		else:
			beacon.visible = false


func is_container_energized() -> bool:
	if part_data != null and part_data.is_rack():
		var ac_in := ports.get("rack_ac_in") as CLPortNode
		return ac_in != null and ac_in.is_energized()
	for p_v in ports.values():
		var p := p_v as CLPortNode
		if p != null and p.port_data != null:
			var is_pwr := p.port_data.family == PortData.Family.POWER_AC or p.port_data.family == PortData.Family.POWER_DC_INTERNAL
			if is_pwr and p.port_data.role == PortData.Role.SINK and p.is_energized():
				return true
	return false


func on_cables_changed() -> void:
	refresh_downstream_power()


func refresh_downstream_power() -> void:
	for p_v in ports.values():
		var p := p_v as CLPortNode
		if p != null:
			p.sync_from_graph()
	if model != null and model.is_powered and not is_container_energized():
		model.set_powered(false)
		sync_power_visual()
		GameEvents.container_power_changed.emit(model.instance_id, false)
		GameEvents.notification_pushed.emit("Power lost — %s shut down." % part_data.display_name, "warning")
	for child_v in child_actors.values():
		var child := child_v as VSPartActor
		if child != null:
			child.refresh_downstream_power()


func has_connected_cables() -> bool:
	for p_v in ports.values():
		var p := p_v as CLPortNode
		if p != null and p.is_occupied():
			return true
	for child_v in child_actors.values():
		var child := child_v as VSPartActor
		if child != null and child.has_connected_cables():
			return true
	return false


func get_best_open_port_for_cable(cable_data: CableData, start_port: CLPortNode = null) -> CLPortNode:
	if cable_data == null:
		return null
	for p_v in ports.values():
		var p := p_v as CLPortNode
		if p == null or p.port_data == null or p.is_occupied():
			continue
		if start_port != null and start_port.port_data != null:
			var check := cable_data.can_bridge_ports(start_port.port_data, p.port_data, 0.0)
			var res := check.get("result") as CompatibilityResult
			if res != null and res.ok:
				return p
		else:
			var match_a := cable_data.connector_a != null and cable_data.connector_a.mates_with_port(p.port_data).ok
			var match_b := cable_data.connector_b != null and cable_data.connector_b.mates_with_port(p.port_data).ok
			if match_a or match_b:
				return p
	return null
