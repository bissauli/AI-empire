class_name BuildCommands
extends RefCounted


class InstallPartCommand extends BuildCommand:
	var container: ContainerModel
	var slot_id: String
	var part_instance: ContainerModel

	func _init(p_container: ContainerModel, p_slot_id: String, p_part: ContainerModel) -> void:
		container = p_container
		slot_id = p_slot_id
		part_instance = p_part
		var pd := part_instance.get_part_data() if part_instance != null else null
		var pname := pd.display_name if pd != null else (part_instance.part_id if part_instance != null else "Part")
		label = "Install %s" % pname

	func execute() -> CompatibilityResult:
		if container == null or part_instance == null:
			return CompatibilityResult.fail("Invalid install command arguments.")
		var res := container.install_part(slot_id, part_instance)
		if res.ok and GameEvents != null:
			GameEvents.slot_part_attached.emit(container.instance_id, slot_id, part_instance.part_id)
		return res

	func undo() -> bool:
		if container == null:
			return false
		var out := container.remove_part(slot_id)
		var res := out.get("result") as CompatibilityResult
		if res != null and res.ok:
			if GameEvents != null:
				GameEvents.slot_part_detached.emit(container.instance_id, slot_id, part_instance.part_id)
			return true
		return false


class RemovePartCommand extends BuildCommand:
	var container: ContainerModel
	var slot_id: String
	var removed_instance: ContainerModel = null

	func _init(p_container: ContainerModel, p_slot_id: String) -> void:
		container = p_container
		slot_id = p_slot_id
		var existing := container.get_installed_part(slot_id) if container != null else null
		var pd := existing.get_part_data() if existing != null else null
		var pname := pd.display_name if pd != null else slot_id
		label = "Remove %s" % pname

	func execute() -> CompatibilityResult:
		if container == null:
			return CompatibilityResult.fail("No target container.")
		var out := container.remove_part(slot_id)
		var res := out.get("result") as CompatibilityResult
		if res != null and res.ok:
			removed_instance = out.get("removed") as ContainerModel
			if GameEvents != null and removed_instance != null:
				GameEvents.slot_part_detached.emit(container.instance_id, slot_id, removed_instance.part_id)
		return res if res != null else CompatibilityResult.fail("Remove failed.")

	func undo() -> bool:
		if container == null or removed_instance == null:
			return false
		var res := container.install_part(slot_id, removed_instance)
		if res.ok and GameEvents != null:
			GameEvents.slot_part_attached.emit(container.instance_id, slot_id, removed_instance.part_id)
		return res.ok


class TogglePanelCommand extends BuildCommand:
	var container: ContainerModel
	var target_open: bool
	var _prev_open: bool = false

	func _init(p_container: ContainerModel, p_target_open: bool) -> void:
		container = p_container
		target_open = p_target_open
		label = "Open Access Panel" if target_open else "Close Access Panel"

	func execute() -> CompatibilityResult:
		if container == null:
			return CompatibilityResult.fail("No target container.")
		_prev_open = container.panel_open
		container.set_panel_open(target_open)
		return CompatibilityResult.success()

	func undo() -> bool:
		if container == null:
			return false
		container.set_panel_open(_prev_open)
		return true


class ConnectCableCommand extends BuildCommand:
	var root_model: ContainerModel
	var connection: CableConnectionData

	func _init(p_root: ContainerModel, p_connection: CableConnectionData) -> void:
		root_model = p_root
		connection = p_connection
		label = "Connect Cable"

	func execute() -> CompatibilityResult:
		if root_model == null or connection == null:
			return CompatibilityResult.fail("Invalid cable connection.")
		if not root_model.add_cable(connection):
			return CompatibilityResult.fail("Cable '%s' is already connected." % connection.cable_id)
		if GameEvents != null:
			GameEvents.cable_connected.emit(connection.cable_id, connection.from_connector_id, connection.to_connector_id)
		return CompatibilityResult.success()

	func undo() -> bool:
		if root_model == null or connection == null:
			return false
		var removed := root_model.remove_cable(connection.cable_id)
		if removed != null:
			if GameEvents != null:
				GameEvents.cable_disconnected.emit(removed.cable_id, removed.from_connector_id, removed.to_connector_id)
			return true
		return false


