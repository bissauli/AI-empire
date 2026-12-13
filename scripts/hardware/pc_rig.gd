class_name PCRig
extends StaticBody3D

@export var rig_id: String = "rig_1"

var installed_parts: Dictionary = {}
var side_panel_open: bool = false
var has_thermal_paste: bool = false
var internal_cables: Dictionary = {"atx_24": false, "cpu_8": false, "gpu_8": false}
var has_power_cable: bool = false
var has_network_cable: bool = false
var connected_outlet: Node = null
var power_cable_node: Node3D = null
var is_powered: bool = false

var power_port: CablePort
var network_port: CablePort

var _case_node: Node3D
var _side_panel_node: Node3D = null
var _side_panel_closed_x: float = 0.0
var _side_panel_tween: Tween = null
var _side_panel_picker: StaticBody3D = null
var _thumbscrews: Array[MeshInstance3D] = []
var _slot_pickers: Dictionary = {}
var _cable_plug_nodes: Dictionary = {}
var _highlighted_target: String = ""
var _main_col: CollisionShape3D = null
var _paste_mesh: MeshInstance3D = null
var _internal_cable_nodes: Dictionary = {}
var _power_led: MeshInstance3D
var _sockets: Dictionary = {}
var _preview_node: Node3D = null
var _preview_part_id: String = ""

func _ready() -> void:
	add_to_group("pc_rigs")
	collision_layer = 3
	collision_mask = 1

	_main_col = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.24, 0.48, 0.46)
	_main_col.shape = box
	_main_col.position = Vector3(0.0, 0.24, 0.0)
	add_child(_main_col)

	_build_sockets()
	_build_cable_ports()
	_build_internal_cable_plugs()
	_set_case_visual("case_stanza_scrap")

func _process(delta: float) -> void:
	if not is_powered:
		return
	for slot_name in installed_parts.keys():
		var entry: Dictionary = installed_parts[slot_name]
		var part_node: Node3D = entry.get("node") as Node3D
		if part_node != null:
			_spin_fans_recursive(part_node, delta)

func _spin_fans_recursive(node: Node, delta: float) -> void:
	if node is Node3D and node.has_meta("spin_fan"):
		(node as Node3D).rotate_y(delta * 16.0)
	for child in node.get_children():
		_spin_fans_recursive(child, delta)

func _build_sockets() -> void:
	var socket_defs := {
		"MOTHERBOARD": [Vector3(0.088, 0.28, -0.04), Vector3.ZERO],
		"CPU": [Vector3(0.056, 0.31, -0.05), Vector3(0.0, 0.0, 90.0)],
		"CPU_COOLER": [Vector3(0.022, 0.31, -0.05), Vector3(0.0, 0.0, 90.0)],
		"RAM_0": [Vector3(0.062, 0.31, 0.024), Vector3(90.0, 0.0, 90.0)],
		"RAM_1": [Vector3(0.062, 0.31, 0.044), Vector3(90.0, 0.0, 90.0)],
		"STORAGE": [Vector3(0.076, 0.19, 0.095), Vector3(0.0, 0.0, 90.0)],
		"GPU_0": [Vector3(0.024, 0.230, -0.065), Vector3.ZERO],
		"GPU_1": [Vector3(0.024, 0.175, -0.065), Vector3.ZERO],
		"PSU": [Vector3(0.012, 0.062, -0.145), Vector3.ZERO],
		"CASE_FAN": [Vector3(0.0, 0.36, -0.212), Vector3.ZERO],
		"POWER_PORT": [Vector3(0.045, 0.065, -0.235), Vector3(0.0, 180.0, 0.0)],
		"NETWORK_PORT": [Vector3(-0.045, 0.30, -0.235), Vector3(0.0, 180.0, 0.0)]
	}
	for key in socket_defs.keys():
		var m := Marker3D.new()
		m.name = key
		m.position = socket_defs[key][0]
		m.rotation_degrees = socket_defs[key][1]
		add_child(m)
		_sockets[key] = m

func _build_cable_ports() -> void:
	power_port = CablePort.new()
	power_port.name = "PCPowerPort"
	power_port.cable_kind = "power"
	power_port.port_role = "sink"
	power_port.port_label = "PC PSU Power In"
	power_port.owner_device = self
	var pm := _sockets["POWER_PORT"] as Marker3D
	power_port.position = pm.position
	power_port.rotation_degrees = pm.rotation_degrees
	add_child(power_port)

	network_port = CablePort.new()
	network_port.name = "PCNetworkPort"
	network_port.cable_kind = "network"
	network_port.port_role = "sink"
	network_port.port_label = "PC Ethernet Port"
	network_port.owner_device = self
	var nm := _sockets["NETWORK_PORT"] as Marker3D
	network_port.position = nm.position
	network_port.rotation_degrees = nm.rotation_degrees
	add_child(network_port)

func _set_case_visual(case_part_id: String) -> void:
	if _case_node != null:
		_case_node.queue_free()
	_case_node = HardwareMeshFactory.build_mesh(case_part_id)
	add_child(_case_node)
	_power_led = _case_node.find_child("PowerLED", true, false) as MeshInstance3D
	_side_panel_node = _case_node.find_child("SidePanel", true, false) as Node3D
	if _side_panel_node != null:
		_side_panel_closed_x = _side_panel_node.position.x
		if side_panel_open:
			_side_panel_node.position.x = _side_panel_closed_x - 0.28
			_side_panel_node.visible = false
	_rebuild_side_panel_picker()
	_rebuild_thumbscrews()
	_update_power_led()
	_apply_side_panel_state(false)

