class_name ConnectionGraph
extends RefCounted

enum InsertionState {
	EMPTY,
	PARTIAL,
	SEATED,
	LOCKED
}

signal graph_changed()


class PortNode extends RefCounted:
	var node_key: String = ""
	var container_id: String = ""
	var port_id: String = ""
	var port_data: PortData = null
	var dust_cap_on: bool = false
	var insertion_state: InsertionState = InsertionState.EMPTY
	var link_state: String = "down" # "down", "up", "mismatch", "polarity_err", "overload"
	var negotiated_speed_gbps: float = 0.0
	var is_energized: bool = false


class CableEdge extends RefCounted:
	var cable_id: String = ""
	var cable_data_id: String = ""
	var from_container_id: String = ""
	var from_port_id: String = ""
	var to_container_id: String = ""
	var to_port_id: String = ""
	var flipped: bool = false
	var actual_length_m: float = 0.0
	var min_bend_violated: bool = false
	var label_text: String = ""
	var waypoints: Array[Vector3] = []

	static func create(
		p_cable_id: String,
		p_cable_data_id: String,
		p_from_c: String,
		p_from_p: String,
		p_to_c: String,
		p_to_p: String,
		p_flipped: bool = false,
		p_actual_len: float = 0.0
	) -> CableEdge:
		var e := CableEdge.new()
		e.cable_id = p_cable_id
		e.cable_data_id = p_cable_data_id
		e.from_container_id = p_from_c
		e.from_port_id = p_from_p
		e.to_container_id = p_to_c
		e.to_port_id = p_to_p
		e.flipped = p_flipped
		e.actual_length_m = p_actual_len
		return e

	func from_key() -> String:
		return ConnectionGraph.make_port_key(from_container_id, from_port_id)

	func to_key() -> String:
		return ConnectionGraph.make_port_key(to_container_id, to_port_id)

	func connects_port(container_id: String, port_id: String) -> bool:
		return (
			(from_container_id == container_id and from_port_id == port_id)
			or (to_container_id == container_id and to_port_id == port_id)
		)

	func connects_container(container_id: String) -> bool:
		return from_container_id == container_id or to_container_id == container_id

	func to_dict() -> Dictionary:
		var wp_arr: Array[Array] = []
		for wp in waypoints:
			wp_arr.append([wp.x, wp.y, wp.z])
		return {
			"cable_id": cable_id,
			"cable_data_id": cable_data_id,
			"from_container_id": from_container_id,
			"from_port_id": from_port_id,
			"to_container_id": to_container_id,
			"to_port_id": to_port_id,
			"flipped": flipped,
			"actual_length_m": actual_length_m,
			"min_bend_violated": min_bend_violated,
			"label_text": label_text,
			"waypoints": wp_arr
		}

	static func from_dict(d: Dictionary) -> CableEdge:
		var e := create(
			str(d.get("cable_id", "")),
			str(d.get("cable_data_id", "")),
			str(d.get("from_container_id", "")),
			str(d.get("from_port_id", "")),
			str(d.get("to_container_id", "")),
			str(d.get("to_port_id", "")),
			bool(d.get("flipped", false)),
			float(d.get("actual_length_m", 0.0))
		)
		e.min_bend_violated = bool(d.get("min_bend_violated", false))
		e.label_text = str(d.get("label_text", ""))
		var wps_raw: Variant = d.get("waypoints", [])
		if wps_raw is Array:
			for item in (wps_raw as Array):
				if item is Array and (item as Array).size() >= 3:
					var arr := item as Array
					e.waypoints.append(Vector3(float(arr[0]), float(arr[1]), float(arr[2])))
		return e

	func equals_data(other: CableEdge) -> bool:
		if other == null:
			return false
		if cable_id != other.cable_id or cable_data_id != other.cable_data_id:
			return false
		if from_container_id != other.from_container_id or from_port_id != other.from_port_id:
			return false
		if to_container_id != other.to_container_id or to_port_id != other.to_port_id:
			return false
		if flipped != other.flipped or not is_equal_approx(actual_length_m, other.actual_length_m):
			return false
		if min_bend_violated != other.min_bend_violated or label_text != other.label_text:
			return false
		if waypoints.size() != other.waypoints.size():
			return false
		for i in range(waypoints.size()):
			if not waypoints[i].is_equal_approx(other.waypoints[i]):
				return false
		return true


## "container_id:port_id" -> PortNode
var ports: Dictionary = {}
var edges: Array[CableEdge] = []


static func make_port_key(container_id: String, port_id: String) -> String:
	return "%s:%s" % [container_id, port_id]


func register_port(container_id: String, port_id: String, port_data: PortData) -> PortNode:
	var key := make_port_key(container_id, port_id)
	var node := PortNode.new()
	node.node_key = key
	node.container_id = container_id
	node.port_id = port_id
	node.port_data = port_data
	node.dust_cap_on = port_data.has_dust_cap if port_data != null else false
	node.is_energized = port_data.is_root_source if port_data != null else false
	ports[key] = node
	return node


