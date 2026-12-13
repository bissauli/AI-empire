class_name CableRoutingController
extends RefCounted

signal overstretch_unplugged(max_len_m: float)
signal cable_connected(port_a: CLPortNode, port_b: CLPortNode)
signal visuals_synced()

var world_node: Node3D = null
var graph: ConnectionGraph = null
var history: CommandHistory = null
var feel: FeelConfig = null
var spawn_dropped_coils: bool = true

var routing_start_port: CLPortNode = null
var routing_preview: CLCableVisual = null
var port_registry: Dictionary = {}         # "container_id:port_id" -> CLPortNode
var cable_visuals: Dictionary = {}         # cable_id -> CLCableVisual
var dropped_cable_actors: Dictionary = {}  # cable_id -> CLCableActor

const Planner = preload("res://scripts/interaction/cable_route_planner.gd")
var guides := PackedVector3Array()
var channel: VSPartActor = null
var cursor_point := Vector3.ZERO

var _next_cable_uid: int = 1


func configure(
	p_world: Node3D,
	p_graph: ConnectionGraph,
	p_history: CommandHistory,
	p_feel: FeelConfig,
	p_spawn_dropped_coils: bool = true
) -> void:
	world_node = p_world
	graph = p_graph
	history = p_history
	feel = p_feel
	spawn_dropped_coils = p_spawn_dropped_coils


func register_port(container_id: String, port_id: String, port: CLPortNode) -> void:
	if port == null:
		return
	if graph != null and port.graph != graph:
		port.bind_graph(graph)
	port_registry[ConnectionGraph.make_port_key(container_id, port_id)] = port


func refresh_ports_from_tree(tree: SceneTree) -> void:
	port_registry.clear()
	if tree == null:
		return
	for n in tree.get_nodes_in_group("cl_port_nodes"):
		if n is CLPortNode:
			var pn := n as CLPortNode
			register_port(pn.container_id, pn.port_id, pn)


func start_routing(start_port: CLPortNode, cable_actor: CLCableActor, ism: InteractionStateMachine) -> void:
	if start_port == null or cable_actor == null:
		return
	routing_start_port = start_port
	cable_actor.visible = false
	routing_preview = CLCableVisual.new()
	routing_preview.configure(cable_actor.cable_data, feel)
	if world_node != null:
		world_node.add_child(routing_preview)
	ism.transition_to(InteractionStateMachine.State.ROUTING_CABLE, {"start_port": start_port})


func cancel_routing(cable_actor: CLCableActor, hud: VSHUD) -> void:
	guides.clear()
	channel = null
	routing_start_port = null
	if routing_preview != null and is_instance_valid(routing_preview):
		routing_preview.queue_free()
	routing_preview = null
	if cable_actor != null and is_instance_valid(cable_actor):
		cable_actor.visible = true
	if hud != null:
		hud.set_cable_meter(false)


func route_points(start: Vector3, end: Vector3) -> PackedVector3Array:
	if is_instance_valid(channel):
		return Planner.rack_points(channel, start, end, feel.rack_channel_clearance_m)
	return guides


func required_length(end: Vector3) -> float:
	var start := routing_start_port.get_plug_global_position()
	return Planner.length_m(start, end, route_points(start, end))


func edit_route(event: InputEvent, rack: VSPartActor) -> bool:
	if routing_start_port == null:
		return false
	if event.is_action_pressed(&"route_pin"):
		channel = null
		var last := routing_start_port.get_plug_global_position() if guides.is_empty() else guides[-1]
		if not last.is_equal_approx(cursor_point):
			guides.append(cursor_point)
	elif event.is_action_pressed(&"route_clear"):
		if channel != null:
			channel = null
		elif not guides.is_empty():
			guides.remove_at(guides.size() - 1)
	elif event.is_action_pressed(&"route_rack") and rack != null:
		channel = rack if channel == null else null
	else:
		return false
	return true