func _rebuild_thumbscrews() -> void:
	for ts in _thumbscrews:
		if is_instance_valid(ts):
			ts.queue_free()
	_thumbscrews.clear()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.65, 0.68, 0.72)
	mat.metallic = 0.85
	mat.roughness = 0.28
	var cm := CylinderMesh.new()
	cm.top_radius = 0.0065
	cm.bottom_radius = 0.0065
	cm.height = 0.014
	for pos in [Vector3(-0.122, 0.44, -0.19), Vector3(-0.122, 0.44, 0.19), Vector3(-0.122, 0.06, -0.19), Vector3(-0.122, 0.06, 0.19)]:
		var ts := MeshInstance3D.new()
		ts.mesh = cm
		ts.material_override = mat
		ts.position = pos
		ts.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		add_child(ts)
		_thumbscrews.append(ts)

func _apply_side_panel_state(animate: bool) -> void:
	if _side_panel_node == null:
		return
	if _side_panel_tween != null and _side_panel_tween.is_valid():
		_side_panel_tween.kill()
	if animate and is_inside_tree():
		_side_panel_tween = create_tween()
		_side_panel_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		if side_panel_open:
			_side_panel_node.visible = true
			for ts in _thumbscrews:
				ts.visible = true
				_side_panel_tween.parallel().tween_property(ts, "position:x", -0.155, 0.14)
				_side_panel_tween.parallel().tween_property(ts, "rotation:x", TAU, 0.14)
			_side_panel_tween.tween_property(_side_panel_node, "position:x", _side_panel_closed_x - 0.28, 0.20)
			_side_panel_tween.tween_callback(func():
				if is_instance_valid(_side_panel_node) and side_panel_open:
					_side_panel_node.visible = false
				for ts in _thumbscrews:
					if is_instance_valid(ts):
						ts.visible = false
			)
		else:
			_side_panel_node.visible = true
			_side_panel_tween.tween_property(_side_panel_node, "position:x", _side_panel_closed_x, 0.20)
			for ts in _thumbscrews:
				ts.visible = true
				ts.position.x = -0.155
				_side_panel_tween.tween_property(ts, "position:x", -0.122, 0.10)
	else:
		_side_panel_node.position.x = _side_panel_closed_x - (0.28 if side_panel_open else 0.0)
		_side_panel_node.visible = not side_panel_open
		for ts in _thumbscrews:
			ts.visible = not side_panel_open
			ts.position.x = -0.122

func toggle_side_panel(open: bool) -> void:
	side_panel_open = open
	if _side_panel_picker != null:
		for c in _side_panel_picker.get_children():
			if c is CollisionShape3D:
				(c as CollisionShape3D).disabled = open
	_apply_side_panel_state(true)
	GameEvents.rig_updated.emit(rig_id, get_stats())

func _update_power_led() -> void:
	if _power_led == null:
		return
	var mat := _power_led.material_override as StandardMaterial3D
	if mat == null:
		mat = StandardMaterial3D.new()
		_power_led.material_override = mat
	if is_powered:
		mat.albedo_color = Color(0.25, 1.0, 0.4)
		mat.emission_enabled = true
		mat.emission = Color(0.2, 1.0, 0.35)
		mat.emission_energy_multiplier = 2.0
	else:
		mat.albedo_color = Color(0.18, 0.18, 0.2)
		mat.emission_enabled = false

func get_power_port_global_position() -> Vector3:
	if power_port != null and is_inside_tree():
		return power_port.get_plug_global_position()
	var port := _sockets.get("POWER_PORT") as Marker3D
	if port != null:
		return port.global_position
	return global_position + Vector3(0.045, 0.085, -0.235)

func get_best_open_port(cable_kind: String, _prefer_role: String = "") -> CablePort:
	if cable_kind == "power" and power_port != null and not power_port.is_occupied():
		return power_port
	if cable_kind == "network" and network_port != null and not network_port.is_occupied():
		return network_port
	return null

func is_power_energized() -> bool:
	if GameState.breaker_tripped:
		return false
	if power_port != null and power_port.is_occupied():
		return power_port.is_energized()
	return has_power_cable

func is_network_connected() -> bool:
	if network_port != null and network_port.is_occupied():
		return network_port.is_network_linked()
	return has_network_cable

func on_cables_changed() -> void:
	if power_port != null:
		has_power_cable = power_port.is_occupied()
		power_port.refresh_led()
	if network_port != null:
		has_network_cable = network_port.is_occupied()
		network_port.refresh_led()
	if is_powered and not is_power_energized():
		force_shutdown("Power disconnected!")
	else:
		GameEvents.rig_updated.emit(rig_id, get_stats())

