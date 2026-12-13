class_name HudPresenter
extends RefCounted


static func update_capture_hint(hud: VSHUD, is_inspecting: bool, overlay_open: bool) -> void:
	if hud == null:
		return
	var need_capture := not is_inspecting and not overlay_open and Input.get_mouse_mode() != Input.MOUSE_MODE_CAPTURED and DisplayServer.get_name() != "headless"
	hud.set_capture_hint_visible(need_capture)


static func _k(action: StringName) -> String:
	return BuildInput.get_action_key_label(action)


static func update_vs_room_prompt(
	hud: VSHUD,
	hit: TargetingService.RoomHit,
	moving_actor: VSPartActor,
	carried_actor: VSPartActor,
	carried_cable: CLCableActor,
	routing_start: CLPortNode,
	graph: ConnectionGraph,
	has_ghost: bool,
	placement_valid: bool,
	placement_reason: String
) -> void:
	if hud == null or hit == null:
		return
	var prompt := ""
	var warn := ""
	var k_prim := _k(&"build_primary")
	var k_insp := _k(&"build_inspect")
	var k_rem := _k(&"build_remove")
	var k_rot := _k(&"build_rotate")
	var k_can := _k(&"build_cancel")

	if moving_actor != null:
		if hit.is_colliding and hit.normal.y > 0.55:
			prompt = Loc.t("PROMPT_MOVE_PLACE", [k_prim, moving_actor.part_data.display_name, k_rot, k_can]) if placement_valid else placement_reason
		else:
			prompt = Loc.t("PROMPT_MOVE_AIM", [moving_actor.part_data.display_name, k_can])
		hud.set_room_prompt(prompt, "")
		hud.set_hover_tooltip(false)
		return

	if routing_start != null and carried_cable != null and carried_cable.cable_data != null:
		var target := hit.port
		if target == null and hit.actor != null:
			target = hit.actor.get_best_open_port_for_cable(carried_cable.cable_data, routing_start)
		if target != null and graph != null:
			var d := routing_start.get_plug_global_position().distance_to(target.get_plug_global_position())
			var check := graph.validate_connection(
				carried_cable.cable_data,
				routing_start.container_id, routing_start.port_id,
				target.container_id, target.port_id,
				d
			)
			var res := check.get("result") as CompatibilityResult
			var ok := res != null and res.ok
			prompt = Loc.t("PROMPT_ROUTE_PLUG", [k_prim, target.port_data.display_name, d, carried_cable.cable_data.length_m, k_can]) if ok else res.reason
			_present_port_tooltip(hud, target, graph, "" if ok else res.reason)
		else:
			prompt = Loc.t("PROMPT_ROUTE_AIM", [k_prim, k_can])
			hud.set_hover_tooltip(false)
		hud.set_room_prompt(prompt, "")
		return

	if carried_cable != null and carried_cable.cable_data != null:
		if hit.port != null:
			if hit.port.is_occupied():
				prompt = Loc.t("PROMPT_CABLE_PORT_OCC", [hit.port.port_data.display_name, k_rem])
			else:
				prompt = Loc.t("PROMPT_CABLE_PORT_START", [k_prim, carried_cable.cable_data.display_name, hit.port.port_data.display_name, k_can])
			_present_port_tooltip(hud, hit.port, graph, "")
		elif hit.is_colliding and hit.normal.y > 0.55 and has_ghost:
			prompt = Loc.t("PROMPT_PLACE_SURFACE", [k_prim, carried_cable.cable_data.display_name, k_rot])
			hud.set_hover_tooltip(false)
		else:
			hud.set_hover_tooltip(false)
		hud.set_room_prompt(prompt, "")
		return

	if carried_actor != null:
		if hit.is_colliding and hit.normal.y > 0.55 and has_ghost:
			prompt = Loc.t("PROMPT_PLACE_SURFACE", [k_prim, carried_actor.part_data.display_name, k_rot]) if placement_valid else placement_reason
		hud.set_room_prompt(prompt, "")
		hud.set_hover_tooltip(false)
		return

	var col := hit.collider
	if col != null and col.has_meta("vs_power_actor"):
		var pa := col.get_meta("vs_power_actor") as VSPartActor
		if pa != null and (not pa.is_loose or pa.has_connected_cables()):
			var pstate := Loc.t("TIP_POWER_OFF" if pa.model.is_powered else "TIP_POWER_ON")
			prompt = Loc.t("PROMPT_POWER_TOGGLE", [k_prim, pstate, k_insp])
			_present_actor_tooltip(hud, pa)
			hud.set_room_prompt(prompt, warn)
			return
	if col != null and col.has_meta("vs_panel_actor"):
		var pan := col.get_meta("vs_panel_actor") as VSPartActor
		if pan != null:
			prompt = Loc.t("PROMPT_PANEL_TOGGLE", [k_prim, k_insp, k_rem])
			if pan.has_connected_cables():
				warn = Loc.t("WARN_WIRED_MOVE")
			_present_actor_tooltip(hud, pan)
	elif hit.port != null:
		prompt = Loc.t("PROMPT_PORT_ROOM", [hit.port.get_tooltip_text(), k_rem]) if hit.port.is_occupied() else hit.port.get_tooltip_text()
		_present_port_tooltip(hud, hit.port, graph, "")
	elif hit.cable != null and hit.cable.cable_data != null:
		prompt = Loc.t("PROMPT_PICKUP_CABLE", [k_prim, hit.cable.cable_data.display_name, hit.cable.cable_data.length_m])
		_present_cable_tooltip(hud, hit.cable.cable_data)
	elif hit.actor != null:
		if hit.actor.part_data.is_rack():
			prompt = Loc.t("PROMPT_RACK_HOVER", [k_insp, hit.actor.part_data.display_name, k_rem])
			if hit.actor.has_connected_cables():
				warn = Loc.t("WARN_WIRED_MOVE")
		elif hit.actor.part_data.is_container and hit.actor.is_loose:
			prompt = Loc.t("PROMPT_CONTAINER_LOOSE", [k_prim, hit.actor.part_data.display_name, k_insp, k_rem])
			if hit.actor.has_connected_cables():
				warn = Loc.t("WARN_WIRED_MOVE")
		elif hit.actor.part_data.is_container:
			prompt = Loc.t("PROMPT_CONTAINER_MOUNTED", [k_insp, hit.actor.part_data.display_name, k_rem])
			if hit.actor.has_connected_cables():
				warn = Loc.t("WARN_WIRED_MOVE")
		else:
			prompt = Loc.t("PROMPT_PICKUP_PART", [k_prim, hit.actor.part_data.display_name])
		_present_actor_tooltip(hud, hit.actor)
	else:
		hud.set_hover_tooltip(false)

	hud.set_room_prompt(prompt, warn)


