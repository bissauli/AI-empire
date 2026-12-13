class_name PartSoundProfile
extends Resource

enum WeightClass {
	SMALL,
	MEDIUM,
	HEAVY
}

@export var weight_class: WeightClass = WeightClass.MEDIUM
@export var pickup_event: StringName = &"pickup_medium"
@export var place_event: StringName = &"place_surface"
@export var snap_event: StringName = &"part_snap_medium"
@export var remove_event: StringName = &"part_remove"
@export var fan_loop_event: StringName = &""
@export_range(0.5, 1.5, 0.01) var pitch_scale: float = 1.0