func show_install_preview(item: HardwareItem) -> void:
	if item == null:
		clear_install_preview()
		return
	var check: Dictionary = can_install(item)
	var slot_name: String = str(check.get("slot_name", ""))
	if slot_name == "" or slot_name == "CASE":
		clear_install_preview()
		return
	var marker := _sockets.get(slot_name) as Marker3D
	if marker == null:
		clear_install_preview()
		return

	if _preview_node != null and _preview_part_id == item.part_id:
		return

	clear_install_preview()
	_preview_part_id = item.part_id
	_preview_node = HardwareMeshFactory.build_mesh(item.part_id)
	var col := Color(0.20, 0.95, 0.45) if bool(check.get("ok", false)) else Color(0.95, 0.22, 0.22)
	HardwareMeshFactory.apply_ghost_material(_preview_node, col)
	marker.add_child(_preview_node)

func clear_install_preview() -> void:
	if _preview_node != null:
		_preview_node.queue_free()
		_preview_node = null
	_preview_part_id = ""

func can_install(item: HardwareItem) -> Dictionary:
	if item == null:
		return {"ok": false, "reason": "No item", "slot_name": ""}
	return _can_install_spec(item.spec)

func _can_install_spec(spec: Dictionary) -> Dictionary:
	if spec.is_empty():
		return {"ok": false, "reason": "Unknown part", "slot_name": ""}

	var slot_type: int = int(spec.get("slot_type", -1))
	var internal_types := [
		PartCatalog.SlotType.MOTHERBOARD,
		PartCatalog.SlotType.CPU,
		PartCatalog.SlotType.CPU_COOLER,
		PartCatalog.SlotType.RAM,
		PartCatalog.SlotType.STORAGE,
		PartCatalog.SlotType.GPU,
		PartCatalog.SlotType.PSU,
		PartCatalog.SlotType.CASE_FAN
	]
	if internal_types.has(slot_type) and not side_panel_open:
		return {"ok": false, "reason": "Remove Side Panel first! Press [F] for Build Mode", "slot_name": ""}

	match slot_type:
		PartCatalog.SlotType.CASE:
			return {"ok": true, "reason": "", "slot_name": "CASE"}
		PartCatalog.SlotType.MOTHERBOARD:
			if installed_parts.has("MOTHERBOARD"):
				return {"ok": false, "reason": "Slot full: press [R] on PC to remove parts", "slot_name": "MOTHERBOARD"}
			return {"ok": true, "reason": "", "slot_name": "MOTHERBOARD"}
		PartCatalog.SlotType.PSU:
			if installed_parts.has("PSU"):
				return {"ok": false, "reason": "Slot full: press [R] on PC to remove parts", "slot_name": "PSU"}
			return {"ok": true, "reason": "", "slot_name": "PSU"}
		PartCatalog.SlotType.CASE_FAN:
			if installed_parts.has("CASE_FAN"):
				return {"ok": false, "reason": "Slot full: press [R] on PC to remove parts", "slot_name": "CASE_FAN"}
			return {"ok": true, "reason": "", "slot_name": "CASE_FAN"}
		PartCatalog.SlotType.CPU:
			if not installed_parts.has("MOTHERBOARD"):
				return {"ok": false, "reason": "Install a Motherboard first!", "slot_name": ""}
			if installed_parts.has("CPU"):
				return {"ok": false, "reason": "Slot full: press [R] on PC to remove parts", "slot_name": "CPU"}
			return {"ok": true, "reason": "", "slot_name": "CPU"}
		PartCatalog.SlotType.CPU_COOLER:
			if not installed_parts.has("MOTHERBOARD"):
				return {"ok": false, "reason": "Install a Motherboard first!", "slot_name": ""}
			if not installed_parts.has("CPU"):
				return {"ok": false, "reason": "Install a CPU first!", "slot_name": ""}
			if installed_parts.has("CPU_COOLER"):
				return {"ok": false, "reason": "Slot full: press [R] on PC to remove parts", "slot_name": "CPU_COOLER"}
			return {"ok": true, "reason": "", "slot_name": "CPU_COOLER"}
		PartCatalog.SlotType.STORAGE:
			if not installed_parts.has("MOTHERBOARD"):
				return {"ok": false, "reason": "Install a Motherboard first!", "slot_name": ""}
			if installed_parts.has("STORAGE"):
				return {"ok": false, "reason": "Slot full: press [R] on PC to remove parts", "slot_name": "STORAGE"}
			return {"ok": true, "reason": "", "slot_name": "STORAGE"}
		PartCatalog.SlotType.RAM:
			if not installed_parts.has("MOTHERBOARD"):
				return {"ok": false, "reason": "Install a Motherboard first!", "slot_name": ""}
			var mobo_spec: Dictionary = installed_parts["MOTHERBOARD"]["spec"]
			var max_ram: int = clampi(int(mobo_spec.get("ram_slots", 2)), 1, 2)
			for i in range(max_ram):
				var s := "RAM_%d" % i
				if not installed_parts.has(s):
					return {"ok": true, "reason": "", "slot_name": s}
			return {"ok": false, "reason": "Slot full: press [R] on PC to remove parts", "slot_name": ""}
		PartCatalog.SlotType.GPU:
			if not installed_parts.has("MOTHERBOARD"):
				return {"ok": false, "reason": "Install a Motherboard first!", "slot_name": ""}
			var mobo_spec: Dictionary = installed_parts["MOTHERBOARD"]["spec"]
			var max_gpu: int = clampi(int(mobo_spec.get("gpu_slots", 1)), 1, 2)
			for i in range(max_gpu):
				var s := "GPU_%d" % i
				if not installed_parts.has(s):
					return {"ok": true, "reason": "", "slot_name": s}
			return {"ok": false, "reason": "Slot full: press [R] on PC to remove parts", "slot_name": ""}
		PartCatalog.SlotType.CABLE:
			return {"ok": false, "reason": "Use [E] to connect cable to PC port", "slot_name": ""}
		_:
			return {"ok": false, "reason": "Cannot install this inside PC", "slot_name": ""}

