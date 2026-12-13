class_name ContainerModel
extends RefCounted

signal model_changed(container: ContainerModel)

static var _next_uid: int = 1

var instance_id: String = ""
var part_id: String = ""
var world_position: Vector3 = Vector3.ZERO
var world_rotation_deg: Vector3 = Vector3.ZERO
var panel_open: bool = false
var is_powered: bool = false

## slot_id (String) -> ContainerModel
var installed_slots: Dictionary = {}
## 1-based rack unit (int) -> anchor slot_id (String, e.g. "u_1")
var rack_unit_map: Dictionary = {}
## Cable connections stored on this build root
var cables: Array[CableConnectionData] = []


static func create(p_part_id: String, p_instance_id: String = "") -> ContainerModel:
	var m := ContainerModel.new()
	m.part_id = p_part_id
	if p_instance_id.is_empty():
		m.instance_id = "%s_%d" % [p_part_id, _next_uid]
		_next_uid += 1
	else:
		m.instance_id = p_instance_id
	return m


static func make_rack_slot_id(start_u: int) -> String:
	return "u_%d" % start_u


static func parse_rack_u(slot_id: String) -> int:
	if slot_id.begins_with("u_"):
		var suffix := slot_id.substr(2)
		if suffix.is_valid_int():
			return int(suffix)
	return 0


func get_part_data() -> PartData:
	return PartRegistry.get_part(part_id)


func is_rack() -> bool:
	var pd := get_part_data()
	return pd != null and pd.is_rack()


func get_rack_unit_capacity() -> int:
	var pd := get_part_data()
	return pd.rack_unit_capacity if pd != null else 0


func has_access_panel() -> bool:
	var pd := get_part_data()
	return pd != null and pd.has_access_panel


func get_slot_def(slot_id: String) -> SlotDef:
	var pd := get_part_data()
	if pd == null:
		return null
	var explicit := pd.get_slot_def(slot_id)
	if explicit != null:
		return explicit
	if pd.is_rack():
		var u_idx := parse_rack_u(slot_id)
		if u_idx >= 1 and u_idx <= pd.rack_unit_capacity:
			var sd := SlotDef.new()
			sd.slot_id = slot_id
			sd.display_name = "Rack Bay U%d" % u_idx
			sd.accepted_tags = pd.rack_accepted_tags.duplicate()
			sd.size_u = pd.rack_unit_capacity - u_idx + 1
			sd.unit_index = u_idx
			sd.local_position = pd.rack_u1_offset + Vector3(0.0, float(u_idx - 1) * pd.rack_u_height_m, 0.0)
			sd.requires_panel_open = false
			sd.required_for_boot = false
			return sd
	return null


func get_all_slot_ids() -> Array[String]:
	var ids: Array[String] = []
	var pd := get_part_data()
	if pd == null:
		return ids
	for sd in pd.provided_slots:
		if sd != null and not sd.slot_id.is_empty():
			ids.append(sd.slot_id)
	if pd.is_rack():
		for u in range(1, pd.rack_unit_capacity + 1):
			ids.append(make_rack_slot_id(u))
	return ids


func is_slot_occupied(slot_id: String) -> bool:
	return installed_slots.has(slot_id)


func get_installed_part(slot_id: String) -> ContainerModel:
	return installed_slots.get(slot_id, null) as ContainerModel


func is_u_free(unit_u: int) -> bool:
	return not rack_unit_map.has(unit_u)


func get_occupant_at_u(unit_u: int) -> ContainerModel:
	if not rack_unit_map.has(unit_u):
		return null
	var anchor_slot: String = str(rack_unit_map[unit_u])
	return get_installed_part(anchor_slot)


func get_used_u_count() -> int:
	return rack_unit_map.size()


func get_free_u_count() -> int:
	return maxi(0, get_rack_unit_capacity() - rack_unit_map.size())


func install_part(slot_id: String, child: ContainerModel) -> CompatibilityResult:
	if child == null:
		return CompatibilityResult.fail("No part provided to install.")
	if find_instance(child.instance_id) != null or child.find_instance(instance_id) != null:
		return CompatibilityResult.fail(Loc.t("PART_ALREADY_INSTALLED"))
	var child_data := child.get_part_data()
	var check := CompatibilityEngine.can_install_in_slot(self, slot_id, child_data)
	if not check.ok:
		return check

	installed_slots[slot_id] = child
	if is_rack():
		var start_u := parse_rack_u(slot_id)
		if start_u >= 1 and child_data != null:
			var span := maxi(1, child_data.size_u)
			for u in range(start_u, start_u + span):
				rack_unit_map[u] = slot_id

	model_changed.emit(self)
	return check


func install_in_rack_u(start_u: int, child: ContainerModel) -> CompatibilityResult:
	return install_part(make_rack_slot_id(start_u), child)