func update_preview_and_tension(
	cable_actor: CLCableActor,
	hovered_port: CLPortNode,
	hold_point: Marker3D,
	hud: VSHUD,
	ism: InteractionStateMachine
) -> bool:
	if routing_start_port == null or routing_preview == null or cable_actor == null or cable_actor.cable_data == null or hold_point == null:
		return false
	var start_pos := routing_start_port.get_plug_global_position()
	var hold_dist := start_pos.distance_to(hold_point.global_position)
	var end_pos := hovered_port.get_plug_global_position() if hovered_port != null else hold_point.global_position
	if ism.is_inspecting() and hovered_port == null:
		end_pos = cursor_point
	routing_preview.route_points = route_points(start_pos, end_pos)
	var dist := required_length(end_pos)
	var max_len := cable_actor.cable_data.length_m
	var margin := feel.cable_overstretch_unplug_margin_m if feel != null else 0.15

	if not ism.is_inspecting() and hold_dist > max_len + margin:
		cancel_routing(cable_actor, hud)
		ism.transition_to(InteractionStateMachine.State.CARRYING)
		overstretch_unplugged.emit(max_len)
		return true

	routing_preview.update_endpoints(start_pos, end_pos, true, dist > max_len)
	if hud != null:
		var tension := clampf(dist / maxf(max_len, 0.05), 0.0, 1.25)
		var bend_bad := routing_preview.is_bend_violated()
		var name := cable_actor.cable_data.display_name
		var locked := false
		if hovered_port != null and hovered_port != routing_start_port:
			var fit := Planner.recommend(routing_start_port, hovered_port, dist)
			name += "\n" + (Loc.t("ROUTE_PICK", [fit.display_name]) if fit != null else Loc.t("ROUTE_NONE"))
			var check := graph.validate_connection(cable_actor.cable_data, routing_start_port.container_id, routing_start_port.port_id, hovered_port.container_id, hovered_port.port_id, dist)
			locked = (check.result as CompatibilityResult).ok
		hud.set_cable_meter(true, dist, max_len, locked, name, bend_bad, tension)
	return false


func connect_ports(
	port_a: CLPortNode,
	port_b: CLPortNode,
	cable_actor: CLCableActor,
	ism: InteractionStateMachine,
	id_prefix: String = "cable"
) -> CompatibilityResult:
	if port_a == null or port_b == null or cable_actor == null or cable_actor.cable_data == null:
		return CompatibilityResult.fail("Missing cable or port.")
	if graph == null:
		return CompatibilityResult.fail("Missing connection graph.")
	var start := port_a.get_plug_global_position()
	var end := port_b.get_plug_global_position()
	var points := route_points(start, end)
	var dist := Planner.length_m(start, end, points)
	var cid := cable_actor.instance_id if spawn_dropped_coils else "%s_%d" % [id_prefix, _next_cable_uid]
	while graph.get_edge_by_id(cid) != null:
		_next_cable_uid += 1
		cid = "%s_%d" % [id_prefix, _next_cable_uid]
	_next_cable_uid += 1
	var edge := ConnectionGraph.CableEdge.create(
		cid,
		cable_actor.cable_data.id,
		port_a.container_id, port_a.port_id,
		port_b.container_id, port_b.port_id,
		false,
		cable_actor.cable_data.length_m
	)
	for point in points:
		edge.waypoints.append(point)
	var cmd := BuildCommands.ConnectGraphCableCommand.new(graph, edge, cable_actor.cable_data, dist)
	var res := history.execute_command(cmd)
	if res.ok:
		cancel_routing(cable_actor, null)
		cable_actor.queue_free()
		sync_visuals_from_graph()
		ism.transition_to(InteractionStateMachine.State.INSPECTING if ism.is_inspecting() else InteractionStateMachine.State.IDLE)
		cable_connected.emit(port_a, port_b)
	return res