func install_part(item: HardwareItem) -> bool:
	var check: Dictionary = can_install(item)
	if not check["ok"]:
		GameEvents.notification_pushed.emit(check["reason"], "warning")
		return false

	clear_install_preview()
	var ok: bool = _install_into_slot(item.part_id, item.spec, check["slot_name"], true)
	if ok:
		item.queue_free()
		GameEvents.rig_updated.emit(rig_id, get_stats())
	return ok

func install_part_by_id(part_id: String) -> bool:
	var spec: Dictionary = PartCatalog.get_part(part_id)
	var check: Dictionary = _can_install_spec(spec)
	if not check["ok"]:
		return false
	var ok: bool = _install_into_slot(part_id, spec, check["slot_name"], false)
	if ok:
		GameEvents.rig_updated.emit(rig_id, get_stats())
	return ok

func _install_into_slot(part_id: String, spec: Dictionary, slot_name: String, animate: bool = true) -> bool:
	if slot_name == "CASE":
		_set_case_visual(part_id)
		installed_parts["CASE"] = {"part_id": part_id, "spec": spec, "node": _case_node}
		return true

	var marker := _sockets.get(slot_name) as Marker3D
	if marker == null:
		return false

	var visual: Node3D = HardwareMeshFactory.build_mesh(part_id)
	marker.add_child(visual)
	if animate and is_inside_tree():
		visual.position = Vector3(-0.20, 0.04, 0.0)
		var tw := create_tween()
		tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(visual, "position", Vector3.ZERO, 0.16)
	installed_parts[slot_name] = {"part_id": part_id, "spec": spec, "node": visual}
	_create_slot_picker(slot_name, marker, spec)
	return true

func apply_thermal_paste() -> Dictionary:
	if not side_panel_open:
		return {"ok": false, "message": "Remove Side Panel first!"}
	if not installed_parts.has("MOTHERBOARD") or not installed_parts.has("CPU"):
		return {"ok": false, "message": "Install a Motherboard and CPU first!"}
	if installed_parts.has("CPU_COOLER"):
		return {"ok": false, "message": "Remove CPU Cooler before applying thermal paste!"}

	has_thermal_paste = true
	if _paste_mesh != null and is_instance_valid(_paste_mesh):
		_paste_mesh.queue_free()
		_paste_mesh = null

	var cpu_marker := _sockets.get("CPU") as Marker3D
	if cpu_marker != null:
		var mi := MeshInstance3D.new()
		mi.name = "ThermalPasteDab"
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.014
		cyl.bottom_radius = 0.016
		cyl.height = 0.004
		mi.mesh = cyl
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.68, 0.72, 0.76)
		mat.metallic = 0.65
		mat.roughness = 0.35
		mi.material_override = mat
		mi.position = Vector3(0.0, 0.008, 0.0)
		cpu_marker.add_child(mi)
		_paste_mesh = mi

	GameEvents.rig_updated.emit(rig_id, get_stats())
	return {"ok": true, "message": "Thermal paste applied!"}

func connect_internal_cable(cable_key: String) -> Dictionary:
	if not side_panel_open:
		return {"ok": false, "message": "Remove Side Panel first!"}
	if not installed_parts.has("PSU"):
		return {"ok": false, "message": "Install a PSU first!"}

	var target_pos := Vector3.ZERO
	var mid_offset := Vector3(-0.04, 0.04, 0.0)
	var cable_color := Color(0.14, 0.16, 0.20)
	var radius := 0.007

	match cable_key:
		"atx_24":
			if not installed_parts.has("MOTHERBOARD"):
				return {"ok": false, "message": "Install a Motherboard first!"}
			var mobo_m := _sockets.get("MOTHERBOARD") as Marker3D
			target_pos = (mobo_m.position if mobo_m != null else Vector3(0.088, 0.28, -0.04)) + Vector3(-0.015, 0.0, 0.09)
			mid_offset = Vector3(-0.055, 0.02, 0.05)
			cable_color = Color(0.15, 0.42, 0.85)
			radius = 0.009
		"cpu_8":
			if not installed_parts.has("CPU"):
				return {"ok": false, "message": "Install a CPU first!"}
			var cpu_m := _sockets.get("CPU") as Marker3D
			target_pos = (cpu_m.position if cpu_m != null else Vector3(0.050, 0.32, -0.05)) + Vector3(0.01, 0.075, -0.045)
			mid_offset = Vector3(-0.045, 0.06, -0.03)
			cable_color = Color(0.90, 0.65, 0.18)
			radius = 0.006
		"gpu_8":
			if not installed_parts.has("GPU_0") and not installed_parts.has("GPU_1"):
				return {"ok": false, "message": "Install a GPU first!"}
			var gpu_slot := "GPU_0" if installed_parts.has("GPU_0") else "GPU_1"
			var gpu_m := _sockets.get(gpu_slot) as Marker3D
			target_pos = (gpu_m.position if gpu_m != null else Vector3(0.025, 0.235, -0.07)) + Vector3(-0.035, 0.01, 0.04)
			mid_offset = Vector3(-0.065, 0.02, 0.04)
			cable_color = Color(0.88, 0.28, 0.28)
			radius = 0.0065
		_:
			return {"ok": false, "message": "Unknown internal cable: %s" % cable_key}

	if _internal_cable_nodes.has(cable_key):
		var old_node := _internal_cable_nodes[cable_key] as Node
		if old_node != null and is_instance_valid(old_node):
			old_node.queue_free()
		_internal_cable_nodes.erase(cable_key)

	var psu_m := _sockets.get("PSU") as Marker3D
	var start_pos := (psu_m.position if psu_m != null else Vector3(0.015, 0.085, -0.14)) + Vector3(0.0, 0.02, 0.06)
	var tube := _create_braided_tube(start_pos, target_pos, mid_offset, cable_color, radius)
	tube.name = "InternalCable_%s" % cable_key
	add_child(tube)
	_internal_cable_nodes[cable_key] = tube

	internal_cables[cable_key] = true
	GameEvents.rig_updated.emit(rig_id, get_stats())
	return {"ok": true, "message": "Connected %s cable!" % cable_key}

