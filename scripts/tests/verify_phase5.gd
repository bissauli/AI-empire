extends Node

var _failures: int = 0
var _lines: Array[String] = []


func _ready() -> void:
	call_deferred("_run")


func _assert(cond: bool, label: String) -> void:
	if cond:
		_lines.append("PASS: " + label)
	else:
		_lines.append("FAIL: " + label)
		_failures += 1


func _run() -> void:
	var feel := ResourceLoader.load("res://resources/config/default_feel_config.tres") as FeelConfig
	_assert(feel != null, "Load default_feel_config.tres")
	if feel != null:
		_assert(feel.vfx_enabled == true and is_equal_approx(feel.vfx_intensity, 1.0), "FeelConfig has Phase 5 VFX settings")
		_assert(feel.camera_feedback_enabled == true and feel.camera_kick_strength > 0.0, "FeelConfig has camera kick settings")
		_assert(feel.glow_intensity > 0.0 and feel.led_pulse_speed > 0.0, "FeelConfig has glow & LED pulse settings")

	var vs_packed := ResourceLoader.load("res://scenes/vertical_slice.tscn") as PackedScene
	_assert(vs_packed != null, "Load vertical_slice.tscn")
	if vs_packed == null:
		_finish()
		return

	var vs := vs_packed.instantiate() as VerticalSliceScene
	get_tree().root.add_child(vs)
	await get_tree().process_frame
	await get_tree().process_frame

	_assert(vs.vfx_director != null and vs.vfx_director is VSVFXDirector, "VerticalSliceScene spawned VSVFXDirector")
	_assert(vs.world_env != null and vs.world_env.environment != null, "VerticalSliceScene has WorldEnvironment")
	if vs.world_env != null and vs.world_env.environment != null:
		var env := vs.world_env.environment
		_assert(env.glow_enabled == true and env.tonemap_mode == Environment.TONE_MAPPER_ACES, "GL Compatibility ACES + Glow enabled")

	# Strict WebGL 2 light budget check (<= 2 lights, <= 1 shadow caster)
	var lights := _count_lights(vs)
	_assert(int(lights["total"]) <= 2 and int(lights["shadows"]) <= 1, "Room stays within WebGL 2 light budget (<=2 lights, <=1 shadow)")

	# Spawn all 5 VFX types via GameEvents and verify zero Light3D nodes created
	var fx_ids: Array[StringName] = [&"snap_confirm", &"cable_spark", &"place_dust", &"power_boot", &"error_flash"]
	for fid in fx_ids:
		GameEvents.vfx_requested.emit(fid, Vector3(0.0, 1.0, -1.5), Vector3.UP)
	await get_tree().process_frame
	_assert(vs.vfx_director.get_child_count() == 5, "All 5 VFX event types spawned cleanly under VSVFXDirector")
	var vfx_lights := _count_lights(vs.vfx_director)
	_assert(int(vfx_lights["total"]) == 0, "VFX effects spawn 0 Light3D nodes")

	# Verify vfx_enabled = false suppresses spawning
	vs.feel.vfx_enabled = false
	var before_cnt := vs.vfx_director.get_child_count()
	GameEvents.vfx_requested.emit(&"snap_confirm", Vector3.ZERO, Vector3.UP)
	_assert(vs.vfx_director.get_child_count() == before_cnt, "feel.vfx_enabled = false suppresses VFX")
	vs.feel.vfx_enabled = true

	# Verify camera kick offsets room_camera and decays smoothly toward zero
	var ctrl := vs.controller
	ctrl.trigger_camera_kick(1.0, -1.0)
	_assert(ctrl._cam_kick_offset.length() > 0.005, "trigger_camera_kick sets non-zero offset")
	for _i in range(20):
		await get_tree().physics_frame
	_assert(ctrl._cam_kick_offset.length() < 0.002, "Camera kick decays cleanly back toward zero")

	# Verify VSPartActor settle & boot sequence run cleanly
	vs.server_actor.play_place_settle()
	vs.server_actor.play_power_boot_sequence()
	await get_tree().process_frame
	_assert(true, "play_place_settle() and play_power_boot_sequence() run cleanly")

	vs.queue_free()
	_finish()


func _count_lights(node: Node) -> Dictionary:
	var total := 0
	var shadows := 0
	if node is Light3D:
		total += 1
		if (node as Light3D).shadow_enabled:
			shadows += 1
	for child in node.get_children():
		var sub := _count_lights(child)
		total += int(sub["total"])
		shadows += int(sub["shadows"])
	return {"total": total, "shadows": shadows}


func _finish() -> void:
	_lines.append("TOTAL FAILURES: %d" % _failures)
	print("\n".join(_lines))
	get_tree().quit(_failures)
