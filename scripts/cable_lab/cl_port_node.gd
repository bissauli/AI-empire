class_name CLPortNode
extends StaticBody3D

var container_id: String = ""
var port_id: String = ""
var port_data: PortData = null
var graph: ConnectionGraph = null
var owner_actor: Node3D = null
var connected_visual: Node3D = null

var _col_shape: CollisionShape3D = null
var _plug_tip: Marker3D = null
var _link_led_mesh: MeshInstance3D = null
var _act_led_mesh: MeshInstance3D = null
var _dust_cap_mesh: MeshInstance3D = null
var _beacon_mesh: MeshInstance3D = null
var _beacon_mode: String = "off"
var _pulse_time: float = 0.0
var _act_blink_time: float = 0.0


func _ready() -> void:
	add_to_group("cl_port_nodes")
	collision_layer = 4
	collision_mask = 0
	set_meta("cl_port", self)
	_build_visuals()
	sync_from_graph()


func configure(p_container_id: String, p_port_id: String, p_port_data: PortData, p_graph: ConnectionGraph) -> void:
	container_id = p_container_id
	port_id = p_port_id
	port_data = p_port_data
	graph = p_graph
	name = "CLPort_%s_%s" % [container_id, port_id]


func _process(delta: float) -> void:
	if _beacon_mode != "off" and _beacon_mesh != null:
		_pulse_time += delta * 5.0
		var s: float = 1.0 + sin(_pulse_time) * 0.14
		if _beacon_mode == "targeted":
			s = 1.24 + sin(_pulse_time * 1.6) * 0.10
		_beacon_mesh.scale = Vector3(s, s, s)

	if _act_led_mesh != null and graph != null:
		var pn := graph.get_port(container_id, port_id)
		if pn != null and pn.link_state == "up" and pn.negotiated_speed_gbps > 0.0:
			_act_blink_time += delta * 9.0
			var on := sin(_act_blink_time + float(port_id.hash() % 7)) > 0.15
			_act_led_mesh.material_override = CableMaterialCache.get_mat(
				Color(1.0, 0.78, 0.15) if on else Color(0.18, 0.14, 0.06),
				0.0, 0.3, on, 1.8 if on else 0.0
			)


func _build_visuals() -> void:
	_col_shape = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.068, 0.068, 0.072)
	_col_shape.shape = box
	add_child(_col_shape)

	var accent := port_data.accent_color if port_data != null else Color(0.95, 0.62, 0.12)
	var fam := port_data.family if port_data != null else PortData.Family.POWER_AC
	var housing_sz := Vector3(0.036, 0.036, 0.022)
	if fam == PortData.Family.NETWORK_COPPER or fam == PortData.Family.NETWORK_FIBER:
		housing_sz = Vector3(0.024, 0.022, 0.020)
	elif fam == PortData.Family.POWER_DC_INTERNAL:
		housing_sz = Vector3(0.044, 0.020, 0.020)
	elif fam == PortData.Family.STORAGE:
		housing_sz = Vector3(0.022, 0.012, 0.018)

	var housing := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = housing_sz
	housing.mesh = hm
	housing.material_override = CableMaterialCache.get_mat(Color(0.13, 0.14, 0.17), 0.25, 0.55)
	add_child(housing)

	var collar := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(housing_sz.x + 0.006, housing_sz.y + 0.006, 0.006)
	collar.mesh = cm
	collar.material_override = CableMaterialCache.get_mat(accent, 0.2, 0.35, true, 0.40)
	collar.position = Vector3(0.0, 0.0, housing_sz.z * 0.5 - 0.002)
	add_child(collar)

	var cavity := MeshInstance3D.new()
	var cav_m := BoxMesh.new()
	cav_m.size = Vector3(housing_sz.x * 0.62, housing_sz.y * 0.62, 0.010)
	cavity.mesh = cav_m
	cavity.material_override = CableMaterialCache.get_mat(Color(0.02, 0.02, 0.03), 0.0, 0.85)
	cavity.position = Vector3(0.0, 0.0, housing_sz.z * 0.5)
	add_child(cavity)

	_link_led_mesh = MeshInstance3D.new()
	var lm := SphereMesh.new()
	lm.radius = 0.0045
	lm.height = 0.009
	_link_led_mesh.mesh = lm
	_link_led_mesh.position = Vector3(housing_sz.x * 0.42, housing_sz.y * 0.42, housing_sz.z * 0.5 + 0.003)
	add_child(_link_led_mesh)

	if port_data != null and port_data.has_activity_led:
		_act_led_mesh = MeshInstance3D.new()
		_act_led_mesh.mesh = lm
		_act_led_mesh.position = Vector3(-housing_sz.x * 0.42, housing_sz.y * 0.42, housing_sz.z * 0.5 + 0.003)
		_act_led_mesh.material_override = CableMaterialCache.get_mat(Color(0.18, 0.14, 0.06), 0.0, 0.3, false, 0.0)
		add_child(_act_led_mesh)

	if port_data != null and port_data.has_dust_cap:
		_dust_cap_mesh = MeshInstance3D.new()
		var dm := BoxMesh.new()
		dm.size = Vector3(housing_sz.x * 0.72, housing_sz.y * 0.72, 0.012)
		_dust_cap_mesh.mesh = dm
		_dust_cap_mesh.material_override = CableMaterialCache.get_mat(Color(0.85, 0.25, 0.25), 0.05, 0.50)
		_dust_cap_mesh.position = Vector3(0.0, 0.0, housing_sz.z * 0.5 + 0.006)
		add_child(_dust_cap_mesh)

	_plug_tip = Marker3D.new()
	_plug_tip.name = "PlugTip"
	_plug_tip.position = Vector3(0.0, 0.0, housing_sz.z * 0.5 + 0.012)
	add_child(_plug_tip)

	_beacon_mesh = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = maxf(housing_sz.x, housing_sz.y) * 0.75
	tm.outer_radius = maxf(housing_sz.x, housing_sz.y) * 1.05
	tm.rings = 16
	tm.ring_segments = 6
	_beacon_mesh.mesh = tm
	_beacon_mesh.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	_beacon_mesh.position = Vector3(0.0, 0.0, housing_sz.z * 0.5 + 0.010)
	_beacon_mesh.visible = false
	add_child(_beacon_mesh)