static func update_cl_room_prompt(
	hud: VSHUD,
	hit: TargetingService.RoomHit,
	carried_cable: CLCableActor,
	routing_start: CLPortNode,
	graph: ConnectionGraph,
	dispenser: CLCableDispenser,
	placement_valid: bool
) -> void:
	if hud == null or hit == null:
		return
	var prompt := ""
	var k_prim := _k(&"build_primary")
	var k_insp := _k(&"build_inspect")
	var k_rem := _k(&"build_remove")
	var k_rot := _k(&"build_rotate")
	var k_can := _k(&"build_cancel")

	if routing_start != null and carried_cable != null and carried_cable.cable_data != null:
		if hit.port != null and graph != null:
			var dist := routing_start.get_plug_global_position().distance_to(hit.port.get_plug_global_position())
			var check := graph.validate_connection(
				carried_cable.cable_data,
				routing_start.container_id, routing_start.port_id,
				hit.port.container_id, hit.port.port_id,
				dist
			)
			var res := check.get("result") as CompatibilityResult
			var ok := res != null and res.ok
			prompt = Loc.t("PROMPT_ROUTE_PLUG", [k_prim, hit.port.port_data.display_name, dist, carried_cable.cable_data.length_m, k_can]) if ok else res.reason
			_present_port_tooltip(hud, hit.port, graph, "" if ok else res.reason)
		else:
			prompt = Loc.t("PROMPT_ROUTE_AIM", [k_prim, k_can])
			hud.set_hover_tooltip(false)
	elif carried_cable != null and carried_cable.cable_data != null:
		if hit.port != null:
			if hit.port.is_occupied():
				prompt = Loc.t("PROMPT_CABLE_PORT_OCC", [hit.port.port_data.display_name, k_rem])
			else:
				prompt = Loc.t("PROMPT_CABLE_PORT_START", [k_prim, carried_cable.cable_data.display_name, hit.port.port_data.display_name, k_can])
			_present_port_tooltip(hud, hit.port, graph, "")
		elif hit.is_colliding and hit.normal.y > 0.55 and placement_valid:
			prompt = Loc.t("PROMPT_PLACE_SURFACE", [k_prim, carried_cable.cable_data.display_name, k_rot])
			hud.set_hover_tooltip(false)
		else:
			hud.set_hover_tooltip(false)
	else:
		if hit.is_dispenser and hit.collider != null:
			var act_str := str(hit.collider.get_meta("cl_dispenser_action"))
			if act_str == "dispense" and dispenser != null and dispenser.get_selected_cable() != null:
				var sel := dispenser.get_selected_cable()
				prompt = Loc.t("PROMPT_DISPENSER_BUY", [k_prim, sel.display_name, sel.price])
				_present_cable_tooltip(hud, sel)
			else:
				prompt = "[%s] %s" % [k_prim, str(hit.collider.get_meta("cl_dispenser_label"))]
				hud.set_hover_tooltip(false)
		elif hit.port != null:
			prompt = Loc.t("PROMPT_PORT_ROOM", [hit.port.get_tooltip_text(), k_rem]) if hit.port.is_occupied() else Loc.t("PROMPT_PORT_CL", [hit.port.get_tooltip_text(), k_insp])
			_present_port_tooltip(hud, hit.port, graph, "")
		elif hit.cable != null and hit.cable.cable_data != null:
			prompt = Loc.t("PROMPT_PICKUP_CABLE", [k_prim, hit.cable.cable_data.display_name, hit.cable.cable_data.length_m])
			_present_cable_tooltip(hud, hit.cable.cable_data)
		elif hit.station != null:
			prompt = Loc.t("PROMPT_STATION_CL", [k_insp, hit.station.name])
			hud.set_hover_tooltip(false)
		else:
			hud.set_hover_tooltip(false)
	hud.set_room_prompt(prompt, "")


