class_name HudPresenter
extends RefCounted


static func update_capture_hint(hud: VSHUD, is_inspecting: bool, overlay_open: bool) -> void:
	if hud == null:
		return
	var need_capture := not is_inspecting and not overlay_open and Input.get_mouse_mode() != Input.MOUSE_MODE_CAPTURED and DisplayServer.get_name() != "headless"
	hud.set_capture_hint_visible(need_capture)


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

	if moving_actor != null:
		if hit.is_colliding and hit.normal.y > 0.55:
			prompt = "[LMB] Place %s here  |  [R] Rotate  |  [RMB] Cancel" % moving_actor.part_data.display_name if placement_valid else placement_reason
		else:
			prompt = "Aim at floor or workbench to place %s  |  [RMB] Cancel" % moving_actor.part_data.display_name
		hud.set_room_prompt(prompt, "")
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
			prompt = ("[LMB] Plug into %s (%.1fm / %.1fm)" % [target.port_data.display_name, d, carried_cable.cable_data.length_m]) if (res != null and res.ok) else res.reason
		else:
			prompt = "Aim at a glowing port [LMB]  |  [RMB / Esc] Return cable to hand"
		hud.set_room_prompt(prompt, "")
		return

	if carried_cable != null and carried_cable.cable_data != null:
		if hit.port != null:
			if hit.port.is_occupied():
				prompt = "%s occupied  |  [X] Unplug" % hit.port.port_data.display_name
			else:
				prompt = "[LMB] Start %s from %s" % [carried_cable.cable_data.display_name, hit.port.port_data.display_name]
		elif hit.is_colliding and hit.normal.y > 0.55 and has_ghost:
			prompt = "[LMB] Place %s here  |  [R] Rotate" % carried_cable.cable_data.display_name
		hud.set_room_prompt(prompt, "")
		return

	if carried_actor != null:
		if hit.is_colliding and hit.normal.y > 0.55 and has_ghost:
			prompt = ("[LMB] Place %s here  |  [R] Rotate" % carried_actor.part_data.display_name) if placement_valid else placement_reason
		hud.set_room_prompt(prompt, "")
		return

	var col := hit.collider
	if col != null and col.has_meta("vs_power_actor"):
		var pa := col.get_meta("vs_power_actor") as VSPartActor
		if pa != null and (not pa.is_loose or pa.has_connected_cables()):
			prompt = "[LMB] Power %s  |  [F] Inspect" % ("OFF" if pa.model.is_powered else "ON")
			hud.set_room_prompt(prompt, warn)
			return
	if col != null and col.has_meta("vs_panel_actor"):
		var pan := col.get_meta("vs_panel_actor") as VSPartActor
		if pan != null:
			prompt = "[LMB] Open Lid  |  [F] Inspect  |  [X] Move"
			if pan.has_connected_cables():
				warn = "Warning: Picking up now will disconnect plugged-in cables."
	elif hit.port != null:
		prompt = hit.port.get_tooltip_text() + ("  |  [X] Unplug Cable" if hit.port.is_occupied() else "")
	elif hit.cable != null and hit.cable.cable_data != null:
		prompt = "[LMB] Pick up %s (%.1fm)" % [hit.cable.cable_data.display_name, hit.cable.cable_data.length_m]
	elif hit.actor != null:
		if hit.actor.part_data.is_rack():
			prompt = "[F] Inspect / Build %s  |  [X] Move Rack" % hit.actor.part_data.display_name
			if hit.actor.has_connected_cables():
				warn = "Warning: Picking up now will disconnect plugged-in cables."
		elif hit.actor.part_data.is_container and hit.actor.is_loose:
			prompt = "[LMB] Pick up %s  |  [F] Inspect Inside  |  [X] Move" % hit.actor.part_data.display_name
			if hit.actor.has_connected_cables():
				warn = "Warning: Picking up now will disconnect plugged-in cables."
		elif hit.actor.part_data.is_container:
			prompt = "[F] Inspect Inside %s  |  [X] Move" % hit.actor.part_data.display_name
			if hit.actor.has_connected_cables():
				warn = "Warning: Picking up now will disconnect plugged-in cables."
		else:
			prompt = "[LMB] Pick up %s" % hit.actor.part_data.display_name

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
			prompt = ("[LMB] Connect to %s (%.2fm / %.2fm)" % [hit.port.port_data.display_name, dist, carried_cable.cable_data.length_m]) if (res != null and res.ok) else res.reason
		else:
			prompt = "Aim at a highlighted port [LMB]  |  [RMB / Esc] Return cable to hand"
	elif carried_cable != null and carried_cable.cable_data != null:
		if hit.port != null:
			if hit.port.is_occupied():
				prompt = "%s  |  [X] Unplug" % hit.port.get_tooltip_text()
			else:
				prompt = "[LMB] Start %s at %s" % [carried_cable.cable_data.display_name, hit.port.port_data.display_name]
		elif hit.is_colliding and hit.normal.y > 0.55 and placement_valid:
			prompt = "[LMB] Place %s here  |  [R] Rotate" % carried_cable.cable_data.display_name
	else:
		if hit.is_dispenser and hit.collider != null:
			var act_str := str(hit.collider.get_meta("cl_dispenser_action"))
			if act_str == "dispense" and dispenser != null and dispenser.get_selected_cable() != null:
				var sel := dispenser.get_selected_cable()
				prompt = "[LMB] Buy %s ($%d)" % [sel.display_name, sel.price]
			else:
				prompt = "[LMB] %s" % str(hit.collider.get_meta("cl_dispenser_label"))
		elif hit.port != null:
			prompt = hit.port.get_tooltip_text() + ("  |  [X] Unplug" if hit.port.is_occupied() else "  |  [F] Close-Up")
		elif hit.cable != null and hit.cable.cable_data != null:
			prompt = "[LMB] Pick up %s (%.2fm)" % [hit.cable.cable_data.display_name, hit.cable.cable_data.length_m]
		elif hit.station != null:
			prompt = "[F] Close-Up Inspect %s" % hit.station.name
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
	if moving_actor != null:
		hud.set_held_text("Moving: %s  |  [LMB] Place  [R] Rotate  [RMB] Cancel" % moving_actor.part_data.display_name)
	elif routing_start != null and carried_cable != null and carried_cable.cable_data != null:
		hud.set_held_text("Routing %s from %s  |  [RMB / Esc] Return to hand" % [carried_cable.cable_data.display_name, routing_start.port_data.display_name])
	elif carried_cable != null and carried_cable.cable_data != null:
		hud.set_held_text("Carrying: %s (%.2fm)  |  [LMB] Plug / Place  [R] Rotate  [Ctrl+Z] Undo" % [carried_cable.cable_data.display_name, carried_cable.cable_data.length_m])
	elif carried_actor != null:
		hud.set_held_text("Carrying: %s  |  [LMB] Place / Install  [R] Rotate  [Ctrl+Z] Undo" % carried_actor.part_data.display_name)
	else:
		hud.set_held_text("")