class DisconnectCableCommand extends BuildCommand:
	var root_model: ContainerModel
	var cable_id: String
	var _removed: CableConnectionData = null

	func _init(p_root: ContainerModel, p_cable_id: String) -> void:
		root_model = p_root
		cable_id = p_cable_id
		label = "Unplug Cable"

	func execute() -> CompatibilityResult:
		if root_model == null:
			return CompatibilityResult.fail("No root build model.")
		_removed = root_model.remove_cable(cable_id)
		if _removed == null:
			return CompatibilityResult.fail("Cable '%s' not found." % cable_id)
		if GameEvents != null:
			GameEvents.cable_disconnected.emit(_removed.cable_id, _removed.from_connector_id, _removed.to_connector_id)
		return CompatibilityResult.success()

	func undo() -> bool:
		if root_model == null or _removed == null:
			return false
		if root_model.add_cable(_removed):
			if GameEvents != null:
				GameEvents.cable_connected.emit(_removed.cable_id, _removed.from_connector_id, _removed.to_connector_id)
			return true
		return false


## Implements FS-4.6: moving a wired PC/rack preserves internal parts, realistically unplugs
## attached external cables, and restores both position and cables on Undo.
class MoveContainerCommand extends BuildCommand:
	var container: ContainerModel
	var cable_root: ContainerModel
	var graph: ConnectionGraph = null
	var new_position: Vector3
	var new_rotation_deg: Vector3
	var _prev_position: Vector3 = Vector3.ZERO
	var _prev_rotation_deg: Vector3 = Vector3.ZERO
	var _unplugged_cables: Array[CableConnectionData] = []
	var _unplugged_graph_edges: Array[ConnectionGraph.CableEdge] = []

	func _init(
		p_container: ContainerModel,
		p_new_pos: Vector3,
		p_new_rot_deg: Vector3,
		p_cable_root: ContainerModel = null,
		p_graph: ConnectionGraph = null
	) -> void:
		container = p_container
		cable_root = p_cable_root if p_cable_root != null else p_container
		graph = p_graph
		new_position = p_new_pos
		new_rotation_deg = p_new_rot_deg
		var pd := container.get_part_data() if container != null else null
		label = "Move %s" % (pd.display_name if pd != null else "Container")

	func _collect_subtree_ids(m: ContainerModel, out_ids: Dictionary) -> void:
		if m == null:
			return
		out_ids[m.instance_id] = true
		for child_v in m.installed_slots.values():
			var child := child_v as ContainerModel
			if child != null:
				_collect_subtree_ids(child, out_ids)

	func execute() -> CompatibilityResult:
		if container == null:
			return CompatibilityResult.fail("No container to move.")
		_prev_position = container.world_position
		_prev_rotation_deg = container.world_rotation_deg
		_unplugged_cables.clear()
		_unplugged_graph_edges.clear()

		if cable_root != null:
			var attached := cable_root.get_cables_for_container(container.instance_id)
			for c in attached:
				var removed := cable_root.remove_cable(c.cable_id)
				if removed != null:
					_unplugged_cables.append(removed)
					if GameEvents != null:
						GameEvents.cable_disconnected.emit(removed.cable_id, removed.from_connector_id, removed.to_connector_id)

		if graph != null:
			var subtree_ids := {}
			_collect_subtree_ids(container, subtree_ids)
			var to_disconnect: Array[String] = []
			for e in graph.edges:
				var from_in := subtree_ids.has(e.from_container_id)
				var to_in := subtree_ids.has(e.to_container_id)
				if (from_in and not to_in) or (to_in and not from_in) or e.connects_container(container.instance_id):
					to_disconnect.append(e.cable_id)
			for cid in to_disconnect:
				var rem_e := graph.disconnect_cable(cid)
				if rem_e != null:
					_unplugged_graph_edges.append(rem_e)
					if GameEvents != null:
						GameEvents.cable_disconnected.emit(rem_e.cable_id, rem_e.from_port_id, rem_e.to_port_id)

		container.world_position = new_position
		container.world_rotation_deg = new_rotation_deg
		if GameEvents != null:
			GameEvents.part_placed.emit(container.part_id, container.instance_id, new_position)
		return CompatibilityResult.success()

	func undo() -> bool:
		if container == null:
			return false
		container.world_position = _prev_position
		container.world_rotation_deg = _prev_rotation_deg
		if cable_root != null:
			for c in _unplugged_cables:
				if cable_root.add_cable(c) and GameEvents != null:
					GameEvents.cable_connected.emit(c.cable_id, c.from_connector_id, c.to_connector_id)
		_unplugged_cables.clear()
		if graph != null:
			for e in _unplugged_graph_edges:
				if graph.add_edge_unchecked(e) and GameEvents != null:
					GameEvents.cable_connected.emit(e.cable_id, e.from_port_id, e.to_port_id)
		_unplugged_graph_edges.clear()
		if GameEvents != null:
			GameEvents.part_placed.emit(container.part_id, container.instance_id, _prev_position)
		return true