static func update_vs_held_text(
	hud: VSHUD,
	moving_actor: VSPartActor,
	carried_actor: VSPartActor,
	carried_cable: CLCableActor,
	routing_start: CLPortNode
) -> void:
	if hud == null:
		return
	var k_prim := _k(&"build_primary")
	var k_rot := _k(&"build_rotate")
	var k_can := _k(&"build_cancel")
	var k_undo := _k(&"build_undo")
	if moving_actor != null:
		hud.set_held_text(Loc.t("HELD_MOVING", [moving_actor.part_data.display_name, k_prim, k_rot, k_can]))
	elif routing_start != null and carried_cable != null and carried_cable.cable_data != null:
		hud.set_held_text(Loc.t("HELD_ROUTING", [carried_cable.cable_data.display_name, routing_start.port_data.display_name, k_can]))
	elif carried_cable != null and carried_cable.cable_data != null:
		hud.set_held_text(Loc.t("HELD_CARRYING_CABLE", [carried_cable.cable_data.display_name, carried_cable.cable_data.length_m, k_prim, k_rot, k_undo]))
	elif carried_actor != null:
		hud.set_held_text(Loc.t("HELD_CARRYING_PART", [carried_actor.part_data.display_name, k_prim, k_rot, k_undo]))
	else:
		hud.set_held_text("")