func connect_all_internal_cables() -> int:
	var connected_count: int = 0
	for key in ["atx_24", "cpu_8", "gpu_8"]:
		if not bool(internal_cables.get(key, false)):
			var res := connect_internal_cable(key)
			if bool(res.get("ok", false)):
				connected_count += 1
	return connected_count

func _clear_internal_cable(cable_key: String) -> void:
	internal_cables[cable_key] = false
	if _internal_cable_nodes.has(cable_key):
		var node := _internal_cable_nodes[cable_key] as Node
		if node != null and is_instance_valid(node):
			node.queue_free()
		_internal_cable_nodes.erase(cable_key)

func _create_braided_tube(start_pos: Vector3, end_pos: Vector3, mid_offset: Vector3, color: Color, radius: float) -> Node3D:
	var root := Node3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.65
	mat.metallic = 0.15

	var mid := (start_pos + end_pos) * 0.5 + mid_offset
	var segments := 10
	var pts: Array[Vector3] = []
	for i in range(segments + 1):
		var t := float(i) / float(segments)
		var omt := 1.0 - t
		var p := omt * omt * start_pos + 2.0 * omt * t * mid + t * t * end_pos
		pts.append(p)

	for i in range(segments):
		var a := pts[i]
		var b := pts[i + 1]
		var seg_vec := b - a
		var seg_len := seg_vec.length()
		if seg_len < 0.001:
			continue
		var mi := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = radius
		cyl.bottom_radius = radius
		cyl.height = seg_len + radius * 0.6
		cyl.radial_segments = 8
		mi.mesh = cyl
		mi.material_override = mat
		mi.position = (a + b) * 0.5
		var up := Vector3.UP
		var dir := seg_vec.normalized()
		if absf(dir.dot(up)) > 0.999:
			mi.rotation_degrees = Vector3(180.0, 0.0, 0.0) if dir.y < 0.0 else Vector3.ZERO
		else:
			mi.basis = Basis(Quaternion(up, dir))
		root.add_child(mi)

	var plug_mat := StandardMaterial3D.new()
	plug_mat.albedo_color = Color(0.08, 0.08, 0.10)
	plug_mat.roughness = 0.5
	for end_pt in [start_pos, end_pos]:
		var plug := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(radius * 3.0, radius * 2.8, radius * 3.2)
		plug.mesh = pm
		plug.material_override = plug_mat
		plug.position = end_pt
		root.add_child(plug)

	return root

func reset_to_empty(case_part_id: String = "") -> void:
	if is_powered:
		force_shutdown("")
	for key in ["atx_24", "cpu_8", "gpu_8"]:
		_clear_internal_cable(key)
	has_thermal_paste = false
	if _paste_mesh != null and is_instance_valid(_paste_mesh):
		_paste_mesh.queue_free()
		_paste_mesh = null
	for slot_name in installed_parts.keys():
		if slot_name == "CASE":
			continue
		var node := installed_parts[slot_name].get("node") as Node
		if is_instance_valid(node):
			node.queue_free()
		if _slot_pickers.has(slot_name):
			var sp := _slot_pickers[slot_name] as Node
			if is_instance_valid(sp):
				sp.queue_free()
			_slot_pickers.erase(slot_name)
	installed_parts.clear()
	if case_part_id != "":
		var spec := PartCatalog.get_part(case_part_id)
		_set_case_visual(case_part_id)
		installed_parts["CASE"] = {"part_id": case_part_id, "spec": spec, "node": _case_node}
	toggle_side_panel(false)
	GameEvents.rig_updated.emit(rig_id, get_stats())

func remove_last_part() -> HardwareItem:
	var order: Array[String] = [
		"GPU_1", "GPU_0",
		"RAM_1", "RAM_0",
		"CPU_COOLER", "CPU", "PSU", "STORAGE", "CASE_FAN", "MOTHERBOARD"
	]
	for s in order:
		if installed_parts.has(s):
			var res := remove_part_in_slot(s)
			if bool(res.get("ok", false)):
				return res.get("item") as HardwareItem
	return null

