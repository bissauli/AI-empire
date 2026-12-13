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
