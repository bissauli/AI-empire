class_name PartData
extends Resource

enum Category {
	RACK,
	CHASSIS,
	MOTHERBOARD,
	CPU,
	CPU_COOLER,
	RAM,
	STORAGE,
	GPU,
	PSU,
	FAN,
	CABLE,
	INFRA,
	COOLING_PROP,
	TOOL,
	OTHER
}

@export_group("Identity")
@export var id: String = ""
@export var display_name: String = ""
@export var category: Category = Category.OTHER
@export_multiline var description: String = ""
@export var tier: int = 1
@export var price: int = 0

@export_group("Physical & Rack Sizing")
## Size in rack units (U) for rack-mountable gear, or slot width (e.g., 2-slot GPU).
@export_range(0, 48, 1) var size_u: int = 1
## Total rack unit capacity if this part is a rack (0 for non-rack parts).
@export_range(0, 60, 1) var rack_unit_capacity: int = 0
## Standard EIA-310 1U height in meters (44.45 mm).
@export_range(0.01, 0.20, 0.0001) var rack_u_height_m: float = 0.04445
## Local origin offset of U1 bottom center inside a rack.
@export var rack_u1_offset: Vector3 = Vector3(0.0, 0.08, 0.0)
## Tags accepted into this rack's U-bays (used when rack_unit_capacity > 0).
@export var rack_accepted_tags: Array[String] = []
## Physical footprint bounds (meters) used for placement overlap checks and grey-box visuals.
@export var bounds_size: Vector3 = Vector3(0.20, 0.10, 0.20)
@export var bounds_offset: Vector3 = Vector3.ZERO
## Whether this part can be placed onto floors, workbenches, or shelves in Room Mode.
@export var placeable_on_surface: bool = true
## Whether this part is an inspectable container (PC case, server chassis, rack).
@export var is_container: bool = false
## Whether this container has a removable access panel that must be opened for internal slots.
@export var has_access_panel: bool = false

@export_group("Power & Thermals")
@export var power_draw_w: float = 0.0
@export var power_capacity_w: float = 0.0
@export var heat_w: float = 0.0
@export var cooling_power: float = 0.0
@export var compute_tf: float = 0.0
@export var ram_gb: int = 0

@export_group("Compatibility & Structure")
## Tags describing what slots accept this part (e.g., ["gpu", "pcie_x16"], ["rack_mountable", "server_chassis"]).
@export var compatibility_tags: Array[String] = []
## Optional tags that the parent container must have for this part to be installed.
@export var required_host_tags: Array[String] = []
## Explicit named slots provided by this part (motherboard sockets, chassis PCIe bays, etc.).
@export var provided_slots: Array[SlotDef] = []
## Cable connectors / ports mounted on this part.
@export var connectors: Array[ConnectorDef] = []

@export_group("Cable Properties")
@export var cable_kind: ConnectorDef.Kind = ConnectorDef.Kind.POWER
@export var cable_max_length_m: float = 2.6
@export var cable_data: CableData = null

@export_group("Visuals & Audio")
@export var visual_scene: PackedScene = null
@export_file("*.glb", "*.tscn", "*.scn") var visual_scene_path: String = ""
## When true, VSPartActor instantiates visual_scene / visual_scene_path and reads SOCK_*, PORT_*, PANEL_*, LED_*, FAN_*, COL_* nodes automatically.
@export var use_glb_visual: bool = false
@export var base_color: Color = Color(0.22, 0.24, 0.28)
@export var accent_color: Color = Color(0.25, 0.80, 1.0)
@export var sound_profile: PartSoundProfile = null


func has_tag(tag: String) -> bool:
	return compatibility_tags.has(tag)


func has_any_tag(tags: Array[String]) -> bool:
	for t in tags:
		if compatibility_tags.has(t):
			return true
	return false


func is_rack() -> bool:
	return rack_unit_capacity > 0


func is_cable() -> bool:
	return category == Category.CABLE


func get_slot_def(slot_id: String) -> SlotDef:
	for sd in provided_slots:
		if sd != null and sd.slot_id == slot_id:
			return sd
	return null


func get_connector_def(connector_id: String) -> ConnectorDef:
	for cd in connectors:
		if cd != null and cd.connector_id == connector_id:
			return cd
	return null


func get_effective_visual_scene() -> PackedScene:
	if visual_scene != null:
		return visual_scene
	if visual_scene_path != "" and ResourceLoader.exists(visual_scene_path):
		return ResourceLoader.load(visual_scene_path) as PackedScene
	return null


func get_category_name() -> String:
	match category:
		Category.RACK: return "Server Rack"
		Category.CHASSIS: return "Chassis"
		Category.MOTHERBOARD: return "Motherboard"
		Category.CPU: return "CPU"
		Category.CPU_COOLER: return "CPU Cooler"
		Category.RAM: return "RAM"
		Category.STORAGE: return "Storage"
		Category.GPU: return "GPU"
		Category.PSU: return "PSU"
		Category.FAN: return "Fan"
		Category.CABLE: return "Cable"
		Category.INFRA: return "Infrastructure"
		Category.COOLING_PROP: return "Cooling"
		Category.TOOL: return "Tool"
		_: return "Part"