class ConnectGraphCableCommand extends BuildCommand:
	var graph: ConnectionGraph
	var edge: ConnectionGraph.CableEdge
	var cable_data: CableData
	var distance_m: float

	func _init(
		p_graph: ConnectionGraph,
		p_edge: ConnectionGraph.CableEdge,
		p_cable_data: CableData,
		p_distance_m: float
	) -> void:
		graph = p_graph
		edge = p_edge
		cable_data = p_cable_data
		distance_m = p_distance_m
		label = "Connect %s" % (cable_data.display_name if cable_data != null else "Cable")

	func execute() -> CompatibilityResult:
		if graph == null or edge == null:
			return CompatibilityResult.fail("Missing connection graph or cable edge.")
		var res := graph.connect_cable(edge, cable_data, distance_m)
		if res.ok and GameEvents != null:
			GameEvents.cable_connected.emit(edge.cable_id, edge.from_port_id, edge.to_port_id)
		return res

	func undo() -> bool:
		if graph == null or edge == null:
			return false
		var removed := graph.disconnect_cable(edge.cable_id)
		if removed != null:
			if GameEvents != null:
				GameEvents.cable_disconnected.emit(removed.cable_id, removed.from_port_id, removed.to_port_id)
			return true
		return false


class DisconnectGraphCableCommand extends BuildCommand:
	var graph: ConnectionGraph
	var cable_id: String
	var _removed: ConnectionGraph.CableEdge = null

	func _init(p_graph: ConnectionGraph, p_cable_id: String) -> void:
		graph = p_graph
		cable_id = p_cable_id
		label = "Unplug Cable"

	func execute() -> CompatibilityResult:
		if graph == null:
			return CompatibilityResult.fail("Missing connection graph.")
		_removed = graph.disconnect_cable(cable_id)
		if _removed == null:
			return CompatibilityResult.fail("Cable '%s' not found." % cable_id)
		if GameEvents != null:
			GameEvents.cable_disconnected.emit(_removed.cable_id, _removed.from_port_id, _removed.to_port_id)
		return CompatibilityResult.success()

	func undo() -> bool:
		if graph == null or _removed == null:
			return false
		if graph.add_edge_unchecked(_removed):
			if GameEvents != null:
				GameEvents.cable_connected.emit(_removed.cable_id, _removed.from_port_id, _removed.to_port_id)
			return true
		return false


