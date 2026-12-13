class_name ConnectorDef
extends Resource

enum Kind {
	POWER,
	NETWORK,
	INTERNAL_POWER,
	DATA,
	COOLANT
}

enum Role {
	SINK,
	SOURCE,
	BIDIRECTIONAL
}

@export var connector_id: String = ""
@export var display_name: String = ""
@export var kind: Kind = Kind.POWER
@export var role: Role = Role.SINK
@export var is_root_source: bool = false
@export var is_internal: bool = false
@export var required_for_boot: bool = false
@export var max_watts: float = 0.0
@export var local_position: Vector3 = Vector3.ZERO
@export var local_rotation_deg: Vector3 = Vector3.ZERO
## Optional Phase 5B PortData definition (family, variant, gender, keying, clip, speed/amp specs).
@export var port_data: PortData = null
## Optional Blender Empty name bound automatically during Phase 4 import (e.g., "PORT_PWR_IN").
@export var socket_empty_name: String = ""


func get_effective_port_data() -> PortData:
	if port_data != null:
		return port_data
	if PartRegistry != null:
		var lookup_id := ""
		if kind == Kind.POWER:
			if role == Role.SOURCE and is_root_source:
				lookup_id = "port_wall_nema_5_15"
			elif role == Role.SOURCE:
				lookup_id = "port_iec_c13_outlet"
			else:
				lookup_id = "port_iec_c14_inlet"
		elif kind == Kind.NETWORK:
			lookup_id = "port_rj45_1g"
		if not lookup_id.is_empty():
			var reg_pd := PartRegistry.get_port_data(lookup_id)
			if reg_pd != null:
				return reg_pd
	var fallback := PortData.new()
	fallback.id = connector_id
	fallback.display_name = display_name if not display_name.is_empty() else connector_id
	fallback.is_root_source = is_root_source
	fallback.max_power_w = max_watts
	fallback.required_for_boot = required_for_boot
	if role == Role.SOURCE:
		fallback.role = PortData.Role.SOURCE
	elif role == Role.BIDIRECTIONAL:
		fallback.role = PortData.Role.BIDIRECTIONAL
	else:
		fallback.role = PortData.Role.SINK
	if kind == Kind.NETWORK:
		fallback.family = PortData.Family.NETWORK_COPPER
	elif kind == Kind.INTERNAL_POWER:
		fallback.family = PortData.Family.POWER_DC_INTERNAL
	elif kind == Kind.DATA:
		fallback.family = PortData.Family.STORAGE
	else:
		fallback.family = PortData.Family.POWER_AC
	return fallback