func unregister_container_ports(container_id: String) -> void:
	for k in ports.keys().duplicate():
		var pn := ports[k] as PortNode
		if pn != null and pn.container_id == container_id:
			ports.erase(k)


func get_port(container_id: String, port_id: String) -> PortNode:
	return ports.get(make_port_key(container_id, port_id), null) as PortNode


func is_port_occupied(container_id: String, port_id: String) -> bool:
	for e in edges:
		if e.connects_port(container_id, port_id):
			return true
	return false


func get_edge_by_id(cable_id: String) -> CableEdge:
	for e in edges:
		if e.cable_id == cable_id:
			return e
	return null


func get_edges_for_container(container_id: String) -> Array[CableEdge]:
	var out: Array[CableEdge] = []
	for e in edges:
		if e.connects_container(container_id):
			out.append(e)
	return out


func validate_connection(
	cable: CableData,
	from_container: String,
	from_port: String,
	to_container: String,
	to_port: String,
	distance_m: float
) -> Dictionary:
	if cable == null:
		return {"result": CompatibilityResult.fail("Missing cable definition."), "flipped": false}

	var pa := get_port(from_container, from_port)
	var pb := get_port(to_container, to_port)
	if pa == null or pa.port_data == null:
		return {"result": CompatibilityResult.fail("Unknown source port '%s'." % from_port), "flipped": false}
	if pb == null or pb.port_data == null:
		return {"result": CompatibilityResult.fail("Unknown target port '%s'." % to_port), "flipped": false}

	if pa.node_key == pb.node_key:
		return {"result": CompatibilityResult.fail("Cannot plug a cable into the same port."), "flipped": false}
	if not from_container.is_empty() and from_container == to_container:
		return {"result": CompatibilityResult.fail("Cannot connect a device directly to itself."), "flipped": false}
	if is_port_occupied(from_container, from_port):
		return {"result": CompatibilityResult.fail("%s is already occupied." % pa.port_data.display_name), "flipped": false}
	if is_port_occupied(to_container, to_port):
		return {"result": CompatibilityResult.fail("%s is already occupied." % pb.port_data.display_name), "flipped": false}

	if pa.port_data.role == PortData.Role.SINK and pb.port_data.role == PortData.Role.SINK:
		return {"result": CompatibilityResult.fail("Connect to a source or switch port, not another input."), "flipped": false}
	if pa.port_data.is_root_source and pb.port_data.is_root_source:
		return {"result": CompatibilityResult.fail("Cannot link two wall power outlets together."), "flipped": false}

	return cable.can_bridge_ports(pa.port_data, pb.port_data, distance_m)


func connect_cable(edge: CableEdge, cable: CableData, distance_m: float) -> CompatibilityResult:
	if edge == null or edge.cable_id.is_empty():
		return CompatibilityResult.fail("Invalid cable edge.")
	if get_edge_by_id(edge.cable_id) != null:
		return CompatibilityResult.fail("Cable '%s' is already connected." % edge.cable_id)

	var check := validate_connection(
		cable,
		edge.from_container_id, edge.from_port_id,
		edge.to_container_id, edge.to_port_id,
		distance_m
	)
	var res := check["result"] as CompatibilityResult
	if not res.ok:
		return res

	edge.flipped = bool(check["flipped"])
	edge.cable_data_id = cable.id
	edge.actual_length_m = cable.length_m
	edges.append(edge)

	var pa := get_port(edge.from_container_id, edge.from_port_id)
	var pb := get_port(edge.to_container_id, edge.to_port_id)
	if pa != null:
		pa.dust_cap_on = false
		pa.insertion_state = InsertionState.LOCKED
	if pb != null:
		pb.dust_cap_on = false
		pb.insertion_state = InsertionState.LOCKED

	recompute_states()
	graph_changed.emit()
	return res


func add_edge_unchecked(edge: CableEdge) -> bool:
	if edge == null or edge.cable_id.is_empty() or get_edge_by_id(edge.cable_id) != null:
		return false
	edges.append(edge)
	var pa := get_port(edge.from_container_id, edge.from_port_id)
	var pb := get_port(edge.to_container_id, edge.to_port_id)
	if pa != null:
		pa.dust_cap_on = false
		pa.insertion_state = InsertionState.LOCKED
	if pb != null:
		pb.dust_cap_on = false
		pb.insertion_state = InsertionState.LOCKED
	recompute_states()
	graph_changed.emit()
	return true


func disconnect_cable(cable_id: String) -> CableEdge:
	for i in range(edges.size()):
		if edges[i].cable_id == cable_id:
			var removed := edges[i]
			edges.remove_at(i)
			var pa := get_port(removed.from_container_id, removed.from_port_id)
			var pb := get_port(removed.to_container_id, removed.to_port_id)
			if pa != null:
				pa.insertion_state = InsertionState.EMPTY
			if pb != null:
				pb.insertion_state = InsertionState.EMPTY
			recompute_states()
			graph_changed.emit()
			return removed
	return null


