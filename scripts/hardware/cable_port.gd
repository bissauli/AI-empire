class_name CablePort
extends StaticBody3D

@export var cable_kind: String = "power" # "power" or "network"
@export var port_role: String = "sink"   # "source" or "sink"
@export var port_label: String = "Port"

var owner_device: Node = null
var connected_cable: Node3D = null
var connected_port: CablePort = null
var is_root_source: bool = false

var _plug_tip: Marker3D
var _led_mat: StandardMaterial3D
var _beacon_mesh: MeshInstance3D
var _beacon_mat: StandardMaterial3D
var _highlight_mode: String = "off"
var _pulse_time: float = 0.0

func _ready() -> void:
	add_to_group("cable_ports")
	collision_layer = 2
	collision_mask = 0
	_build_visuals()
	refresh_led()

func _process(delta: float) -> void:
	if _highlight_mode == "off" or _beacon_mesh == null:
		return
	_pulse_time += delta * 5.0
	var s: float = 1.0 + sin(_pulse_time) * 0.14
	if _highlight_mode == "targeted":
		s = 1.25 + sin(_pulse_time * 1.6) * 0.10
	_beacon_mesh.scale = Vector3(s, s, s)

func _build_visuals() -> void:
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.085, 0.085, 0.085)
	col.shape = box
	add_child(col)

	var collar_col := Color(0.95, 0.62, 0.12) if cable_kind == "power" else Color(0.18, 0.78, 1.0)
	var housing_mat := StandardMaterial3D.new()
	housing_mat.albedo_color = Color(0.14, 0.15, 0.18)
	housing_mat.roughness = 0.55

	var collar_mat := StandardMaterial3D.new()
	collar_mat.albedo_color = collar_col
	collar_mat.roughness = 0.35
	collar_mat.emission_enabled = true
	collar_mat.emission = collar_col
	collar_mat.emission_energy_multiplier = 0.45

	var housing := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(0.044, 0.044, 0.022)
	housing.mesh = hm
	housing.material_override = housing_mat
	add_child(housing)

	var collar := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(0.052, 0.052, 0.008)
	collar.mesh = cm
	collar.material_override = collar_mat
	collar.position = Vector3(0.0, 0.0, 0.010)
	add_child(collar)

	var cavity := MeshInstance3D.new()
	var cav_m := BoxMesh.new()
	cav_m.size = Vector3(0.026, 0.026, 0.012)
	cavity.mesh = cav_m
	var cav_mat := StandardMaterial3D.new()
	cav_mat.albedo_color = Color(0.03, 0.03, 0.04)
	cavity.material_override = cav_mat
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
	_plug_tip.position = Vector3(0.0, 0.0, 0.022)
	add_child(_plug_tip)

	# Translucent pulsing beacon ring (only visible when holding/wiring a cable)
	_beacon_mesh = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.036
	tm.outer_radius = 0.050
	tm.rings = 16
	tm.ring_segments = 8
	_beacon_mesh.mesh = tm
	_beacon_mesh.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	_beacon_mesh.position = Vector3(0.0, 0.0, 0.020)
	_beacon_mat = StandardMaterial3D.new()
	_beacon_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_beacon_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_beacon_mat.emission_enabled = true
	_beacon_mesh.material_override = _beacon_mat
	_beacon_mesh.visible = false
	add_child(_beacon_mesh)

func set_highlight(mode: String) -> void:
	_highlight_mode = mode
	if _beacon_mesh == null or _beacon_mat == null:
		return
	if mode == "off":
		_beacon_mesh.visible = false
		return

	_beacon_mesh.visible = true
	var col: Color
	match mode:
		"targeted":
			col = Color(0.25, 1.0, 0.45, 0.90)
		"too_far":
			col = Color(1.0, 0.22, 0.22, 0.85)
		_:
			col = Color(1.0, 0.72, 0.18, 0.58) if cable_kind == "power" else Color(0.22, 0.85, 1.0, 0.58)
	_beacon_mat.albedo_color = col
	_beacon_mat.emission = Color(col.r, col.g, col.b)
	_beacon_mat.emission_energy_multiplier = 1.6 if mode == "targeted" else 1.0

func is_occupied() -> bool:
	return connected_port != null

