class_name BuildSerializer
extends RefCounted

const SCHEMA_VERSION: int = 1


static func serialize_container(model: ContainerModel) -> Dictionary:
	if model == null:
		return {}
	var slots_dict: Dictionary = {}
	var slot_keys: Array = model.installed_slots.keys()
	slot_keys.sort()
	for k in slot_keys:
		var child := model.installed_slots[k] as ContainerModel
		if child != null:
			slots_dict[str(k)] = serialize_container(child)

	var cables_arr: Array[Dictionary] = []
	for c in model.cables:
		if c != null:
			cables_arr.append(c.to_dict())

	return {
		"schema_version": SCHEMA_VERSION,
		"instance_id": model.instance_id,
		"part_id": model.part_id,
		"world_position": [model.world_position.x, model.world_position.y, model.world_position.z],
		"world_rotation_deg": [model.world_rotation_deg.x, model.world_rotation_deg.y, model.world_rotation_deg.z],
		"panel_open": model.panel_open,
		"is_powered": model.is_powered,
		"installed_slots": slots_dict,
		"cables": cables_arr
	}


static func deserialize_container(data: Dictionary) -> ContainerModel:
	if data.is_empty():
		return null
	var pid := str(data.get("part_id", ""))
	var iid := str(data.get("instance_id", ""))
	if pid.is_empty():
		return null

	var model := ContainerModel.create(pid, iid)
	model.world_position = _array_to_vec3(data.get("world_position", []))
	model.world_rotation_deg = _array_to_vec3(data.get("world_rotation_deg", []))
	model.panel_open = bool(data.get("panel_open", false))
	model.is_powered = bool(data.get("is_powered", false))

	var slots_raw: Variant = data.get("installed_slots", {})
	if slots_raw is Dictionary:
		for k in (slots_raw as Dictionary).keys():
			var child_raw: Variant = (slots_raw as Dictionary)[k]
			if child_raw is Dictionary:
				var child := deserialize_container(child_raw as Dictionary)
				if child != null:
					model.installed_slots[str(k)] = child

	model.rebuild_rack_unit_map()

	var cables_raw: Variant = data.get("cables", [])
	if cables_raw is Array:
		for item in (cables_raw as Array):
			if item is Dictionary:
				model.cables.append(CableConnectionData.from_dict(item as Dictionary))

	return model


static func to_json(model: ContainerModel, indent: String = "\t") -> String:
	return JSON.stringify(serialize_container(model), indent)


static func from_json(json_text: String) -> ContainerModel:
	var parsed: Variant = JSON.parse_string(json_text)
	if not (parsed is Dictionary):
		return null
	return deserialize_container(parsed as Dictionary)


# Publish only a verified sibling file. On Windows a rename over an existing
# file may delete the destination first, so keep a recoverable previous save.
static func save_snapshot(data: Dictionary, path: String) -> Error:
	if path.is_empty() or path.get_file().is_empty():
		return ERR_INVALID_PARAMETER
	var target := ProjectSettings.globalize_path(path)
	var temp := target + ".tmp"
	var previous := target + ".previous"
	var payload := JSON.stringify(data, "\t")
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(payload)
	file.flush()
	var err := file.get_error()
	file.close()
	if err != OK or FileAccess.get_file_as_string(temp) != payload:
		DirAccess.remove_absolute(temp)
		return ERR_FILE_CANT_WRITE

	if FileAccess.file_exists(target):
		err = DirAccess.rename_absolute(target, previous)
		if err != OK:
			DirAccess.remove_absolute(temp)
			return err
	err = DirAccess.rename_absolute(temp, target)
	if err != OK:
		if FileAccess.file_exists(previous):
			DirAccess.rename_absolute(previous, target)
		DirAccess.remove_absolute(temp)
		return err
	if FileAccess.file_exists(previous):
		DirAccess.remove_absolute(previous)
	return OK