static func update_cl_held_text(hud: VSHUD, carried_cable: CLCableActor, routing_start: CLPortNode) -> void:
	if hud == null:
		return
	var k_prim := _k(&"build_primary")
	var k_can := _k(&"build_cancel")
	var k_tray := _k(&"toggle_tray")
	var k_insp := _k(&"build_inspect")
	var k_dbg := _k(&"toggle_debug")
	if routing_start != null and carried_cable != null and carried_cable.cable_data != null:
		hud.set_held_text(Loc.t("HELD_ROUTING", [carried_cable.cable_data.display_name, routing_start.port_data.display_name, k_can]))
	elif carried_cable != null and carried_cable.cable_data != null:
		hud.set_held_text(Loc.t("HELD_CARRYING_CABLE", [carried_cable.cable_data.display_name, carried_cable.cable_data.length_m, k_prim, _k(&"build_rotate"), _k(&"build_undo")]))
	else:
		hud.set_held_text(Loc.t("HELD_CL_IDLE", [k_tray, k_insp, k_dbg]))


static func update_vs_inspect_tooltip(
	hud: VSHUD,
	actor: VSPartActor,
	carried_actor: VSPartActor,
	carried_cable: CLCableActor,
	snapped_slot: BuildSlot,
	snapped_res: CompatibilityResult,
	hovered_port: CLPortNode,
	routing_start: CLPortNode,
	col: Object
) -> void:
	if hud == null:
		return
	var k_prim := _k(&"build_primary")
	var k_rem := _k(&"build_remove")
	var k_insp := _k(&"build_inspect")
	if carried_actor != null:
		if snapped_slot != null and snapped_res != null:
			hud.set_cursor_tooltip(
				Loc.t("TIP_INSTALL_SLOT", [k_prim, carried_actor.part_data.display_name, snapped_slot.display_name]) if snapped_res.ok else "[!] " + snapped_res.reason,
				not snapped_res.ok
			)
			var slot_tags := ", ".join(snapped_slot.accepted_tags)
			hud.set_hover_tooltip(
				true,
				snapped_slot.display_name,
				"Accepts: %s" % slot_tags,
				"Ready to install" if snapped_res.ok else "",
				"" if snapped_res.ok else snapped_res.reason
			)
		else:
			hud.set_cursor_tooltip(Loc.t("TIP_AIM_SLOT", [actor.part_data.display_name]), false)
			hud.set_hover_tooltip(false)
		return
	if hovered_port != null:
		if carried_cable != null:
			hud.set_cursor_tooltip(Loc.t("TIP_PORT_CONNECT", [k_prim, "Plug into" if routing_start != null else "Start cable at", hovered_port.port_data.display_name]), false)
		elif hovered_port.is_occupied():
			hud.set_cursor_tooltip(Loc.t("TIP_PORT_UNPLUG", [k_prim, k_rem, hovered_port.port_data.display_name]), false)
		else:
			hud.set_cursor_tooltip(hovered_port.get_tooltip_text(), false)
		_present_port_tooltip(hud, hovered_port, hovered_port.graph, "")
		return
	if col != null and col.has_meta("vs_power_actor"):
		var pa := col.get_meta("vs_power_actor") as VSPartActor
		var pstate := Loc.t("TIP_POWER_OFF" if (pa != null and pa.model.is_powered) else "TIP_POWER_ON")
		hud.set_cursor_tooltip("[%s] Power %s" % [k_prim, pstate], false)
		_present_actor_tooltip(hud, pa)
	elif col != null and col.has_meta("vs_panel_actor"):
		hud.set_cursor_tooltip("[%s] %s" % [k_prim, Loc.t("INSPECT_OPEN_LID")], false)
		_present_actor_tooltip(hud, col.get_meta("vs_panel_actor") as VSPartActor)
	elif col != null and col.has_meta("vs_actor"):
		var ha := col.get_meta("vs_actor") as VSPartActor
		if ha != null and ha != actor and ha.is_loose:
			hud.set_cursor_tooltip("[%s] Pick up %s" % [k_prim, ha.part_data.display_name], false)
			_present_actor_tooltip(hud, ha)
		elif ha != null and ha.parent_actor == actor:
			if ha.part_data.is_container:
				hud.set_cursor_tooltip(Loc.t("TIP_REMOVE_CONTAINER", [k_prim, ha.part_data.display_name, k_insp]), false)
			else:
				hud.set_cursor_tooltip(Loc.t("TIP_REMOVE_PART", [k_prim, ha.part_data.display_name]), false)
			_present_actor_tooltip(hud, ha)
		else:
			hud.set_cursor_tooltip("", false)
			hud.set_hover_tooltip(false)
	else:
		hud.set_cursor_tooltip("", false)
		hud.set_hover_tooltip(false)


