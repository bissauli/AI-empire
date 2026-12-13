class_name CompatibilityEngine
extends RefCounted


static func can_install_in_slot(
	container: ContainerModel,
	slot_id: String,
	part: PartData
) -> CompatibilityResult:
	if container == null:
		return CompatibilityResult.fail("No target container.")
	if part == null:
		return CompatibilityResult.fail("Unknown part data.")

	var host_data := container.get_part_data()
	if host_data == null:
		return CompatibilityResult.fail("Target container has no PartData definition.")

	# Rack U-bay handling
	if container.is_rack():
		var start_u := ContainerModel.parse_rack_u(slot_id)
		if start_u > 0:
			return can_install_in_rack_u(container, start_u, part)

	var slot_def := container.get_slot_def(slot_id)
	if slot_def == null:
		return CompatibilityResult.fail("Slot '%s' does not exist on %s." % [slot_id, host_data.display_name])

	var slot_label := slot_def.display_name if not slot_def.display_name.is_empty() else slot_id

	if slot_def.requires_panel_open and container.has_access_panel() and not container.panel_open:
		return CompatibilityResult.fail("Open the access panel on %s first." % host_data.display_name)

	if container.is_slot_occupied(slot_id):
		var occ := container.get_installed_part(slot_id)
		var occ_data := occ.get_part_data() if occ != null else null
		var occ_name := occ_data.display_name if occ_data != null else "another part"
		var blockers: Array[String] = []
		if occ != null:
			blockers.append(occ.instance_id)
		return CompatibilityResult.fail("%s is already occupied by %s." % [slot_label, occ_name], blockers)

	if slot_def.accepted_tags.is_empty() or not part.has_any_tag(slot_def.accepted_tags):
		return CompatibilityResult.fail(
			"%s does not fit %s (requires: %s)." % [
				part.display_name,
				slot_label,
				", ".join(slot_def.accepted_tags)
			]
		)

	for req_tag in part.required_host_tags:
		if not host_data.has_tag(req_tag):
			return CompatibilityResult.fail(
				"%s is incompatible with %s (missing '%s')." % [
					part.display_name,
					host_data.display_name,
					req_tag
				]
			)

	if part.size_u > slot_def.size_u:
		return CompatibilityResult.fail(
			"%s is too large for %s (%dU / max %dU)." % [
				part.display_name,
				slot_label,
				part.size_u,
				slot_def.size_u
			]
		)

	for parent_slot_id in slot_def.required_parent_slots:
		if not container.is_slot_occupied(parent_slot_id):
			var pdef := container.get_slot_def(parent_slot_id)
			var plabel := pdef.display_name if pdef != null and not pdef.display_name.is_empty() else parent_slot_id
			return CompatibilityResult.fail(
				"Install %s before installing into %s." % [plabel, slot_label]
			)

	return CompatibilityResult.success()


static func can_install_in_rack_u(
	rack: ContainerModel,
	start_u: int,
	part: PartData
) -> CompatibilityResult:
	if rack == null or not rack.is_rack():
		return CompatibilityResult.fail("Target is not a server rack.")
	if part == null:
		return CompatibilityResult.fail("Unknown part data.")

	var rack_data := rack.get_part_data()
	if rack_data.rack_accepted_tags.is_empty() or not part.has_any_tag(rack_data.rack_accepted_tags):
		return CompatibilityResult.fail(
			"%s cannot be mounted in %s (not rack-mountable)." % [part.display_name, rack_data.display_name]
		)

	for req_tag in part.required_host_tags:
		if not rack_data.has_tag(req_tag):
			return CompatibilityResult.fail(
				"%s is incompatible with %s (missing '%s')." % [part.display_name, rack_data.display_name, req_tag]
			)

	var span := maxi(1, part.size_u)
	var max_u := rack.get_rack_unit_capacity()
	if start_u < 1 or start_u + span - 1 > max_u:
		return CompatibilityResult.fail(
			"Exceeds rack height: %s needs U%d-U%d (rack max is %dU)." % [
				part.display_name,
				start_u,
				start_u + span - 1,
				max_u
			]
		)

	for u in range(start_u, start_u + span):
		if not rack.is_u_free(u):
			var occ := rack.get_occupant_at_u(u)
			var occ_data := occ.get_part_data() if occ != null else null
			var occ_name := occ_data.display_name if occ_data != null else "another unit"
			var blockers: Array[String] = []
			if occ != null:
				blockers.append(occ.instance_id)
			return CompatibilityResult.fail(
				"Needs %dU free at U%d; U%d is occupied by %s." % [span, start_u, u, occ_name],
				blockers
			)

	return CompatibilityResult.success()


