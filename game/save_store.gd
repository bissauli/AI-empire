class_name SaveStore
extends RefCounted
## JSON save written to a temp file first, so a failed write never loses the old one.


static func write(path: String, sim: GameSim, sensitivity: float) -> bool:
	var data := sim.to_dict()
	data["sensitivity"] = sensitivity
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(data))
	var ok := file.get_error() == OK
	file.close()
	return ok and DirAccess.rename_absolute(path + ".tmp", path) == OK


## Returns the parsed dictionary, or null when there is no readable save.
static func read(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not json.data is Dictionary:
		return null
	return json.data
