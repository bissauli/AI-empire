class_name PortData
extends Resource

enum Family {
	POWER_AC,
	POWER_DC_INTERNAL,
	NETWORK_COPPER,
	NETWORK_FIBER,
	NETWORK_DAC,
	STORAGE,
	INTERNAL_HEADER,
	VIDEO,
	USB,
	FAN
}

enum Gender {
	FEMALE,
	MALE,
	GENDERLESS
}

enum Role {
	SINK,
	SOURCE,
	BIDIRECTIONAL
}

@export_group("Identity")
@export var id: String = ""
@export var display_name: String = ""
@export var family: Family = Family.POWER_AC
@export var variant: String = ""
@export var gender: Gender = Gender.FEMALE
@export var role: Role = Role.SINK

@export_group("Keying & Latching")
@export var keying_notch: String = "top"
@export_range(0.0, 360.0, 15.0) var keying_angle_deg: float = 0.0
@export var symmetric_flip: bool = false
@export var has_latch_clip: bool = false
@export var has_dust_cap: bool = false
@export var hot_swappable: bool = false
@export var requires_transceiver: bool = false

@export_group("Electrical & Network Specs")
@export_range(0.0, 400.0, 0.1) var max_speed_gbps: float = 0.0
@export_range(0.0, 10000.0, 10.0) var max_power_w: float = 0.0
@export_range(0.0, 100.0, 0.5) var max_amps: float = 0.0
@export_range(0.0, 480.0, 1.0) var voltage_v: float = 0.0
@export var accepts_fiber_polarity: String = ""
@export var is_root_source: bool = false
@export var required_for_boot: bool = false

@export_group("Indicators & Visuals")
@export var has_link_led: bool = false
@export var has_activity_led: bool = false
@export var accent_color: Color = Color(0.95, 0.62, 0.12)


static func family_display_name(f: Family) -> String:
	match f:
		Family.POWER_AC: return "AC Power"
		Family.POWER_DC_INTERNAL: return "Internal DC Power"
		Family.NETWORK_COPPER: return "Copper Ethernet"
		Family.NETWORK_FIBER: return "Optical Fiber"
		Family.NETWORK_DAC: return "Direct Attach Copper (DAC)"
		Family.STORAGE: return "Storage"
		Family.INTERNAL_HEADER: return "Internal Header"
		Family.VIDEO: return "Video"
		Family.USB: return "USB"
		Family.FAN: return "Fan"
		_: return "Port"
