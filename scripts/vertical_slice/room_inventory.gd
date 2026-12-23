extends RefCounted

# Each room owns a separate inventory. Actor IDs survive reparenting during grabs.
var _actors: Dictionary[String, VSPartActor] = {}


func register(actor: VSPartActor) -> bool:
	if not is_instance_valid(actor) or actor.is_queued_for_deletion() or actor.model == null:
		return false
	var id := actor.model.instance_id
	if id.is_empty():
		return false
	var existing := find(id)
	if existing != null:
		return existing == actor
	_actors[id] = actor
	return true


func find(id: String) -> VSPartActor:
	var stored: Variant = _actors.get(id)
	if is_instance_valid(stored):
		var actor := stored as VSPartActor
		if not actor.is_queued_for_deletion() and actor.model != null and actor.model.instance_id == id:
			return actor
	_actors.erase(id)
	return null


func all() -> Array[VSPartActor]:
	var result: Array[VSPartActor] = []
	# Iterate a snapshot because find() prunes stale entries.
	for id in _actors.keys():
		var actor := find(id)
		if actor != null:
			result.append(actor)
	return result


func models() -> Array[ContainerModel]:
	var result: Array[ContainerModel] = []
	for actor in all():
		result.append(actor.model)
	return result


func bench(active: VSPartActor, carried: VSPartActor) -> Array[VSPartActor]:
	var result: Array[VSPartActor] = []
	if is_instance_valid(carried) and not carried.is_queued_for_deletion():
		if carried.part_data != null and not carried.part_data.is_cable():
			result.append(carried)
	for actor in all():
		if actor == active or actor == carried or not actor.is_loose:
			continue
		var part := actor.part_data
		if part != null and not part.is_rack() and not part.is_cable():
			result.append(actor)
	return result


func clear() -> void:
	_actors.clear()


static func coils(world: Node3D, carried: CLCableActor) -> Array[CLCableActor]:
	var result: Array[CLCableActor] = []
	if not is_instance_valid(world) or world.is_queued_for_deletion() or not world.is_inside_tree():
		return result
	for node in world.get_tree().get_nodes_in_group("cl_cable_actors"):
		if not is_instance_valid(node) or node.is_queued_for_deletion() or not world.is_ancestor_of(node):
			continue
		var coil := node as CLCableActor
		if coil != null and coil != carried and coil.is_loose:
			result.append(coil)
	return result