class UnplugContainerGraphCablesCommand extends BuildCommand:
	var graph: ConnectionGraph
	var container_id: String
	var _removed_edges: Array[ConnectionGraph.CableEdge] = []

	func _init(p_graph: ConnectionGraph, p_container_id: String) -> void:
		graph = p_graph
		container_id = p_container_id
		label = "Unplug Container Cables"

	func execute() -> CompatibilityResult:
		if graph == null:
			return CompatibilityResult.fail("Missing connection graph.")
		_removed_edges = graph.disconnect_all_for_container(container_id)
		if GameEvents != null:
			for e in _removed_edges:
				GameEvents.cable_disconnected.emit(e.cable_id, e.from_port_id, e.to_port_id)
		return CompatibilityResult.success()

	func undo() -> bool:
		if graph == null:
			return false
		for e in _removed_edges:
			if graph.add_edge_unchecked(e) and GameEvents != null:
				GameEvents.cable_connected.emit(e.cable_id, e.from_port_id, e.to_port_id)
		_removed_edges.clear()
		return true


class PlaceLooseActorCommand extends BuildCommand:
	var actor: VSPartActor
	var world_node: Node3D
	var held: HeldItemController
	var target_pos: Vector3
	var target_rot_deg: Vector3
	var _prev_pos: Vector3 = Vector3.ZERO
	var _prev_rot_deg: Vector3 = Vector3.ZERO

	func _init(p_held: HeldItemController, p_world: Node3D, p_actor: VSPartActor, p_pos: Vector3, p_rot: Vector3) -> void:
		held = p_held; world_node = p_world; actor = p_actor; target_pos = p_pos; target_rot_deg = p_rot
		var pd := actor.part_data if actor != null else null
		label = "Place %s" % (pd.display_name if pd != null else "Part")

	func execute() -> CompatibilityResult:
		if held == null or actor == null:
			return CompatibilityResult.fail("Missing actor to place.")
		_prev_pos = actor.model.world_position
		_prev_rot_deg = actor.model.world_rotation_deg
		held.place_actor_immediate(actor, world_node, target_pos, target_rot_deg)
		return CompatibilityResult.success()

	func undo() -> bool:
		if held == null or actor == null:
			return false
		held.place_actor_immediate(actor, world_node, _prev_pos, _prev_rot_deg)
		return true


class PlaceLooseCableCommand extends BuildCommand:
	var cable_actor: CLCableActor
	var _instance_id: String
	var world_node: Node3D
	var held: HeldItemController
	var target_pos: Vector3
	var target_rot_deg: Vector3
	var _prev_pos: Vector3 = Vector3.ZERO
	var _prev_rot_deg: Vector3 = Vector3.ZERO

	func _init(p_held: HeldItemController, p_world: Node3D, p_cable: CLCableActor, p_pos: Vector3, p_rot: Vector3) -> void:
		held = p_held; world_node = p_world; cable_actor = p_cable; target_pos = p_pos; target_rot_deg = p_rot
		if cable_actor != null:
			_instance_id = cable_actor.instance_id
			var origin := held.cable_origin if held != null and held.carried_cable == cable_actor else cable_actor.global_transform
			_prev_pos = origin.origin
			_prev_rot_deg = origin.basis.get_euler() * (180.0 / PI)
		var cd := cable_actor.cable_data if cable_actor != null else null
		label = "Place %s" % (cd.display_name if cd != null else "Cable")

	func execute() -> CompatibilityResult:
		if held == null or not _resolve_coil():
			return CompatibilityResult.fail("Missing cable to place.")
		held.place_cable_immediate(cable_actor, world_node, target_pos, target_rot_deg)
		return CompatibilityResult.success()

	func undo() -> bool:
		if held == null or not _resolve_coil():
			return false
		held.place_cable_immediate(cable_actor, world_node, _prev_pos, _prev_rot_deg)
		return true

	# Connecting consumes the coil node. Undoing it restores a new node with the same ID.
	func _resolve_coil() -> bool:
		if is_instance_valid(cable_actor) and not cable_actor.is_queued_for_deletion():
			return true
		if not is_instance_valid(world_node) or not world_node.is_inside_tree():
			return false
		for node in world_node.get_tree().get_nodes_in_group("cl_cable_actors"):
			if node is CLCableActor and not node.is_queued_for_deletion() and world_node.is_ancestor_of(node) and node.instance_id == _instance_id:
				cable_actor = node
				return true
		return false