func remove_part_in_slot(slot_name: String) -> Dictionary:
	if slot_name == "SIDE_PANEL":
		toggle_side_panel(true)
		return {"ok": true, "message": "Removed Side Panel", "item": null}

	if not installed_parts.has(slot_name):
		return {"ok": false, "message": "Nothing installed in %s" % slot_name, "item": null}

	if not side_panel_open and slot_name != "CASE":
		return {"ok": false, "message": "Remove the Side Panel first!", "item": null}

	if slot_name == "CPU" and installed_parts.has("CPU_COOLER"):
		return {"ok": false, "message": "Remove the CPU Cooler before removing the CPU!", "item": null}

	if slot_name == "MOTHERBOARD":
		for dep in ["CPU_COOLER", "CPU", "RAM_0", "RAM_1", "GPU_0", "GPU_1", "STORAGE"]:
			if installed_parts.has(dep):
				return {"ok": false, "message": "Remove all Motherboard components (%s) first!" % dep, "item": null}

	if is_powered:
		force_shutdown("PC shut down while removing part")

	var entry: Dictionary = installed_parts[slot_name]
	var part_id: String = str(entry["part_id"])
	var part_node := entry.get("node") as Node3D
	if part_node != null:
		part_node.queue_free()
	installed_parts.erase(slot_name)

	if _slot_pickers.has(slot_name):
		var sp := _slot_pickers[slot_name] as Node
		if is_instance_valid(sp):
			sp.queue_free()
		_slot_pickers.erase(slot_name)

	if slot_name == "PSU":
		_clear_internal_cable("atx_24")
		_clear_internal_cable("cpu_8")
		_clear_internal_cable("gpu_8")
	elif slot_name == "MOTHERBOARD":
		_clear_internal_cable("atx_24")
		_clear_internal_cable("cpu_8")
		_clear_internal_cable("gpu_8")
	elif slot_name == "CPU":
		_clear_internal_cable("cpu_8")
		has_thermal_paste = false
		if _paste_mesh != null and is_instance_valid(_paste_mesh):
			_paste_mesh.queue_free()
			_paste_mesh = null
	elif slot_name == "GPU_0" or slot_name == "GPU_1":
		if not installed_parts.has("GPU_0") and not installed_parts.has("GPU_1"):
			_clear_internal_cable("gpu_8")

	var item := HardwareItem.new()
	item.part_id = part_id
	item.start_frozen_on_table = true
	var spawn_offset := global_transform.basis.x * -0.36 + global_transform.basis.z * 0.16 + Vector3(0.0, 0.08, 0.0)
	if get_parent() != null:
		get_parent().add_child(item)
		item.global_position = global_position + spawn_offset

	GameEvents.rig_updated.emit(rig_id, get_stats())
	return {"ok": true, "message": "Removed %s" % str(entry.get("spec", {}).get("name", part_id)), "item": item}

func disconnect_internal_cable(cable_key: String) -> void:
	_clear_internal_cable(cable_key)
	if is_powered:
		force_shutdown("Internal cable disconnected")
	GameEvents.rig_updated.emit(rig_id, get_stats())

func get_stats() -> Dictionary:
	var total_watts: float = 0.0
	var heat_w: float = 0.0
	var compute_tf: float = 0.0
	var ram_gb: int = 0
	var psu_capacity_w: float = 0.0
	var cooling_power: float = 0.0

	if not installed_parts.has("CASE"):
		var base_case := PartCatalog.get_part("case_stanza_scrap")
		cooling_power += float(base_case.get("cooling_power", 5.0))

	for slot_name in installed_parts.keys():
		var spec: Dictionary = installed_parts[slot_name]["spec"]
		total_watts += float(spec.get("watts", 0.0))
		heat_w += float(spec.get("heat_w", 0.0))
		compute_tf += float(spec.get("compute_tf", 0.0))
		ram_gb += int(spec.get("ram_gb", 0))
		psu_capacity_w += float(spec.get("psu_capacity_w", 0.0))
		cooling_power += float(spec.get("cooling_power", 0.0))

	if not side_panel_open:
		cooling_power *= 1.15
	if installed_parts.has("CPU_COOLER") and not has_thermal_paste:
		heat_w *= 2.4

	var net_ok: bool = is_network_connected()
	return {
		"total_watts": total_watts,
		"heat_w": heat_w,
		"compute_tf": compute_tf,
		"effective_tf": compute_tf if net_ok else 0.0,
		"ram_gb": ram_gb,
		"psu_capacity_w": psu_capacity_w,
		"cooling_power": cooling_power,
		"has_mobo": installed_parts.has("MOTHERBOARD"),
		"has_cpu": installed_parts.has("CPU"),
		"has_cooler": installed_parts.has("CPU_COOLER"),
		"has_thermal_paste": has_thermal_paste,
		"side_panel_open": side_panel_open,
		"has_ram": installed_parts.has("RAM_0") or installed_parts.has("RAM_1"),
		"has_storage": installed_parts.has("STORAGE"),
		"has_gpu": installed_parts.has("GPU_0") or installed_parts.has("GPU_1"),
		"has_psu": installed_parts.has("PSU"),
		"has_power": is_power_energized(),
		"has_network": net_ok
	}

