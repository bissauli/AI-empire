class_name FeelConfig
extends Resource

enum EaseCurve {
	CUBIC,
	BACK,
	QUINT,
	EXPO
}

@export_group("Snapping & Magnetics")
@export_range(0.05, 0.60, 0.01) var snap_pull_radius_small_m: float = 0.18
@export_range(0.05, 0.80, 0.01) var snap_pull_radius_rack_m: float = 0.28
@export_range(0.04, 0.40, 0.01) var snap_pull_radius_port_m: float = 0.14
@export_range(12.0, 120.0, 1.0) var inspect_snap_screen_px: float = 48.0
@export var snap_ease_curve: EaseCurve = EaseCurve.CUBIC
@export_range(0.0, 1.0, 0.05) var rotation_assist_strength: float = 0.85

@export_group("Animation Durations (seconds)")
@export_range(0.05, 0.25, 0.005) var snap_slide_duration_s: float = 0.14
@export_range(0.01, 0.10, 0.005) var snap_settle_duration_s: float = 0.04
@export_range(0.03, 0.20, 0.005) var rotate_ease_duration_s: float = 0.09
@export_range(0.10, 0.50, 0.01) var camera_blend_duration_s: float = 0.25
@export_range(0.10, 0.50, 0.01) var panel_slide_duration_s: float = 0.24
@export_range(0.05, 0.30, 0.01) var error_shake_duration_s: float = 0.15
@export_range(0.001, 0.010, 0.0005) var error_shake_amplitude_m: float = 0.004

@export_group("Camera & Controls")
@export_range(60.0, 95.0, 1.0) var room_fov_deg: float = 74.0
@export_range(40.0, 75.0, 1.0) var inspect_fov_deg: float = 56.0
@export_range(0.0005, 0.010, 0.0001) var room_mouse_sensitivity: float = 0.0022
@export_range(0.001, 0.020, 0.0005) var inspect_orbit_sensitivity: float = 0.006
@export_range(15.0, 90.0, 15.0) var rotate_step_deg: float = 90.0
@export_range(5.0, 45.0, 5.0) var rotate_fine_step_deg: float = 15.0

@export_group("Safety & Undo")
@export_range(10, 200, 5) var undo_stack_depth: int = 50
@export var world_min_y: float = -1.0
@export_range(0.02, 0.20, 0.01) var hover_sfx_cooldown_s: float = 0.06

@export_group("Juice & Feedback")
@export var vfx_enabled: bool = true
@export_range(0.0, 2.0, 0.05) var vfx_intensity: float = 1.0
@export var camera_feedback_enabled: bool = true
@export_range(0.0, 0.04, 0.002) var camera_kick_strength: float = 0.012
@export_range(0.03, 0.25, 0.01) var pickup_lift_duration_s: float = 0.10
@export_range(0.04, 0.25, 0.01) var place_settle_duration_s: float = 0.11
@export_range(0.5, 6.0, 0.1) var led_pulse_speed: float = 2.6
@export_range(0.0, 1.2, 0.05) var glow_intensity: float = 0.35

@export_group("Cables & Ports (Phase 5B)")
@export var cable_assisted_mode: bool = true
@export_range(0.05, 0.50, 0.01) var cable_overstretch_unplug_margin_m: float = 0.15
@export_range(0.01, 0.12, 0.01) var rack_channel_clearance_m: float = 0.04
@export_range(1, 20, 1) var cable_max_active_sims: int = 6
@export var cable_web_quality_mode: bool = false
@export var cable_bend_warning_enabled: bool = true


func get_snap_transition_type() -> Tween.TransitionType:
	match snap_ease_curve:
		EaseCurve.BACK: return Tween.TRANS_BACK
		EaseCurve.QUINT: return Tween.TRANS_QUINT
		EaseCurve.EXPO: return Tween.TRANS_EXPO
		_: return Tween.TRANS_CUBIC
