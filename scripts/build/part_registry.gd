class_name PartRegistryNode
extends Node

const DEFAULT_PARTS_DIR: String = "res://resources/parts"

signal registry_reloaded(part_count: int)

var _parts: Dictionary = {} # String (id) -> PartData


func _ready() -> void:
	reload_from_directory(DEFAULT_PARTS_DIR)


func reload_from_directory(dir_path: String = DEFAULT_PARTS_DIR) -> int:
	_parts.clear()
	_scan_recursive(dir_path)
	registry_reloaded.emit(_parts.size())
	return _parts.size()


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
