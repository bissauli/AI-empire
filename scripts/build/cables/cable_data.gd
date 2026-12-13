class_name CableData
extends Resource

@export_group("Identity & Endpoints")
@export var id: String = ""
@export var display_name: String = ""
@export var family: PortData.Family = PortData.Family.POWER_AC
@export var connector_a: ConnectorData = null
@export var connector_b: ConnectorData = null

@export_group("Physical Geometry")
@export_range(0.1, 25.0, 0.05) var length_m: float = 1.0
@export_range(0.001, 0.025, 0.0005) var radius_m: float = 0.005
@export_range(0.01, 0.25, 0.005) var min_bend_radius_m: float = 0.04
@export_range(0.0, 1.0, 0.05) var stiffness: float = 0.35
@export_range(0.01, 5.0, 0.01) var weight_kg: float = 0.15

@export_group("Electrical & Network Ratings")
@export var jacket_color: Color = Color(0.10, 0.10, 0.13)
@export var rating_label: String = ""
@export var cable_spec_tag: String = ""
@export_range(0.0, 400.0, 0.1) var max_speed_gbps: float = 0.0
@export_range(0.0, 100.0, 0.5) var max_amps: float = 0.0
@export_range(0.0, 10000.0, 10.0) var max_watts: float = 0.0
@export var fiber_polarity: String = ""

@export_group("Economy")
@export_range(0, 10000, 1) var price: int = 10


## Validates whether this cable can bridge port_a and port_b (trying straight and flipped orientations).
## Returns { "result": CompatibilityResult, "flipped": bool }.
func can_bridge_ports(port_a: PortData, port_b: PortData, distance_m: float) -> Dictionary:
	if connector_a == null or connector_b == null:
		return {"result": CompatibilityResult.fail("Cable '%s' is missing connector definitions." % display_name), "flipped": false}
	if port_a == null or port_b == null:
		return {"result": CompatibilityResult.fail("Missing port definition."), "flipped": false}

	var straight_a := connector_a.mates_with_port(port_a)
	var straight_b := connector_b.mates_with_port(port_b)
	if straight_a.ok and straight_b.ok:
		if distance_m > length_m:
			return {
				"result": CompatibilityResult.fail("Cable too short: %.2fm needed, %s is %.2fm." % [distance_m, display_name, length_m]),
				"flipped": false
			}
		return {"result": CompatibilityResult.success(), "flipped": false}

	var flip_a := connector_b.mates_with_port(port_a)
	var flip_b := connector_a.mates_with_port(port_b)
	if flip_a.ok and flip_b.ok:
		if distance_m > length_m:
			return {
				"result": CompatibilityResult.fail("Cable too short: %.2fm needed, %s is %.2fm." % [distance_m, display_name, length_m]),
				"flipped": true
			}
		return {"result": CompatibilityResult.success(), "flipped": true}

	# Pick the clearest human-readable failure reason
	var err_reason := ""
	if not straight_a.ok and not flip_a.ok:
		err_reason = straight_a.reason
	elif not straight_b.ok and not flip_b.ok:
		err_reason = straight_b.reason
	else:
		err_reason = straight_b.reason if straight_a.ok else straight_a.reason
	return {"result": CompatibilityResult.fail(err_reason), "flipped": false}