static func update_cl_held_text(hud: VSHUD, carried_cable: CLCableActor, routing_start: CLPortNode) -> void:
	if hud == null:
		return
	if routing_start != null and carried_cable != null and carried_cable.cable_data != null:
		hud.set_held_text("Routing %s (%.2fm) from %s  |  [RMB / Esc] Cancel" % [carried_cable.cable_data.display_name, carried_cable.cable_data.length_m, routing_start.port_data.display_name])
	elif carried_cable != null and carried_cable.cable_data != null:
		hud.set_held_text("Carrying: %s (%.2fm)  |  [LMB] Plug / Place  [Tab] Quick Catalog" % [carried_cable.cable_data.display_name, carried_cable.cable_data.length_m])
	else:
		hud.set_held_text("[Tab] Quick Cable Catalog  |  [F] Close-Up Port Inspect  |  [F3] Tune Feel")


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
	if carried_actor != null:
		if snapped_slot != null and snapped_res != null:
			hud.set_cursor_tooltip("[+] [LMB] Install %s into %s" % [carried_actor.part_data.display_name, snapped_slot.display_name] if snapped_res.ok else "[!] " + snapped_res.reason, not snapped_res.ok)
		else:
			hud.set_cursor_tooltip("Aim at a highlighted slot on %s" % actor.part_data.display_name, false)
		return
	if hovered_port != null:
		if carried_cable != null:
			hud.set_cursor_tooltip("[LMB] %s %s" % ["Plug into" if routing_start != null else "Start cable at", hovered_port.port_data.display_name], false)
		elif hovered_port.is_occupied():
			hud.set_cursor_tooltip("[LMB / X] Unplug %s" % hovered_port.port_data.display_name, false)
		else:
			hud.set_cursor_tooltip(hovered_port.get_tooltip_text(), false)
		return
	if col != null and col.has_meta("vs_power_actor"):
		var pa := col.get_meta("vs_power_actor") as VSPartActor
		hud.set_cursor_tooltip("[LMB] Power %s" % ("OFF" if (pa != null and pa.model.is_powered) else "ON"), false)
	elif col != null and col.has_meta("vs_panel_actor"):
		hud.set_cursor_tooltip("[LMB] Open Access Lid", false)
	elif col != null and col.has_meta("vs_actor"):
		var ha := col.get_meta("vs_actor") as VSPartActor
		if ha != null and ha != actor and ha.is_loose:
			hud.set_cursor_tooltip("[LMB] Pick up %s" % ha.part_data.display_name, false)
		elif ha != null and ha.parent_actor == actor:
			hud.set_cursor_tooltip("[LMB] Remove %s%s" % [ha.part_data.display_name, "  |  [F] Inspect Inside" if ha.part_data.is_container else ""], false)
		else:
			hud.set_cursor_tooltip("", false)
	else:
		hud.set_cursor_tooltip("", false)


static func emit_error(reason: String, origin_pos: Vector3, fx_pos: Vector3) -> void:
	GameEvents.notification_pushed.emit(reason, "warning")
	GameEvents.sfx_requested.emit(&"error_reject", origin_pos, false, 1.0)
	GameEvents.vfx_requested.emit(&"error_flash", fx_pos, Vector3.UP)