static func _read_path(path: String) -> String:
	# Recover a save interrupted between the two renames.
	if not FileAccess.file_exists(path) and FileAccess.file_exists(path + ".previous"):
		return path + ".previous"
	return path


static func save_to_file(model: ContainerModel, path: String) -> Error:
	return save_snapshot(serialize_container(model), path)


static func load_from_file(path: String) -> ContainerModel:
	path = _read_path(path)
	if not FileAccess.file_exists(path):
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var text := f.get_as_text()
	f.close()
	return from_json(text)


static func _array_to_vec3(val: Variant) -> Vector3:
	if val is Array and (val as Array).size() >= 3:
		var a := val as Array
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return Vector3.ZERO


static func serialize_connection_graph(graph: ConnectionGraph) -> Dictionary:
	if graph == null:
		return {"schema_version": SCHEMA_VERSION, "edges": []}
	var d := graph.to_dict()
	d["schema_version"] = SCHEMA_VERSION
	return d


static func deserialize_connection_graph(data: Dictionary, target_graph: ConnectionGraph) -> void:
	if target_graph == null:
		return
	target_graph.from_dict(data)


static func save_graph_to_file(graph: ConnectionGraph, path: String) -> Error:
	return save_snapshot(serialize_connection_graph(graph), path)


static func valid_vector(value: Variant) -> bool:
	if not value is Array or value.size() != 3:
		return false
	for number in value:
		if not (number is float or number is int) or not is_finite(float(number)):
			return false
	return true


# Validate against the target port catalog without changing live ports on failure.
static func restore_graph(data: Dictionary, target: ConnectionGraph) -> bool:
	if target == null or data.get("schema_version", SCHEMA_VERSION) != SCHEMA_VERSION or not data.get("edges") is Array:
		return false
	var probe := ConnectionGraph.new()
	for value in target.ports.values():
		var port := value as ConnectionGraph.PortNode
		probe.register_port(port.container_id, port.port_id, port.port_data)
	for record in data.edges:
		if not record is Dictionary or not record.get("waypoints", []) is Array:
			return false
		for key in ["cable_id", "cable_data_id", "from_container_id", "from_port_id", "to_container_id", "to_port_id"]:
			if not record.get(key) is String or record[key].is_empty():
				return false
		var length: Variant = record.get("actual_length_m", 0)
		if not (length is int or length is float) or not is_finite(float(length)) or length < 0:
			return false
		for point in record.get("waypoints", []):
			if not valid_vector(point):
				return false
		var edge := ConnectionGraph.CableEdge.from_dict(record)
		var cable := PartRegistry.get_cable_data(edge.cable_data_id)
		# Actual distance depends on the spawned 3D anchors. Validate topology here.
		if cable == null or not probe.connect_cable(edge, cable, 0.0).ok:
			return false
	target.from_dict(probe.to_dict())
	return true


static func load_graph_from_file(path: String, target_graph: ConnectionGraph) -> bool:
	return restore_graph(load_build_dict_from_file(path), target_graph)


static func serialize_build_state(model: ContainerModel, graph: ConnectionGraph = null) -> Dictionary:
	var d := serialize_container(model)
	if graph != null:
		d["connection_graph"] = serialize_connection_graph(graph)
	return d


static func save_build_to_file(model: ContainerModel, graph: ConnectionGraph, path: String) -> Error:
	return save_snapshot(serialize_build_state(model, graph), path)


static func load_build_dict_from_file(path: String) -> Dictionary:
	path = _read_path(path)
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if not (parsed is Dictionary):
		return {}
	return parsed as Dictionary


static func load_build_from_file(path: String, target_graph: ConnectionGraph) -> ContainerModel:
	var d := load_build_dict_from_file(path)
	if d.is_empty():
		return null
	var model := deserialize_container(d)
	if target_graph != null and d.has("connection_graph") and d["connection_graph"] is Dictionary:
		deserialize_connection_graph(d["connection_graph"] as Dictionary, target_graph)
	return model
