class_name PartRegistryNode
extends Node

const DEFAULT_PARTS_DIR: String = "res://resources/parts"
const DEFAULT_CABLES_DIR: String = "res://resources/cables_v2"

signal registry_reloaded(part_count: int)

var _parts: Dictionary = {} # String (id) -> PartData
var _ports_by_id: Dictionary = {} # String (id) -> PortData
var _connectors_by_id: Dictionary = {} # String (id) -> ConnectorData
var _cables_by_id: Dictionary = {} # String (id) -> CableData


func _ready() -> void:
	reload_from_directory(DEFAULT_PARTS_DIR)


func reload_from_directory(dir_path: String = DEFAULT_PARTS_DIR) -> int:
	_parts.clear()
	_scan_recursive(dir_path)
	reload_cable_catalog(DEFAULT_CABLES_DIR)
	registry_reloaded.emit(_parts.size())
	return _parts.size()


func reload_cable_catalog(dir_path: String = DEFAULT_CABLES_DIR) -> void:
	_ports_by_id.clear()
	_connectors_by_id.clear()
	_cables_by_id.clear()
	_scan_cable_recursive(dir_path)


func _scan_cable_recursive(dir_path: String) -> void:
	var entries: PackedStringArray = ResourceLoader.list_directory(dir_path)
	if entries.is_empty():
		var dir := DirAccess.open(dir_path)
		if dir == null:
			return
		dir.list_dir_begin()
		var fname := dir.get_next()
		while fname != "":
			if not fname.begins_with("."):
				if dir.current_is_dir():
					_scan_cable_recursive(dir_path.path_join(fname))
				else:
					_try_load_cable_asset(dir_path.path_join(fname))
			fname = dir.get_next()
		dir.list_dir_end()
		return

	for entry in entries:
		if entry.begins_with("."):
			continue
		if entry.ends_with("/"):
			_scan_cable_recursive(dir_path.path_join(entry.trim_suffix("/")))
		else:
			_try_load_cable_asset(dir_path.path_join(entry))


func _try_load_cable_asset(file_path: String) -> void:
	var clean_path: String = file_path.trim_suffix(".remap")
	if not (clean_path.ends_with(".tres") or clean_path.ends_with(".res")):
		return
	if not ResourceLoader.exists(clean_path):
		return
	var res := ResourceLoader.load(clean_path)
	if res is PortData:
		var pd := res as PortData
		if not pd.id.is_empty():
			_ports_by_id[pd.id] = pd
	elif res is ConnectorData:
		var cd := res as ConnectorData
		if not cd.id.is_empty():
			_connectors_by_id[cd.id] = cd
	elif res is CableData:
		var cab := res as CableData
		if not cab.id.is_empty():
			_cables_by_id[cab.id] = cab


func _scan_recursive(dir_path: String) -> void:
	var entries: PackedStringArray = ResourceLoader.list_directory(dir_path)
	if entries.is_empty():
		var dir := DirAccess.open(dir_path)
		if dir == null:
			return
		dir.list_dir_begin()
		var fname := dir.get_next()
		while fname != "":
			if not fname.begins_with("."):
				if dir.current_is_dir():
					_scan_recursive(dir_path.path_join(fname))
				else:
					_try_load_part_file(dir_path.path_join(fname))
			fname = dir.get_next()
		dir.list_dir_end()
		return

	for entry in entries:
		if entry.begins_with("."):
			continue
		if entry.ends_with("/"):
			_scan_recursive(dir_path.path_join(entry.trim_suffix("/")))
		else:
			_try_load_part_file(dir_path.path_join(entry))


func _try_load_part_file(file_path: String) -> void:
	var clean_path: String = file_path.trim_suffix(".remap")
	if not (clean_path.ends_with(".tres") or clean_path.ends_with(".res")):
		return
	if not ResourceLoader.exists(clean_path):
		return
	var res := ResourceLoader.load(clean_path)
	if res is PartData:
		register_part(res as PartData)


func register_part(part: PartData) -> bool:
	if part == null or part.id.is_empty():
		push_warning("PartRegistry: Refused to register null PartData or empty id.")
		return false
	if _parts.has(part.id):
		push_warning("PartRegistry: Overwriting duplicate part id '%s'." % part.id)
	_parts[part.id] = part
	return true


func unregister_part(part_id: String) -> bool:
	return _parts.erase(part_id)


func has_part(part_id: String) -> bool:
	return _parts.has(part_id)


func get_part(part_id: String) -> PartData:
	return _parts.get(part_id, null) as PartData


func get_all_parts() -> Array[PartData]:
	var result: Array[PartData] = []
	for p in _parts.values():
		if p is PartData:
			result.append(p as PartData)
	result.sort_custom(func(a: PartData, b: PartData) -> bool:
		if a.category == b.category:
			return a.id < b.id
		return a.category < b.category
	)
	return result


func get_parts_by_category(cat: PartData.Category) -> Array[PartData]:
	var result: Array[PartData] = []
	for p in _parts.values():
		if p is PartData and (p as PartData).category == cat:
			result.append(p as PartData)
	result.sort_custom(func(a: PartData, b: PartData) -> bool: return a.id < b.id)
	return result


func get_parts_with_tag(tag: String) -> Array[PartData]:
	var result: Array[PartData] = []
	for p in _parts.values():
		if p is PartData and (p as PartData).has_tag(tag):
			result.append(p as PartData)
	result.sort_custom(func(a: PartData, b: PartData) -> bool: return a.id < b.id)
	return result


func count() -> int:
	return _parts.size()


func get_port_data(port_id: String) -> PortData:
	return _ports_by_id.get(port_id, null) as PortData


func get_connector_data(connector_id: String) -> ConnectorData:
	return _connectors_by_id.get(connector_id, null) as ConnectorData


func get_cable_data(cable_id: String) -> CableData:
	return _cables_by_id.get(cable_id, null) as CableData


func get_all_ports() -> Array[PortData]:
	var result: Array[PortData] = []
	for p in _ports_by_id.values():
		if p is PortData:
			result.append(p as PortData)
	result.sort_custom(func(a: PortData, b: PortData) -> bool: return a.id < b.id)
	return result


func get_all_connectors() -> Array[ConnectorData]:
	var result: Array[ConnectorData] = []
	for c in _connectors_by_id.values():
		if c is ConnectorData:
			result.append(c as ConnectorData)
	result.sort_custom(func(a: ConnectorData, b: ConnectorData) -> bool: return a.id < b.id)
	return result


func get_all_cables() -> Array[CableData]:
	var result: Array[CableData] = []
	for c in _cables_by_id.values():
		if c is CableData:
			result.append(c as CableData)
	result.sort_custom(func(a: CableData, b: CableData) -> bool:
		if a.family == b.family:
			return a.length_m < b.length_m if a.id == b.id else a.id < b.id
		return a.family < b.family
	)
	return result


func get_cables_by_family(fam: PortData.Family) -> Array[CableData]:
	var result: Array[CableData] = []
	for c in _cables_by_id.values():
		if c is CableData and (c as CableData).family == fam:
			result.append(c as CableData)
	result.sort_custom(func(a: CableData, b: CableData) -> bool: return a.id < b.id)
	return result
