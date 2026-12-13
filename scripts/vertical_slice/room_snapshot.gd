extends RefCounted

# The rack remains the document root for existing BuildSerializer consumers.
const VERSION := 2
const BENCH := [
	["server_node_4u_gpu", "vs_server_1", Vector3(0.75, 0.80, -1.5)],
	["gpu_varro_apex40", "vs_gpu_1", Vector3(1.38, 0.83, -1.5)],
	["chassis_stanza_glass", "vs_ws_glass_1", Vector3(3.25, 0.80, -1.50)],
	["gpu_varro_titanx", "vs_gpu_titanx_1", Vector3(3.72, 0.83, -1.50)],
	["cooler_glacier_aio360", "vs_cooler_aio_1", Vector3(4.12, 0.87, -1.55)],
	["fan_breeze_halo120", "vs_fan_halo_1", Vector3(4.12, 0.82, -1.25)],
]
const COILS := [
	["cable_wall_nema_c13_2_0m", "vs_cable_1", Vector3(1.85, 0.80, -1.68)],
	["cable_iec_c13_c14_1_5m", "vs_cable_2", Vector3(1.85, 0.80, -1.32)]
]

var rack: ContainerModel
var roots: Array[ContainerModel] = []
var coils: Array[Dictionary] = []
var graph := ConnectionGraph.new()
var _ids: Dictionary = {}


static func _coil(id: String, instance: String, pos: Vector3, rot: Vector3) -> Dictionary:
	return {"type": id, "id": instance, "position": [pos.x, pos.y, pos.z], "rotation": [rot.x, rot.y, rot.z]}


static func capture(root: ContainerModel, connections: ConnectionGraph, actors: Dictionary, loose: Array[CLCableActor]) -> Dictionary:
	var data := BuildSerializer.serialize_build_state(root, connections)
	data["room_version"] = VERSION
	var bench: Array[Dictionary] = []
	for value in actors.values():
		var actor := value as VSPartActor
		if is_instance_valid(actor) and actor.model != root and actor.parent_actor == null:
			bench.append(BuildSerializer.serialize_container(actor.model))
	var inventory: Array[Dictionary] = []
	for cable in loose:
		inventory.append(_coil(cable.cable_data.id, cable.instance_id, cable.global_position, cable.global_rotation_degrees))
	data["bench"] = bench
	data["coils"] = inventory
	return data


# Validate the complete hierarchy against an isolated graph before touching live nodes.
func _register(model: ContainerModel) -> bool:
	var part := model.get_part_data()
	if part == null or _ids.has(model.instance_id) or model.instance_id == "wall_pillar":
		return false
	_ids[model.instance_id] = model.part_id
	for port in part.connectors:
		graph.register_port(model.instance_id, port.connector_id, port.get_effective_port_data())
	var probe := ContainerModel.create(model.part_id, model.instance_id)
	probe.panel_open = true
	for slot in model.installed_slots:
		var child := model.get_installed_part(slot)
		if not _register(child) or not probe.install_part(slot, child).ok:
			return false
	return true


static func _valid_tree(data: Variant) -> bool:
	if not data is Dictionary or not data.get("installed_slots") is Dictionary:
		return false
	if str(data.get("instance_id", "")).is_empty() or not PartRegistry.has_part(str(data.get("part_id", ""))):
		return false
	if not BuildSerializer.valid_vector(data.get("world_position")) or not BuildSerializer.valid_vector(data.get("world_rotation_deg")):
		return false
	for child in data.installed_slots.values():
		if not _valid_tree(child):
			return false
	return true


func decode(data: Dictionary, walls: Array[CLPortNode]) -> bool:
	if not _valid_tree(data) or data.get("schema_version") != BuildSerializer.SCHEMA_VERSION:
		return false
	rack = BuildSerializer.deserialize_container(data)
	if not rack.is_rack() or not _register(rack):
		return false
	for wall in walls:
		graph.register_port(wall.container_id, wall.port_id, wall.port_data)
	var legacy := not data.has("room_version")
	if legacy:
		if data.has("bench") or data.has("coils"):
			return false
		for item in BENCH:
			if not _ids.has(item[1]):
				var model := ContainerModel.create(item[0], item[1])
				model.world_position = item[2]
				roots.append(model)
	else:
		if data.room_version != VERSION or not data.get("bench") is Array or not data.get("coils") is Array:
			return false
		for entry in data.bench:
			if not _valid_tree(entry):
				return false
			roots.append(BuildSerializer.deserialize_container(entry))
	for model in roots:
		if not _register(model):
			return false
	for item in BENCH:
		if _ids.get(item[1]) != item[0]:
			return false
	if not data.get("connection_graph") is Dictionary or not BuildSerializer.restore_graph(data.connection_graph, graph):
		return false
	var connected: Array[String] = []
	for edge in graph.edges:
		if _ids.has(edge.cable_id): return false
		_ids[edge.cable_id] = edge.cable_data_id
		connected.append(edge.cable_data_id)
	if legacy:
		for item in COILS:
			if connected.has(item[0]):
				connected.erase(item[0])
			else:
				coils.append(_coil(item[0], item[1], item[2], Vector3.ZERO))
	else:
		for entry in data.coils:
			if not entry is Dictionary or not BuildSerializer.valid_vector(entry.get("position")) or not BuildSerializer.valid_vector(entry.get("rotation")):
				return false
			var id := str(entry.get("id", ""))
			if id.is_empty() or _ids.has(id) or PartRegistry.get_cable_data(str(entry.get("type", ""))) == null:
				return false
			_ids[id] = entry.type
			coils.append(entry)
	return true