static func can_remove_from_slot(container: ContainerModel, slot_id: String) -> CompatibilityResult:
	if container == null:
		return CompatibilityResult.fail("No target container.")
	if not container.is_slot_occupied(slot_id):
		return CompatibilityResult.fail("Slot '%s' is already empty." % slot_id)

	var host_data := container.get_part_data()
	var slot_def := container.get_slot_def(slot_id)
	if slot_def != null and slot_def.requires_panel_open and container.has_access_panel() and not container.panel_open:
		var host_name := host_data.display_name if host_data != null else "container"
		return CompatibilityResult.fail("Open the access panel on %s first." % host_name)

	# Check if any other occupied slot depends on this slot
	var blockers: Array[String] = []
	var blocker_names: Array[String] = []
	for other_slot_id in container.installed_slots.keys():
		if str(other_slot_id) == slot_id:
			continue
		var other_def := container.get_slot_def(str(other_slot_id))
		if other_def != null and other_def.required_parent_slots.has(slot_id):
			var dep_inst := container.get_installed_part(str(other_slot_id))
			if dep_inst != null:
				blockers.append(dep_inst.instance_id)
				var dep_data := dep_inst.get_part_data()
				blocker_names.append(dep_data.display_name if dep_data != null else str(other_slot_id))

	if not blockers.is_empty():
		var target_inst := container.get_installed_part(slot_id)
		var target_data := target_inst.get_part_data() if target_inst != null else null
		var target_name := target_data.display_name if target_data != null else slot_id
		return CompatibilityResult.fail(
			"Remove %s before removing %s." % [", ".join(blocker_names), target_name],
			blockers
		)

	return CompatibilityResult.success()


static func can_connect_cable(
	cable_part: PartData,
	port_a: ConnectorDef,
	port_a_occupied: bool,
	port_a_owner_id: String,
	port_b: ConnectorDef,
	port_b_occupied: bool,
	port_b_owner_id: String,
	distance_m: float
) -> CompatibilityResult:
	if cable_part == null or not cable_part.is_cable():
		return CompatibilityResult.fail("Item is not a cable.")
	if port_a == null or port_b == null:
		return CompatibilityResult.fail("Missing target connector port.")
	if port_a.kind != cable_part.cable_kind or port_b.kind != cable_part.cable_kind:
		return CompatibilityResult.fail("Wrong cable type for this connector.")
	if port_a_owner_id == port_b_owner_id and port_a.connector_id == port_b.connector_id:
		return CompatibilityResult.fail("Cannot plug a cable into the same port.")
	if not port_a_owner_id.is_empty() and port_a_owner_id == port_b_owner_id:
		return CompatibilityResult.fail("Cannot connect a device directly to itself.")
	if port_a_occupied:
		return CompatibilityResult.fail("%s is already occupied." % port_a.display_name)
	if port_b_occupied:
		return CompatibilityResult.fail("%s is already occupied." % port_b.display_name)
	if port_a.role == ConnectorDef.Role.SINK and port_b.role == ConnectorDef.Role.SINK:
		return CompatibilityResult.fail("Connect to a power or network source, not another input.")
	if port_a.is_root_source and port_b.is_root_source:
		return CompatibilityResult.fail("Cannot link two wall/root sources together.")
	if distance_m > cable_part.cable_max_length_m:
		return CompatibilityResult.fail(
			"Cable too short (%.1fm / %.1fm max)." % [distance_m, cable_part.cable_max_length_m]
		)
	return CompatibilityResult.success()


static func diagnose_boot(container: ContainerModel, is_power_energized: bool) -> Array[String]:
	var errors: Array[String] = []
	if container == null:
		errors.append("No hardware container selected.")
		return errors

	var pd := container.get_part_data()
	if pd == null:
		errors.append("Missing PartData for '%s'." % container.part_id)
		return errors

	var needs_power := false
	for cd in pd.connectors:
		if cd != null and cd.required_for_boot and cd.kind == ConnectorDef.Kind.POWER:
			needs_power = true
			break
	if needs_power and not is_power_energized:
		errors.append("No power: connect AC power cable to an energized source.")

	for sd in pd.provided_slots:
		if sd != null and sd.required_for_boot and not container.is_slot_occupied(sd.slot_id):
			var label := sd.display_name if not sd.display_name.is_empty() else sd.slot_id
			errors.append("Missing required component in %s." % label)

	var cap_w := container.get_total_power_capacity_w()
	var draw_w := container.get_total_power_draw_w()
	if cap_w > 0.0 and draw_w > cap_w:
		errors.append("Power overload: %.0fW draw exceeds %.0fW capacity." % [draw_w, cap_w])

	return errors