func unplug_port(port: CLPortNode) -> CLCableActor:
	if port == null or not (port.connected_visual is CLCableVisual) or graph == null:
		return null
	var vis := port.connected_visual as CLCableVisual
	if vis.edge == null:
		return null
	var cdata := vis.cable_data
	var cab_id := vis.edge.cable_id
	var cmd := BuildCommands.DisconnectGraphCableCommand.new(graph, cab_id)
	var res := history.execute_command(cmd)
	if not res.ok:
		return null
	var spawned: CLCableActor = null
	if cdata != null and world_node != null:
		spawned = CLCableActor.new()
		spawned.setup(cdata, cab_id)
		world_node.add_child(spawned)
		if spawn_dropped_coils:
			dropped_cable_actors[cab_id] = spawned
	sync_visuals_from_graph()
	GameEvents.sfx_requested.emit(&"cable_unplug", port.global_position, true, 1.0)
	return spawned


func sync_visuals_from_graph(carried_cable: CLCableActor = null) -> bool:
	if graph == null:
		return false
	var cleared_carried := false
	var active_ids := {}
	for e in graph.edges:
		active_ids[e.cable_id] = true
		if dropped_cable_actors.has(e.cable_id):
			var drop_act: CLCableActor = null
			if is_instance_valid(dropped_cable_actors[e.cable_id]):
				drop_act = dropped_cable_actors[e.cable_id] as CLCableActor
			dropped_cable_actors.erase(e.cable_id)
			if drop_act != null and is_instance_valid(drop_act):
				if carried_cable == drop_act:
					cleared_carried = true
				drop_act.queue_free()
		if not cable_visuals.has(e.cable_id):
			var pa := port_registry.get(e.from_key()) as CLPortNode
			var pb := port_registry.get(e.to_key()) as CLPortNode
			var cdata := PartRegistry.get_cable_data(e.cable_data_id)
			if pa != null and pb != null and cdata != null:
				var vis := CLCableVisual.new()
				vis.configure(cdata, feel)
				if world_node != null:
					world_node.add_child(vis)
				vis.route_points = PackedVector3Array(e.waypoints)
				vis.attach_ports(pa, pb, e)
				cable_visuals[e.cable_id] = vis

	for cid_v in cable_visuals.keys().duplicate():
		var cid := str(cid_v)
		if not active_ids.has(cid):
			var vis := cable_visuals[cid] as CLCableVisual
			cable_visuals.erase(cid)
			if vis != null and is_instance_valid(vis):
				var drop_pos := Vector3(0.0, 0.02, -1.2)
				if vis.port_a != null and not vis.port_a.is_root_source():
					drop_pos = vis.port_a.global_position
				elif vis.port_b != null:
					drop_pos = vis.port_b.global_position
				drop_pos.y = maxf(0.02, drop_pos.y - 0.18)
				var cdata := vis.cable_data
				vis.detach_and_free()
				if spawn_dropped_coils and not dropped_cable_actors.has(cid) and world_node != null and cdata != null:
					var drop_act := CLCableActor.new()
					drop_act.setup(cdata, cid)
					drop_act.position = drop_pos
					world_node.add_child(drop_act)
					dropped_cable_actors[cid] = drop_act

	for pn_v in port_registry.values():
		var pn := pn_v as CLPortNode
		if pn != null and is_instance_valid(pn):
			pn.sync_from_graph()
	visuals_synced.emit()
	return cleared_carried


func clear() -> void:
	guides.clear()
	channel = null
	routing_start_port = null
	if routing_preview != null and is_instance_valid(routing_preview):
		routing_preview.queue_free()
	routing_preview = null
	clear_visuals()
	dropped_cable_actors.clear()
	port_registry.clear()


func clear_visuals() -> void:
	for cv_v in cable_visuals.values():
		var cv := cv_v as CLCableVisual
		if cv != null and is_instance_valid(cv):
			cv.detach_and_free()
	cable_visuals.clear()