func diagnose_boot() -> Array[String]:
	var errors: Array[String] = []
	var stats: Dictionary = get_stats()

	if GameState.breaker_tripped:
		errors.append("No wall power: Flip the Circuit Breaker on the wall")
	elif not is_power_energized():
		if power_port != null and power_port.is_occupied():
			errors.append("Unpowered strip: Connect your Power Strip to a Wall Outlet")
		else:
			errors.append("Loose cord: Connect Power Cable from PC PSU to Wall Outlet or Power Strip")

	if not stats["has_mobo"]:
		errors.append("Missing Motherboard")
	if not stats["has_cpu"]:
		errors.append("Missing CPU")
	if not stats["has_cooler"]:
		errors.append("Missing CPU Cooler")
	if not stats["has_ram"]:
		errors.append("Missing RAM")
	if not stats["has_storage"]:
		errors.append("Missing Storage (SSD)")
	if not stats["has_gpu"]:
		errors.append("Missing GPU")
	if not stats["has_psu"]:
		errors.append("Missing PSU")
	if not bool(internal_cables.get("atx_24", false)):
		errors.append("Internal 24-pin ATX cable not connected")
	if not bool(internal_cables.get("cpu_8", false)):
		errors.append("Internal 8-pin CPU cable not connected")
	if not bool(internal_cables.get("gpu_8", false)):
		errors.append("Internal 8-pin PCIe GPU cable not connected")
	if stats["has_psu"] and float(stats["total_watts"]) > float(stats["psu_capacity_w"]):
		errors.append("Power supply too small (Need %dW, PSU is %dW)" % [int(stats["total_watts"]), int(stats["psu_capacity_w"])])

	return errors

func toggle_power() -> Dictionary:
	if is_powered:
		is_powered = false
		_update_power_led()
		GameEvents.rig_updated.emit(rig_id, get_stats())
		return {"ok": true, "powered": false, "message": "PC powered off"}

	var errors: Array[String] = diagnose_boot()
	if errors.is_empty():
		is_powered = true
		_update_power_led()
		GameEvents.rig_updated.emit(rig_id, get_stats())
		if not has_thermal_paste:
			GameEvents.notification_pushed.emit(
				"WARNING: No Thermal Paste on CPU! Thermals spiking 2.4x — open Build Mode [F] to apply paste!",
				"warning"
			)
		if not is_network_connected():
			GameEvents.notification_pushed.emit(
				"PC booted, but NO NETWORK! Plug a Blue Network Cable from PC to Router to pool AI compute.",
				"warning"
			)
		else:
			GameEvents.notification_pushed.emit("PC booted & online! Open Desk Monitor [E] to train AI.", "success")
		return {"ok": true, "powered": true, "message": "PC powered on"}

	GameEvents.notification_pushed.emit(errors[0], "error")
	return {"ok": false, "powered": false, "message": errors[0]}

func force_shutdown(reason: String) -> void:
	if not is_powered:
		return
	is_powered = false
	_update_power_led()
	GameEvents.rig_updated.emit(rig_id, get_stats())
	if reason != "":
		GameEvents.notification_pushed.emit(reason, "error")

func get_interaction_prompt(held_item: HardwareItem, wiring_rig: Node) -> String:
	if held_item != null:
		var slot_type: int = int(held_item.spec.get("slot_type", -1))
		if slot_type == PartCatalog.SlotType.CABLE:
			var kind: String = str(held_item.spec.get("cable_kind", "power"))
			var open_p := get_best_open_port(kind)
			if open_p != null:
				return "[E] Connect %s Cable to %s" % [kind.capitalize(), open_p.port_label]
			return "PC %s port already occupied ([R] on port to unplug)" % kind.capitalize()
		var check: Dictionary = can_install(held_item)
		if check["ok"]:
			return "[E] Install %s (%s)" % [str(held_item.spec.get("name", held_item.part_id)), check["slot_name"]]
		return str(check["reason"])

	if wiring_rig == self:
		return "[E] Cancel wiring | Aim at Wall Outlet to plug in"
	if is_powered:
		return "[E] Power Off | [F] Build Mode | [G] Move PC"
	return "[E] Power On | [F] Build Mode | [G] Move PC"

func _rebuild_side_panel_picker() -> void:
	if _side_panel_picker != null and is_instance_valid(_side_panel_picker):
		_side_panel_picker.queue_free()
	_side_panel_picker = StaticBody3D.new()
	_side_panel_picker.name = "SidePanelPicker"
	_side_panel_picker.collision_layer = 8
	_side_panel_picker.collision_mask = 0
	_side_panel_picker.set_meta("build_target", "SIDE_PANEL")
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.03, 0.44, 0.42)
	col.shape = box
	col.position = Vector3(-0.115, 0.24, 0.0)
	col.disabled = side_panel_open
	_side_panel_picker.add_child(col)
	add_child(_side_panel_picker)

