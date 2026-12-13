class_name TargetingService
extends RefCounted


class RoomHit extends RefCounted:
	var is_colliding: bool = false
	var collider: Object = null
	var point: Vector3 = Vector3.ZERO
	var normal: Vector3 = Vector3.UP
	var actor: VSPartActor = null
	var cable: CLCableActor = null
	var port: CLPortNode = null
	var station: Node3D = null
	var is_dispenser: bool = false


func sample_room_hit(raycast: RayCast3D) -> RoomHit:
	var hit := RoomHit.new()
	if raycast == null or not raycast.is_colliding():
		return hit
	hit.is_colliding = true
	hit.collider = raycast.get_collider()
	hit.point = raycast.get_collision_point()
	hit.normal = raycast.get_collision_normal()
	var col := hit.collider
	if col is CLPortNode:
		hit.port = col as CLPortNode
	elif col != null:
		if col.has_meta("cl_cable_actor"):
			hit.cable = col.get_meta("cl_cable_actor") as CLCableActor
		elif col.has_meta("vs_actor"):
			hit.actor = col.get_meta("vs_actor") as VSPartActor
		elif col.has_meta("vs_panel_actor"):
			hit.actor = col.get_meta("vs_panel_actor") as VSPartActor
		elif col.has_meta("vs_power_actor"):
			hit.actor = col.get_meta("vs_power_actor") as VSPartActor
		if col.has_meta("cl_station"):
			hit.station = col.get_meta("cl_station") as Node3D
		hit.is_dispenser = col.has_meta("cl_dispenser")
	return hit


func sample_inspect_port(cam: Camera3D, mouse_pos: Vector2, space: PhysicsDirectSpaceState3D) -> CLPortNode:
	if cam == null or space == null:
		return null
	var origin := cam.project_ray_origin(mouse_pos)
	var dir := cam.project_ray_normal(mouse_pos)
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, origin + dir * 4.5, 4))
	if not hit.is_empty() and hit["collider"] is CLPortNode:
		return hit["collider"] as CLPortNode
	return null


func sample_inspect_slot(
	cam: Camera3D,
	mouse_pos: Vector2,
	space: PhysicsDirectSpaceState3D,
	actor: VSPartActor,
	carried_part: PartData,
	feel: FeelConfig
) -> Dictionary:
	var best_slot: BuildSlot = null
	if cam != null and space != null and actor != null:
		var origin := cam.project_ray_origin(mouse_pos)
		var dir := cam.project_ray_normal(mouse_pos)
		var hit8 := space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, origin + dir * 4.5, 8))
		if not hit8.is_empty() and hit8["collider"].has_meta("vs_slot_actor") and hit8["collider"].get_meta("vs_slot_actor") == actor:
			var sid := str(hit8["collider"].get_meta("vs_slot_id"))
			best_slot = actor.slots.get(sid) as BuildSlot
		else:
			var best_px := feel.inspect_snap_screen_px if feel != null else 46.0
			for s_v in actor.slots.values():
				var bs := s_v as BuildSlot
				if bs == null or bs.is_occupied():
					continue
				var sp := cam.unproject_position(bs.get_snap_global_transform().origin)
				var d_px := sp.distance_to(mouse_pos)
				if d_px < best_px:
					best_px = d_px
					best_slot = bs
	var res: CompatibilityResult = null
	if best_slot != null and actor != null and carried_part != null:
		res = CompatibilityEngine.can_install_in_slot(actor.model, best_slot.slot_id, carried_part)
	return {"slot": best_slot, "result": res}


func sample_inspect_body(cam: Camera3D, mouse_pos: Vector2, space: PhysicsDirectSpaceState3D, mask: int = 10) -> Object:
	if cam == null or space == null:
		return null
	var origin := cam.project_ray_origin(mouse_pos)
	var dir := cam.project_ray_normal(mouse_pos)
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, origin + dir * 4.5, mask))
	return hit.get("collider", null) if not hit.is_empty() else null


func update_port_beacons(
	tree: SceneTree,
	graph: ConnectionGraph,
	cable_data: CableData,
	routing_start: CLPortNode,
	targeted: CLPortNode,
	mark_incompatible: bool = false,
	route_distance: Callable = Callable()
) -> void:
	if tree == null:
		return
	if cable_data == null:
		for n in tree.get_nodes_in_group("cl_port_nodes"):
			if n is CLPortNode:
				(n as CLPortNode).set_beacon_mode("off")
		return

	for n in tree.get_nodes_in_group("cl_port_nodes"):
		var pn := n as CLPortNode
		if pn == null or pn.port_data == null:
			continue
		if routing_start == null:
			var mates_a := cable_data.connector_a != null and cable_data.connector_a.mates_with_port(pn.port_data).ok
			var mates_b := cable_data.connector_b != null and cable_data.connector_b.mates_with_port(pn.port_data).ok
			if not pn.is_occupied() and (mates_a or mates_b):
				pn.set_beacon_mode("targeted" if pn == targeted else "available")
			elif mark_incompatible and pn == targeted:
				pn.set_beacon_mode("incompatible")
			else:
				pn.set_beacon_mode("off")
		else:
			if graph == null:
				pn.set_beacon_mode("off")
				continue
			var dist := routing_start.get_plug_global_position().distance_to(pn.get_plug_global_position())
			if route_distance.is_valid():
				dist = route_distance.call(pn.get_plug_global_position())
			var check: Dictionary = graph.validate_connection(
				cable_data,
				routing_start.container_id, routing_start.port_id,
				pn.container_id, pn.port_id,
				dist
			)
			var res := check.get("result") as CompatibilityResult
			if res != null and res.ok:
				pn.set_beacon_mode("targeted" if pn == targeted else "available")
			elif dist > cable_data.length_m and not pn.is_occupied() and pn.container_id != routing_start.container_id:
				var unlimited := cable_data.can_bridge_ports(routing_start.port_data, pn.port_data, 0.0)
				var u_res := unlimited.get("result") as CompatibilityResult
				if u_res != null and u_res.ok and (not mark_incompatible or pn == targeted):
					pn.set_beacon_mode("too_far")
				elif mark_incompatible and pn == targeted and pn != routing_start:
					pn.set_beacon_mode("incompatible")
				else:
					pn.set_beacon_mode("off")
			elif mark_incompatible and pn == targeted and pn != routing_start:
				pn.set_beacon_mode("incompatible")
			else:
				pn.set_beacon_mode("off")