func set_beacon_mode(mode: String) -> void:
	_beacon_mode = mode
	if _beacon_mesh == null:
		return
	if mode == "off":
		_beacon_mesh.visible = false
		return
	_beacon_mesh.visible = true
	var col: Color
	match mode:
		"targeted":
			col = Color(0.25, 1.0, 0.45, 0.92)
		"incompatible", "too_far":
			col = Color(1.0, 0.22, 0.22, 0.88)
		_:
			col = Color(1.0, 0.72, 0.18, 0.62)
	_beacon_mesh.material_override = CableMaterialCache.get_mat(col, 0.0, 0.4, true, 1.4 if mode == "targeted" else 0.9)


func is_occupied() -> bool:
	return graph != null and graph.is_port_occupied(container_id, port_id)


func is_energized() -> bool:
	if graph != null:
		var pn := graph.get_port(container_id, port_id)
		return pn != null and pn.is_energized
	return port_data != null and port_data.is_root_source


func is_root_source() -> bool:
	return port_data != null and port_data.is_root_source


func set_collider_enabled(enabled: bool) -> void:
	if _col_shape != null:
		_col_shape.disabled = not enabled


func bind_graph(p_graph: ConnectionGraph) -> void:
	graph = p_graph
	if graph != null and not container_id.is_empty() and not port_id.is_empty():
		if graph.get_port(container_id, port_id) == null:
			graph.register_port(container_id, port_id, port_data)
	sync_from_graph()


func get_plug_global_position() -> Vector3:
	if _plug_tip != null and is_inside_tree():
		return _plug_tip.global_position
	return global_position


func get_plug_global_transform() -> Transform3D:
	if _plug_tip != null and is_inside_tree():
		return _plug_tip.global_transform
	return global_transform


func sync_from_graph() -> void:
	var pn := graph.get_port(container_id, port_id) if graph != null else null
	if _dust_cap_mesh != null:
		_dust_cap_mesh.visible = pn != null and pn.dust_cap_on and not is_occupied()

	if _link_led_mesh == null:
		return
	var col := Color(0.20, 0.18, 0.12)
	var emissive := false
	var energy := 0.0
	if pn != null:
		if pn.link_state == "polarity_err" or pn.link_state == "overload":
			col = Color(1.0, 0.20, 0.20)
			emissive = true
			energy = 2.2
		elif pn.is_energized or pn.link_state == "up":
			col = Color(0.18, 0.95, 1.0) if pn.negotiated_speed_gbps >= 10.0 else Color(0.20, 0.98, 0.38)
			emissive = true
			energy = 2.0
		elif is_occupied():
			col = Color(0.95, 0.65, 0.12)
			emissive = true
			energy = 1.6
	_link_led_mesh.material_override = CableMaterialCache.get_mat(col, 0.0, 0.3, emissive, energy)


func get_tooltip_text() -> String:
	if port_data == null:
		return port_id
	var fam_str := PortData.family_display_name(port_data.family)
	var spec := ""
	if port_data.max_speed_gbps > 0.0:
		spec = "%.0f Gbps" % port_data.max_speed_gbps
	elif port_data.max_power_w > 0.0:
		spec = "%.0fW / %.0fA" % [port_data.max_power_w, port_data.max_amps]

	var status := "Available"
	var pn := graph.get_port(container_id, port_id) if graph != null else null
	if pn != null:
		if pn.link_state == "polarity_err":
			status = "ERROR: Fiber Polarity Mismatch"
		elif is_occupied():
			if pn.negotiated_speed_gbps > 0.0:
				status = "Link UP (%.0f Gbps)" % pn.negotiated_speed_gbps
			elif pn.is_energized:
				status = "Connected (ENERGIZED)"
			else:
				status = "Connected (Unpowered)"
		elif pn.dust_cap_on:
			status = "Dust Cap On (auto-pops on plug)"
		elif pn.is_energized:
			status = "ENERGIZED Source"

	return "%s (%s%s) — %s" % [
		port_data.display_name,
		fam_str,
		(", " + spec) if not spec.is_empty() else "",
		status
	]
