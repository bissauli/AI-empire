class_name ConnectorData
extends Resource

@export_group("Identity")
@export var id: String = ""
@export var display_name: String = ""
@export var family: PortData.Family = PortData.Family.POWER_AC
@export var variant: String = ""
@export var gender: PortData.Gender = PortData.Gender.MALE
@export var accepted_port_variants: Array[String] = []

@export_group("Physical & Keying")
@export var plug_size_m: Vector3 = Vector3(0.026, 0.020, 0.038)
@export var keying_notch: String = "top"
@export var symmetric_flip: bool = false
@export var has_latch_clip: bool = false
@export_range(0.0, 1.0, 0.05) var insertion_force: float = 0.4
@export var has_dust_cap: bool = false

@export_group("Visuals")
@export_file("*.glb", "*.tscn", "*.scn") var plug_scene_path: String = ""
@export var plug_color: Color = Color(0.14, 0.15, 0.18)
@export var accent_color: Color = Color(0.95, 0.62, 0.12)


## Checks whether this cable-end connector physically mates with the target PortData.
func mates_with_port(port: PortData) -> CompatibilityResult:
	if port == null:
		return CompatibilityResult.fail("Missing target port definition.")

	if gender != PortData.Gender.GENDERLESS and port.gender != PortData.Gender.GENDERLESS:
		if gender == port.gender:
			var g_label := "male" if gender == PortData.Gender.MALE else "female"
			return CompatibilityResult.fail(
				"Gender mismatch: %s and %s are both %s." % [display_name, port.display_name, g_label]
			)

	if not accepted_port_variants.has(port.variant):
		if family != port.family:
			return CompatibilityResult.fail(
				"This connector is %s, but port '%s' requires %s." % [
					display_name,
					port.display_name,
					PortData.family_display_name(port.family)
				]
			)
		return CompatibilityResult.fail(
			"Incompatible plug: %s does not fit %s." % [display_name, port.display_name]
		)

	return CompatibilityResult.success()
