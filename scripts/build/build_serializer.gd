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


static func save_to_file(model: ContainerModel, path: String) -> Error:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(to_json(model))
	f.close()
	return OK


static func load_from_file(path: String) -> ContainerModel:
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
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(serialize_connection_graph(graph), "\t"))
	f.close()
	return OK


static func load_graph_from_file(path: String, target_graph: ConnectionGraph) -> bool:
	if target_graph == null or not FileAccess.file_exists(path):
		return false
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if not (parsed is Dictionary):
		return false
	deserialize_connection_graph(parsed as Dictionary, target_graph)
	return true


static func serialize_build_state(model: ContainerModel, graph: ConnectionGraph = null) -> Dictionary:
	var d := serialize_container(model)
	if graph != null:
		d["connection_graph"] = serialize_connection_graph(graph)
	return d


static func save_build_to_file(model: ContainerModel, graph: ConnectionGraph, path: String) -> Error:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(serialize_build_state(model, graph), "\t"))
	f.close()
	return OK


static func load_build_dict_from_file(path: String) -> Dictionary:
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
