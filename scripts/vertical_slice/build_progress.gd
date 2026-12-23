extends RefCounted


static func evaluate(root: ContainerModel, server: ContainerModel, graph: ConnectionGraph, restored: bool) -> Array[bool]:
	var mounted := root != null and server != null and root.is_rack() and server in root.installed_slots.values()
	var gpu := server != null and _has_boot_gpu(server)
	var wired := mounted and is_energized(root, graph) and _supplies(root, server, graph)
	var powered := server != null and server.is_powered
	return [mounted, gpu, wired, powered, restored]


static func _has_boot_gpu(server: ContainerModel) -> bool:
	var chassis := server.get_part_data()
	if chassis == null:
		return false
	for slot in chassis.provided_slots:
		if slot == null or not slot.required_for_boot:
			continue
		var part := server.get_installed_part(slot.slot_id)
		if part != null:
			var data := part.get_part_data()
			if data != null and data.category == PartData.Category.GPU:
				return true
	return false


static func is_energized(model: ContainerModel, graph: ConnectionGraph) -> bool:
	if model == null or graph == null:
		return false
	for value in graph.ports.values():
		var port := value as ConnectionGraph.PortNode
		if port != null and port.container_id == model.instance_id and _live_power(port, PortData.Role.SINK):
			return true
	return false


static func _live_power(port: ConnectionGraph.PortNode, role: PortData.Role) -> bool:
	if port == null or not port.is_energized or port.port_data == null:
		return false
	var data := port.port_data
	return data.role == role and data.family in [PortData.Family.POWER_AC, PortData.Family.POWER_DC_INTERNAL]


static func _supplies(rack: ContainerModel, server: ContainerModel, graph: ConnectionGraph) -> bool:
	# A server powered directly from the wall does not satisfy the rack wiring objective.
	for edge in graph.edges:
		if not edge.connects_container(rack.instance_id) or not edge.connects_container(server.instance_id):
			continue
		var rack_first := edge.from_container_id == rack.instance_id
		var outlet := graph.get_port(rack.instance_id, edge.from_port_id if rack_first else edge.to_port_id)
		var inlet := graph.get_port(server.instance_id, edge.to_port_id if rack_first else edge.from_port_id)
		if _live_power(outlet, PortData.Role.SOURCE) and _live_power(inlet, PortData.Role.SINK):
			return true
	return false