func get_plug_global_position() -> Vector3:
	if _plug_tip != null and is_inside_tree():
		return _plug_tip.global_position
	return global_position

func can_connect_to(other: CablePort, kind: String) -> Dictionary:
	if other == null:
		return {"ok": false, "reason": "No target port"}
	if cable_kind != kind or other.cable_kind != kind:
		return {"ok": false, "reason": "Wrong cable type (need %s cable)" % other.cable_kind}
	if other == self:
		return {"ok": false, "reason": "Cannot plug cable into the same port"}
	if owner_device != null and owner_device == other.owner_device:
		return {"ok": false, "reason": "Cannot connect a device to itself"}
	if is_occupied():
		return {"ok": false, "reason": "%s is already occupied" % port_label}
	if other.is_occupied():
		return {"ok": false, "reason": "%s is already occupied" % other.port_label}
	if port_role == "sink" and other.port_role == "sink":
		return {"ok": false, "reason": "Connect to a power/network source, not another input"}
	if is_root_source and other.is_root_source:
		return {"ok": false, "reason": "Cannot link two wall sources together"}
	return {"ok": true, "reason": ""}

func is_energized(visited: Array = []) -> bool:
	if cable_kind != "power":
		return false
	if GameState.breaker_tripped:
		return false
	if is_root_source:
		return true
	if visited.has(self):
		return false
	var next_visited := visited.duplicate()
	next_visited.append(self)

	if port_role == "sink":
		if connected_port != null:
			return connected_port.is_energized(next_visited)
		return false
	else:
		if owner_device != null and owner_device.has_method("is_port_energized"):
			return owner_device.is_port_energized(self, next_visited)
		if connected_port != null:
			return connected_port.is_energized(next_visited)
		return false

func is_network_linked(visited: Array = []) -> bool:
	if cable_kind != "network":
		return false
	if is_root_source:
		return true
	if visited.has(self):
		return false
	var next_visited := visited.duplicate()
	next_visited.append(self)

	if port_role == "sink":
		if connected_port != null:
			return connected_port.is_network_linked(next_visited)
		return false
	else:
		if owner_device != null and owner_device.has_method("is_port_network_linked"):
			return owner_device.is_port_network_linked(self, next_visited)
		if connected_port != null:
			return connected_port.is_network_linked(next_visited)
		return false

func refresh_led() -> void:
	if _led_mat == null:
		return
	var col: Color
	if cable_kind == "power":
		if GameState.breaker_tripped:
			col = Color(0.95, 0.15, 0.15)
		elif is_energized():
			col = Color(0.20, 0.98, 0.38)
		elif is_occupied():
			col = Color(0.95, 0.65, 0.12)
		else:
			col = Color(0.35, 0.25, 0.10)
	else:
		if is_network_linked():
			col = Color(0.20, 0.85, 1.0)
		elif is_occupied():
			col = Color(0.95, 0.65, 0.12)
		else:
			col = Color(0.12, 0.22, 0.35)
	_led_mat.albedo_color = col
	_led_mat.emission = col
	_led_mat.emission_energy_multiplier = 2.0

func get_interaction_prompt(player: Node = null) -> String:
	var wiring_port: Variant = player.get("active_start_port") if player != null else null
	if wiring_port is CablePort:
		var start_p := wiring_port as CablePort
		var check := start_p.can_connect_to(self, start_p.cable_kind)
		if check["ok"]:
			return "[E] Plug into %s" % port_label
		return str(check["reason"])

	var held: Variant = player.get("held_item") if player != null else null
	if held != null and held.get("spec") != null:
		var spec: Dictionary = held.get("spec")
		if int(spec.get("slot_type", -1)) == PartCatalog.SlotType.CABLE:
			var kind := str(spec.get("cable_kind", "power"))
			if kind != cable_kind:
				return "Wrong cable (need %s cable)" % cable_kind
			if is_occupied():
				return "%s occupied ([R] Unplug)" % port_label
			return "[E] Start %s cable from %s" % [cable_kind.capitalize(), port_label]

	if is_occupied():
		return "%s (Connected) | [R] Unplug Cable" % port_label
	return "%s (Hold %s cable to connect)" % [port_label, cable_kind.capitalize()]
