class_name VSCablePort
extends StaticBody3D

var connector_def: ConnectorDef = null
var owner_actor: Node3D = null
var owner_instance_id: String = ""
var is_root_source: bool = false

var connected_port: VSCablePort = null
var connected_cable: Node3D = null

var _plug_tip: Marker3D = null
var _led_mat: StandardMaterial3D = null
var _beacon_mesh: MeshInstance3D = null
var _beacon_mat: StandardMaterial3D = null
var _beacon_mode: String = "off"
var _pulse_time: float = 0.0


func _ready() -> void:
	add_to_group("vs_cable_ports")
	collision_layer = 4
	collision_mask = 0
	_build_visuals()
	refresh_led()


func configure(p_def: ConnectorDef, p_owner: Node3D, p_owner_id: String) -> void:
	connector_def = p_def
	owner_actor = p_owner
	owner_instance_id = p_owner_id
	if p_def != null:
		name = "Port_" + p_def.connector_id
		is_root_source = p_def.is_root_source
		position = p_def.local_position
		rotation_degrees = p_def.local_rotation_deg
	refresh_led()


func _process(delta: float) -> void:
	if _beacon_mode == "off" or _beacon_mesh == null:
		return
	_pulse_time += delta * 5.0
	var s: float = 1.0 + sin(_pulse_time) * 0.14
	if _beacon_mode == "targeted":
		s = 1.25 + sin(_pulse_time * 1.6) * 0.10
	_beacon_mesh.scale = Vector3(s, s, s)


func _build_visuals() -> void:
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.095, 0.095, 0.095)
	col.shape = box
	add_child(col)

	var is_pwr := connector_def == null or connector_def.kind == ConnectorDef.Kind.POWER
	var collar_col := Color(0.95, 0.62, 0.12) if is_pwr else Color(0.18, 0.78, 1.0)

	var housing := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(0.044, 0.044, 0.022)
	housing.mesh = hm
	housing.material_override = VSGreyboxMesh.make_standard_mat(Color(0.14, 0.15, 0.18), 0.25, 0.55)
	add_child(housing)

	var collar := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(0.052, 0.052, 0.008)
	collar.mesh = cm
	collar.material_override = VSGreyboxMesh.make_standard_mat(collar_col, 0.2, 0.35, true, 0.45)
	collar.position = Vector3(0.0, 0.0, 0.010)
	add_child(collar)

	var cavity := MeshInstance3D.new()
	var cav_m := BoxMesh.new()
	cav_m.size = Vector3(0.026, 0.026, 0.012)
	cavity.mesh = cav_m
	cavity.material_override = VSGreyboxMesh.make_standard_mat(Color(0.03, 0.03, 0.04), 0.0, 0.8)
	cavity.position = Vector3(0.0, 0.0, 0.011)
	add_child(cavity)

	var led := MeshInstance3D.new()
	var lm := SphereMesh.new()
	lm.radius = 0.007
	lm.height = 0.014
	led.mesh = lm
	_led_mat = StandardMaterial3D.new()
	_led_mat.emission_enabled = true
	led.material_override = _led_mat
	led.position = Vector3(0.018, 0.018, 0.014)
	add_child(led)

	_plug_tip = Marker3D.new()
	_plug_tip.name = "PlugTip"
	_plug_tip.position = Vector3(0.0, 0.0, 0.024)
	add_child(_plug_tip)

	_beacon_mesh = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.038
	tm.outer_radius = 0.052
	tm.rings = 16
	tm.ring_segments = 8
	_beacon_mesh.mesh = tm
	_beacon_mesh.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	_beacon_mesh.position = Vector3(0.0, 0.0, 0.022)
	_beacon_mat = StandardMaterial3D.new()
	_beacon_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_beacon_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_beacon_mat.emission_enabled = true
	_beacon_mesh.material_override = _beacon_mat
	_beacon_mesh.visible = false
	add_child(_beacon_mesh)


func set_beacon_mode(mode: String) -> void:
	_beacon_mode = mode
	if _beacon_mesh == null or _beacon_mat == null:
		return
	if mode == "off":
		_beacon_mesh.visible = false
		return
	_beacon_mesh.visible = true
	var col: Color
	match mode:
		"targeted":
			col = Color(0.25, 1.0, 0.45, 0.92)
		"too_far":
			col = Color(1.0, 0.22, 0.22, 0.88)
		_:
			col = Color(1.0, 0.72, 0.18, 0.60)
	_beacon_mat.albedo_color = col
	_beacon_mat.emission = Color(col.r, col.g, col.b)
	_beacon_mat.emission_energy_multiplier = 1.6 if mode == "targeted" else 1.0


func is_occupied() -> bool:
	return connected_port != null


func get_plug_global_position() -> Vector3:
	if _plug_tip != null and is_inside_tree():
		return _plug_tip.global_position
	return global_position


func is_energized(visited: Array = []) -> bool:
	if is_root_source:
		return true
	if visited.has(self):
		return false
	var next_visited := visited.duplicate()
	next_visited.append(self)

	if connector_def != null and connector_def.role == ConnectorDef.Role.SOURCE:
		if owner_actor != null and owner_actor.has_method("is_port_energized"):
			return bool(owner_actor.call("is_port_energized", self, next_visited))
		if connected_port != null:
			return connected_port.is_energized(next_visited)
		return false

	if connected_port != null:
		return connected_port.is_energized(next_visited)
	return false


func refresh_led() -> void:
	if _led_mat == null:
		return
	var col: Color
	if is_energized():
		col = Color(0.20, 0.98, 0.38)
	elif is_occupied():
		col = Color(0.95, 0.65, 0.12)
	else:
		col = Color(0.35, 0.25, 0.10)
	_led_mat.albedo_color = col
	_led_mat.emission = col
	_led_mat.emission_energy_multiplier = 2.0