func _create_slot_picker(slot_name: String, marker: Marker3D, spec: Dictionary) -> void:
	if _slot_pickers.has(slot_name):
		var old := _slot_pickers[slot_name] as Node
		if is_instance_valid(old):
			old.queue_free()
	var picker := StaticBody3D.new()
	picker.name = "Picker_" + slot_name
	picker.collision_layer = 8
	picker.collision_mask = 0
	picker.set_meta("build_target", slot_name)
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	var st := int(spec.get("slot_type", -1))
	match st:
		PartCatalog.SlotType.MOTHERBOARD:
			box.size = Vector3(0.05, 0.28, 0.24)
		PartCatalog.SlotType.GPU:
			box.size = Vector3(0.14, 0.07, 0.26)
		PartCatalog.SlotType.CPU_COOLER:
			box.size = Vector3(0.12, 0.12, 0.12)
		PartCatalog.SlotType.CPU:
			box.size = Vector3(0.10, 0.08, 0.10)
		PartCatalog.SlotType.RAM:
			box.size = Vector3(0.05, 0.07, 0.15)
		PartCatalog.SlotType.PSU:
			box.size = Vector3(0.16, 0.10, 0.15)
		_:
			box.size = Vector3(0.11, 0.08, 0.12)
	col.shape = box
	picker.add_child(col)
	marker.add_child(picker)
	_slot_pickers[slot_name] = picker

func _build_internal_cable_plugs() -> void:
	var plug_defs := {
		"psu_out": [Vector3(0.02, 0.11, -0.05), "PSU Output Header"],
		"atx_24": [Vector3(0.07, 0.27, 0.05), "24-Pin ATX (Motherboard)"],
		"cpu_8": [Vector3(0.06, 0.38, -0.09), "8-Pin EPS (CPU Power)"],
		"gpu_8": [Vector3(-0.02, 0.24, 0.04), "8-Pin PCIe (GPU Power)"]
	}
	for k in plug_defs.keys():
		var body := StaticBody3D.new()
		body.name = "CablePlug_" + k
		body.collision_layer = 8
		body.collision_mask = 0
		body.position = plug_defs[k][0]
		body.set_meta("build_cable_plug", k)
		body.set_meta("build_plug_label", plug_defs[k][1])
		var col := CollisionShape3D.new()
		var sph := SphereShape3D.new()
		sph.radius = 0.036
		col.shape = sph
		body.add_child(col)

		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.018
		sm.height = 0.036
		mi.mesh = sm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.95, 0.65, 0.18)
		mat.emission_enabled = true
		mat.emission = Color(0.95, 0.65, 0.18)
		mat.emission_energy_multiplier = 1.6
		mi.material_override = mat
		body.add_child(mi)
		body.visible = false
		add_child(body)
		_cable_plug_nodes[k] = body

func set_build_pick_mode(tool_name: String) -> void:
	var show_plugs := (tool_name == "CABLES" and side_panel_open and installed_parts.has("PSU"))
	for k in _cable_plug_nodes.keys():
		var node := _cable_plug_nodes[k] as StaticBody3D
		if node == null:
			continue
		var vis := show_plugs
		if k == "atx_24" and not installed_parts.has("MOTHERBOARD"):
			vis = false
		elif k == "cpu_8" and not installed_parts.has("CPU"):
			vis = false
		elif k == "gpu_8" and not (installed_parts.has("GPU_0") or installed_parts.has("GPU_1")):
			vis = false
		node.visible = vis
		for c in node.get_children():
			if c is CollisionShape3D:
				(c as CollisionShape3D).disabled = not vis
			elif c is MeshInstance3D:
				var mat := (c as MeshInstance3D).material_override as StandardMaterial3D
				if mat != null:
					var connected := bool(internal_cables.get(k, false))
					var col := Color(0.25, 0.95, 0.45) if connected else Color(1.0, 0.72, 0.18)
					mat.albedo_color = col
					mat.emission = col

func set_slot_highlight(slot_name: String, color: Color) -> void:
	if _highlighted_target == slot_name:
		return
	clear_slot_highlights()
	_highlighted_target = slot_name
	var target_node: Node = null
	if slot_name == "SIDE_PANEL":
		target_node = _side_panel_node
	elif installed_parts.has(slot_name):
		target_node = installed_parts[slot_name].get("node") as Node
	if target_node != null:
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(color.r, color.g, color.b, 0.28)
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 1.2
		_set_overlay_recursive(target_node, mat)

func clear_slot_highlights() -> void:
	if _highlighted_target == "":
		return
	if _highlighted_target == "SIDE_PANEL" and _side_panel_node != null:
		_set_overlay_recursive(_side_panel_node, null)
	elif installed_parts.has(_highlighted_target):
		var n := installed_parts[_highlighted_target].get("node") as Node
		if n != null:
			_set_overlay_recursive(n, null)
	_highlighted_target = ""

func _set_overlay_recursive(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_overlay = mat
	for child in node.get_children():
		_set_overlay_recursive(child, mat)

func prepare_for_pickup() -> void:
	if is_powered:
		force_shutdown("PC powered off while moving")
	clear_install_preview()
	clear_slot_highlights()

	var parent_node := get_parent()
	for port in [power_port, network_port]:
		if port != null and port.is_occupied() and port.connected_cable is PowerCable3D:
			var cable := port.connected_cable as PowerCable3D
			var pid := cable.detach_and_get_part_id()
			if parent_node != null:
				var drop_item := HardwareItem.new()
				drop_item.part_id = pid
				drop_item.start_frozen_on_table = true
				parent_node.add_child(drop_item)
				drop_item.global_position = global_position + Vector3(0.0, 0.12, -0.25)

	if _main_col != null:
		_main_col.disabled = true
	visible = false

func finish_placement(new_pos: Vector3, new_yaw: float) -> void:
	global_position = new_pos
	rotation = Vector3(0.0, new_yaw, 0.0)
	visible = true
	if _main_col != null:
		_main_col.disabled = false
	on_cables_changed()