func disconnect_all_for_container(container_id: String) -> Array[CableEdge]:
	var removed_list: Array[CableEdge] = []
	for e in get_edges_for_container(container_id):
		var rem := disconnect_cable(e.cable_id)
		if rem != null:
			removed_list.append(rem)
	return removed_list


func recompute_states() -> void:
	for pn_v in ports.values():
		var pn := pn_v as PortNode
		if pn == null or pn.port_data == null:
			continue
		pn.is_energized = pn.port_data.is_root_source
		pn.link_state = "down"
		pn.negotiated_speed_gbps = 0.0

	# Iterative power propagation across power edges + internal container PDU/PSU buses
	var changed := true
	var guard := 0
	while changed and guard < 16:
		changed = false
		guard += 1
		for e in edges:
			var pa := get_port(e.from_container_id, e.from_port_id)
			var pb := get_port(e.to_container_id, e.to_port_id)
			if pa == null or pb == null or pa.port_data == null or pb.port_data == null:
				continue
			var is_pwr := (
				pa.port_data.family == PortData.Family.POWER_AC
				or pa.port_data.family == PortData.Family.POWER_DC_INTERNAL
			)
			if not is_pwr:
				continue
			if pa.is_energized and not pb.is_energized:
				pb.is_energized = true
				changed = true
			elif pb.is_energized and not pa.is_energized:
				pa.is_energized = true
				changed = true

		# Container pass-through (e.g. energized AC/DC SINK feeds SOURCE outlets on the same rack PDU)
		var energized_containers := {}
		for pn_v in ports.values():
			var pn := pn_v as PortNode
			if pn != null and pn.is_energized and pn.port_data != null:
				if pn.port_data.role == PortData.Role.SINK or pn.port_data.role == PortData.Role.BIDIRECTIONAL:
					energized_containers[pn.container_id] = true
		for pn_v in ports.values():
			var pn := pn_v as PortNode
			if pn != null and not pn.is_energized and energized_containers.has(pn.container_id):
				if pn.port_data != null and pn.port_data.role == PortData.Role.SOURCE:
					pn.is_energized = true
					changed = true

	# Network / Storage / Video link negotiation
	for e in edges:
		var pa := get_port(e.from_container_id, e.from_port_id)
		var pb := get_port(e.to_container_id, e.to_port_id)
		if pa == null or pb == null or pa.port_data == null or pb.port_data == null:
			continue
		var fam := pa.port_data.family
		if fam == PortData.Family.POWER_AC or fam == PortData.Family.POWER_DC_INTERNAL:
			var pwr_state := "up" if (pa.is_energized and pb.is_energized) else "down"
			pa.link_state = pwr_state
			pb.link_state = pwr_state
			continue

		var cdata := PartRegistry.get_cable_data(e.cable_data_id) if PartRegistry != null else null
		if fam == PortData.Family.NETWORK_FIBER and cdata != null and not cdata.fiber_polarity.is_empty():
			var req_a := pa.port_data.accepts_fiber_polarity
			var req_b := pb.port_data.accepts_fiber_polarity
			if (not req_a.is_empty() and req_a != cdata.fiber_polarity) or (not req_b.is_empty() and req_b != cdata.fiber_polarity):
				pa.link_state = "polarity_err"
				pb.link_state = "polarity_err"
				continue

		var spd := minf(pa.port_data.max_speed_gbps, pb.port_data.max_speed_gbps)
		if cdata != null and cdata.max_speed_gbps > 0.0:
			spd = minf(spd, cdata.max_speed_gbps)
		pa.negotiated_speed_gbps = spd
		pb.negotiated_speed_gbps = spd
		pa.link_state = "up"
		pb.link_state = "up"


func to_dict() -> Dictionary:
	var edges_arr: Array[Dictionary] = []
	for e in edges:
		edges_arr.append(e.to_dict())
	return {
		"edges": edges_arr
	}


func from_dict(d: Dictionary) -> void:
	edges.clear()
	for pn_v in ports.values():
		var pn := pn_v as PortNode
		if pn != null:
			pn.insertion_state = InsertionState.EMPTY
	var arr: Variant = d.get("edges", [])
	if arr is Array:
		for item in (arr as Array):
			if item is Dictionary:
				var edge := CableEdge.from_dict(item as Dictionary)
				if not edge.cable_id.is_empty():
					edges.append(edge)
					var pa := get_port(edge.from_container_id, edge.from_port_id)
					var pb := get_port(edge.to_container_id, edge.to_port_id)
					if pa != null:
						pa.dust_cap_on = false
						pa.insertion_state = InsertionState.LOCKED
					if pb != null:
						pb.dust_cap_on = false
						pb.insertion_state = InsertionState.LOCKED
	recompute_states()
	graph_changed.emit()


func equals_edges(other: ConnectionGraph) -> bool:
	if other == null or edges.size() != other.edges.size():
		return false
	for i in range(edges.size()):
		if not edges[i].equals_data(other.edges[i]):
			return false
	return true