func remove_part(slot_id: String) -> Dictionary:
	var check := CompatibilityEngine.can_remove_from_slot(self, slot_id)
	if not check.ok:
		return {"result": check, "removed": null}

	var removed: ContainerModel = installed_slots[slot_id] as ContainerModel
	installed_slots.erase(slot_id)

	if is_rack():
		var to_erase: Array[int] = []
		for u_key in rack_unit_map.keys():
			if str(rack_unit_map[u_key]) == slot_id:
				to_erase.append(int(u_key))
		for u_key in to_erase:
			rack_unit_map.erase(u_key)

	model_changed.emit(self)
	return {"result": check, "removed": removed}


func set_panel_open(open: bool) -> void:
	if panel_open == open:
		return
	panel_open = open
	model_changed.emit(self)


func set_powered(powered: bool) -> void:
	if is_powered == powered:
		return
	is_powered = powered
	model_changed.emit(self)


func add_cable(conn: CableConnectionData) -> bool:
	if conn == null or conn.cable_id.is_empty():
		return false
	for existing in cables:
		if existing.cable_id == conn.cable_id:
			return false
	cables.append(conn)
	model_changed.emit(self)
	return true


func remove_cable(cable_id: String) -> CableConnectionData:
	for i in range(cables.size()):
		if cables[i].cable_id == cable_id:
			var removed := cables[i]
			cables.remove_at(i)
			model_changed.emit(self)
			return removed
	return null


func is_connector_occupied(target_container_id: String, connector_id: String) -> bool:
	for c in cables:
		if c.connects_endpoint(target_container_id, connector_id):
			return true
	return false


func get_cables_for_container(target_container_id: String) -> Array[CableConnectionData]:
	var out: Array[CableConnectionData] = []
	for c in cables:
		if c.connects_container(target_container_id):
			out.append(c)
	return out


func find_instance(target_id: String) -> ContainerModel:
	if instance_id == target_id:
		return self
	for child in installed_slots.values():
		if child is ContainerModel:
			var found := (child as ContainerModel).find_instance(target_id)
			if found != null:
				return found
	return null


func rebuild_rack_unit_map() -> void:
	rack_unit_map.clear()
	if not is_rack():
		return
	for slot_id in installed_slots.keys():
		var start_u := parse_rack_u(str(slot_id))
		if start_u < 1:
			continue
		var child := installed_slots[slot_id] as ContainerModel
		var pd := child.get_part_data() if child != null else null
		var span := maxi(1, pd.size_u) if pd != null else 1
		for u in range(start_u, start_u + span):
			rack_unit_map[u] = str(slot_id)


func get_total_power_draw_w() -> float:
	var pd := get_part_data()
	var total: float = pd.power_draw_w if pd != null else 0.0
	for child in installed_slots.values():
		if child is ContainerModel:
			total += (child as ContainerModel).get_total_power_draw_w()
	return total


func get_total_power_capacity_w() -> float:
	var pd := get_part_data()
	var cap: float = pd.power_capacity_w if pd != null else 0.0
	if not is_rack():
		for child in installed_slots.values():
			if child is ContainerModel:
				var cpd := (child as ContainerModel).get_part_data()
				if cpd != null and not cpd.is_container:
					cap += cpd.power_capacity_w
	return cap


func get_total_heat_w() -> float:
	var pd := get_part_data()
	var total: float = pd.heat_w if pd != null else 0.0
	for child in installed_slots.values():
		if child is ContainerModel:
			total += (child as ContainerModel).get_total_heat_w()
	return total


func get_total_cooling_power() -> float:
	var pd := get_part_data()
	var total: float = pd.cooling_power if pd != null else 0.0
	for child in installed_slots.values():
		if child is ContainerModel:
			total += (child as ContainerModel).get_total_cooling_power()
	return total


func get_total_compute_tf() -> float:
	var pd := get_part_data()
	var total: float = pd.compute_tf if pd != null else 0.0
	for child in installed_slots.values():
		if child is ContainerModel:
			total += (child as ContainerModel).get_total_compute_tf()
	return total


func get_total_ram_gb() -> int:
	var pd := get_part_data()
	var total: int = pd.ram_gb if pd != null else 0
	for child in installed_slots.values():
		if child is ContainerModel:
			total += (child as ContainerModel).get_total_ram_gb()
	return total


func equals_data(other: ContainerModel) -> bool:
	if other == null:
		return false
	if instance_id != other.instance_id or part_id != other.part_id:
		return false
	if not world_position.is_equal_approx(other.world_position):
		return false
	if not world_rotation_deg.is_equal_approx(other.world_rotation_deg):
		return false
	if panel_open != other.panel_open or is_powered != other.is_powered:
		return false
	if installed_slots.size() != other.installed_slots.size():
		return false
	for k in installed_slots.keys():
		if not other.installed_slots.has(k):
			return false
		var a := installed_slots[k] as ContainerModel
		var b := other.installed_slots[k] as ContainerModel
		if a == null or not a.equals_data(b):
			return false
	if rack_unit_map.size() != other.rack_unit_map.size():
		return false
	for u_key in rack_unit_map.keys():
		if not other.rack_unit_map.has(u_key) or str(rack_unit_map[u_key]) != str(other.rack_unit_map[u_key]):
			return false
	if cables.size() != other.cables.size():
		return false
	for i in range(cables.size()):
		if not cables[i].equals_data(other.cables[i]):
			return false
	return true
