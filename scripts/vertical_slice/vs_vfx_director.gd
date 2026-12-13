class_name VSVFXDirector
extends Node3D

var feel: FeelConfig = null


func _ready() -> void:
	if GameEvents != null and not GameEvents.vfx_requested.is_connected(_on_vfx_requested):
		GameEvents.vfx_requested.connect(_on_vfx_requested)


func _on_vfx_requested(effect_id: StringName, world_pos: Vector3, normal: Vector3) -> void:
	spawn_effect(effect_id, world_pos, normal)


## Spawns a lightweight, WebGL 2-safe particle + ring pulse effect (zero Light3D nodes).
func spawn_effect(effect_id: StringName, world_pos: Vector3, normal: Vector3 = Vector3.UP) -> Node3D:
	if feel != null and (not feel.vfx_enabled or feel.vfx_intensity <= 0.001):
		return null

	var intensity := feel.vfx_intensity if feel != null else 1.0
	var fx_root := Node3D.new()
	fx_root.name = "VFX_" + String(effect_id)
	add_child(fx_root)
	fx_root.global_position = world_pos

	var col := Color(0.28, 0.96, 0.85)
	var start_r := 0.04
	var end_r := 0.16
	var motes := 8
	var duration := 0.28
	var speed := 1.1

	match effect_id:
		&"snap_confirm":
			col = Color(0.25, 0.98, 0.65)
			start_r = 0.04
			end_r = 0.17
			motes = 8
			duration = 0.28
		&"cable_spark":
			col = Color(1.0, 0.72, 0.20)
			start_r = 0.02
			end_r = 0.10
			motes = 6
			duration = 0.24
			speed = 1.4
		&"place_dust":
			col = Color(0.84, 0.88, 0.94)
			start_r = 0.05
			end_r = 0.20
			motes = 6
			duration = 0.30
			speed = 0.75
		&"power_boot":
			col = Color(0.24, 1.0, 0.45)
			start_r = 0.02
			end_r = 0.14
			motes = 8
			duration = 0.35
			speed = 0.9
		&"error_flash":
			col = Color(1.0, 0.26, 0.26)
			start_r = 0.04
			end_r = 0.15
			motes = 4
			duration = 0.24
			speed = 0.8

	_spawn_ring_pulse(fx_root, col, start_r, end_r * clampf(intensity, 0.5, 1.5), duration, normal)
	_spawn_cpu_sparks(fx_root, col, maxi(2, int(round(float(motes) * clampf(intensity, 0.4, 1.6)))), speed * clampf(intensity, 0.5, 1.5), duration)

	if is_inside_tree():
		var tw := create_tween()
		tw.tween_interval(duration + 0.15)
		tw.tween_callback(fx_root.queue_free)
	return fx_root


func _spawn_ring_pulse(
	parent: Node3D,
	col: Color,
	start_r: float,
	end_r: float,
	duration: float,
	normal: Vector3
) -> void:
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = start_r * 0.82
	tm.outer_radius = start_r
	tm.rings = 16
	tm.ring_segments = 6
	ring.mesh = tm

	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(col.r, col.g, col.b, 0.82)
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 1.35
	ring.material_override = mat

	var n := normal.normalized() if normal.length_squared() > 0.001 else Vector3.UP
	if absf(n.dot(Vector3.UP)) < 0.95:
		ring.look_at_from_position(Vector3.ZERO, n, Vector3.UP)
		ring.rotate_x(PI * 0.5)

	parent.add_child(ring)

	if is_inside_tree():
		var scale_ratio := end_r / maxf(start_r, 0.01)
		var tw := create_tween()
		tw.set_parallel(true)
		tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(ring, "scale", Vector3(scale_ratio, scale_ratio, scale_ratio), duration)
		tw.tween_property(mat, "albedo_color:a", 0.0, duration)


func _spawn_cpu_sparks(parent: Node3D, col: Color, amount: int, speed: float, duration: float) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = amount
	p.lifetime = duration
	p.direction = Vector3.UP
	p.spread = 85.0
	p.initial_velocity_min = speed * 0.55
	p.initial_velocity_max = speed
	p.gravity = Vector3(0.0, -3.2, 0.0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.2

	var qm := BoxMesh.new()
	qm.size = Vector3(0.010, 0.010, 0.010)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 1.4
	qm.material = mat
	p.mesh = qm

	parent.add_child(p)
	p.emitting = true