static func _present_port_tooltip(hud: VSHUD, port: CLPortNode, graph: ConnectionGraph, error_text: String) -> void:
	if hud == null or port == null or port.port_data == null:
		return
	var pd := port.port_data
	var meta := "%s (%s)  |  Max %.0fW / %.1f Gbps" % [pd.variant_id, PortData.Family.keys()[pd.family], pd.max_watts, pd.max_speed_gbps]
	var states: PackedStringArray = []
	states.append(Loc.t("TIP_STATE_OCCUPIED" if port.is_occupied() else "TIP_STATE_OPEN"))
	if port.is_energized():
		states.append(Loc.t("TIP_STATE_ENERGIZED"))
	if graph != null:
		var pn := graph.get_port(port.container_id, port.port_id)
		if pn != null and pn.link_state == "up" and pn.negotiated_speed_gbps > 0.0:
			states.append(Loc.t("TIP_STATE_LINK_UP", [pn.negotiated_speed_gbps]))
		if pn != null and pn.dust_cap_on:
			states.append(Loc.t("TIP_STATE_DUST_CAP"))
	hud.set_hover_tooltip(true, pd.display_name, meta, " · ".join(states), error_text)


static func _present_actor_tooltip(hud: VSHUD, actor: VSPartActor) -> void:
	if hud == null or actor == null or actor.part_data == null:
		return
	var pd := actor.part_data
	var specs: PackedStringArray = [PartData.Category.keys()[pd.category]]
	if pd.size_u > 0:
		specs.append("%dU" % pd.size_u)
	if pd.power_draw_w > 0.0:
		specs.append("%.0fW draw" % pd.power_draw_w)
	if pd.power_capacity_w > 0.0:
		specs.append("%.0fW cap" % pd.power_capacity_w)
	if pd.compute_tf > 0.0:
		specs.append("%.1f TF" % pd.compute_tf)
	if pd.ram_gb > 0:
		specs.append("%d GB" % pd.ram_gb)

	var states: PackedStringArray = []
	states.append(Loc.t("TIP_STATE_LOOSE" if actor.is_loose else "TIP_STATE_INSTALLED"))
	if actor.model != null:
		if pd.has_access_panel:
			states.append(Loc.t("TIP_STATE_LID_OPEN" if actor.model.panel_open else "TIP_STATE_LID_CLOSED"))
		if pd.category == PartData.Category.CHASSIS:
			states.append("Power: %s" % Loc.t("TIP_POWER_ON" if actor.model.is_powered else "TIP_POWER_OFF"))
	var warn := Loc.t("WARN_WIRED_MOVE") if actor.has_connected_cables() else ""
	hud.set_hover_tooltip(true, pd.display_name, " · ".join(specs), " · ".join(states), warn)


static func _present_cable_tooltip(hud: VSHUD, cdata: CableData) -> void:
	if hud == null or cdata == null:
		return
	var meta := "%.2fm  |  %s  |  Max %.0fW" % [cdata.length_m, cdata.rating_label, cdata.max_watts]
	hud.set_hover_tooltip(true, cdata.display_name, meta, "$%d" % cdata.price, "")


static func emit_error(reason: String, origin_pos: Vector3, fx_pos: Vector3) -> void:
	GameEvents.notification_pushed.emit(reason, "warning")
	GameEvents.sfx_requested.emit(&"error_reject", origin_pos, false, 1.0)
	GameEvents.vfx_requested.emit(&"error_flash", fx_pos, Vector3.UP)
