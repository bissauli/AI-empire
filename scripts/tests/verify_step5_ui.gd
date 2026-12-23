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


func _has_key(action: StringName, code: Key, ctrl: bool = false, shift: bool = false) -> bool:
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			var key := event as InputEventKey
			var actual := key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
			if actual == code and key.ctrl_pressed == ctrl and key.shift_pressed == shift and not key.alt_pressed:
				return true
	return false


func _check_custom_bindings(stage: String) -> void:
	_assert(_has_key(&"build_inspect", KEY_G) and not _has_key(&"build_inspect", KEY_F), "Custom Inspect binding survives " + stage)
	_assert(_has_key(&"build_redo", KEY_Z, true, true), "Secondary Ctrl+Shift+Z redo survives " + stage)


func _run() -> void:
	# 1. Localization
	Loc.ensure_loaded()
	_assert(TranslationServer.get_locale() == "en", "Default locale is 'en'")
	var title_txt := Loc.t("DIAG_TITLE")
	_assert(title_txt == "SYSTEM DIAGNOSTICS", "Loc.t resolves DIAG_TITLE in English (got '%s')" % title_txt)

	# 2. Theme
	var theme := ResourceLoader.load("res://resources/ui/ai_empire_theme.tres") as Theme
	_assert(theme != null, "ai_empire_theme.tres loads as Theme")

	# 3. Editable VSHUD .tscn + cable meter + tooltip + tray filter + toast dedup/cap
	var hud := VSHUD.create_instance()
	get_tree().root.add_child(hud)
	await get_tree().process_frame

	hud.set_cable_meter(true, 1.25, 2.0, true, "AC Power", false, 0.625)
	_assert(hud._cable_meter_panel != null and hud._cable_meter_panel.visible, "VSHUD CableMeterPanel visible when active")
	_assert(hud._cable_len_lbl.text.find("1.25") != -1 and hud._cable_len_lbl.text.find("0.75") != -1, "Cable meter shows used & remaining length")
	hud.set_cable_meter(false)
	_assert(not hud._cable_meter_panel.visible, "VSHUD CableMeterPanel hides when inactive")

	hud.set_hover_tooltip(true, "Apex 40", "GPU · 450W", "Loose", "")
	_assert(hud._tooltip_panel != null and hud._tooltip_panel.visible, "VSHUD HoverTooltipPanel visible")
	hud.set_hover_tooltip(false)
	_assert(not hud._tooltip_panel.visible, "VSHUD HoverTooltipPanel hides")

	# Tray filter test using VerticalSliceScene
	var vs_packed := ResourceLoader.load("res://scenes/vertical_slice.tscn") as PackedScene
	_assert(vs_packed != null, "Load vertical_slice.tscn")
	var vs := vs_packed.instantiate() as VerticalSliceScene
	get_tree().root.add_child(vs)
	await get_tree().process_frame
	await get_tree().process_frame
	_assert(vs.hud != null and vs.diagnostics_panel != null and vs.pause_menu != null and vs.tutorial_overlay != null, "VerticalSliceScene wired VSHUD, DiagnosticsPanel, PauseMenu, TutorialOverlay")

	var tray_actors: Array[VSPartActor] = [vs.server_actor, vs.gpu_actor]
	vs.hud.set_bench_parts(tray_actors, null, vs.rack_actor)
	vs.hud.set_tray_filter("", "all", false)
	_assert(vs.hud.get_visible_bench_part_ids().size() == 2, "Tray shows 2 parts unfiltered")
	vs.hud.set_tray_filter("apex", "all", false)
	_assert(vs.hud.get_visible_bench_part_ids() == ["gpu_varro_apex40"], "Tray search filters to Apex 40")
	vs.hud.set_tray_filter("", "all", true)
	_assert(vs.hud.get_visible_bench_part_ids() == ["server_node_4u_gpu"], "Tray Compatible Only against Rack filters to 4U Server")
	vs.hud.set_tray_filter("", "all", false)

	# Toast deduplication & cap
	GameEvents.notification_pushed.emit("Toast A", "info")
	GameEvents.notification_pushed.emit("Toast A", "info") # deduplicated
	_assert(vs.hud.get_toast_count() == 1, "Duplicate toast within 600ms deduplicated")
	for i in range(6):
		GameEvents.notification_pushed.emit("Toast %d" % i, "info")
	_assert(vs.hud.get_toast_count() == 4, "Toast stack capped at 4")

	# 4. Input Rebinding + Persistence + Reset
	var tmp_bind := "user://test_step5_bindings.cfg"
	BuildInput.ensure_default_actions()
	_assert(BuildInput.get_action_key_label(&"build_inspect") == "F", "Default build_inspect label is F")
	BuildInput.rebind_action_key(&"build_inspect", KEY_G, false, false, false, tmp_bind)
	_assert(BuildInput.get_action_key_label(&"build_inspect") == "G", "Rebound build_inspect label is G")
	BuildInput.ensure_default_actions()
	_check_custom_bindings("initialization")
	_assert(BuildInput.load_user_bindings(tmp_bind), "Reload saved bindings")
	_check_custom_bindings("bindings reload")
	BuildInput.reset_to_defaults(tmp_bind)
	_assert(BuildInput.get_action_key_label(&"build_inspect") == "F", "Reset restores build_inspect label to F")
	_assert(BuildInput.load_user_bindings(tmp_bind) == false, "Reset removed temp bindings file")

	# Traverse the real tray button signal and both cancel transitions.
	var ctrl := vs.controller
	ctrl.enter_inspect_actor(vs.rack_actor)
	var coil := vs.cable_actors[0]
	vs.hud.set_tray_filter(coil.cable_data.id, "cable", false)
	var tray := vs.hud.get_node("Root/InspectBottomBar/VBox/Scroll/InspectTrayBox") as HBoxContainer
	var button := tray.get_child(0) as Button if tray.get_child_count() == 1 else null
	_assert(button != null, "Cable search renders a single selectable button")
	if button != null:
		button.pressed.emit()
	_assert(ctrl.carried_cable == coil, "Pressing the cable button picks up the matching coil")
	ctrl._handle_cancel()
	_assert(ctrl.carried_cable == null and ctrl.ism.is_inspecting(), "First cancel returns the coil and stays in Inspect")
	ctrl._handle_cancel()
	_assert(not ctrl.ism.is_inspecting() and ctrl.ism.current_state == InteractionStateMachine.State.IDLE, "Second cancel returns to idle")
	_assert(tray.get_child_count() == 0 and vs.hud.get_visible_bench_part_ids().is_empty(), "Leaving Inspect clears all tray entries")
	vs.hud.set_tray_filter("", "all", false)

	# 5. Diagnostics and tutorial use the same live build, without writing player preferences.
	var diag_before := vs.diagnostics_panel.refresh(vs.build_root, vs.connection_graph, [vs.server_actor.model])
	_assert((diag_before["issues"] as Array).size() > 0, "DiagnosticsPanel reports issues before server is installed/wired")
	var tut := vs.tutorial_overlay
	tut.bind_settings(null)
	tut.start_tutorial(true)
	_assert(tut.get_current_step() == 0, "Tutorial starts at step 0")
	ctrl.held.pick_up_actor(vs.server_actor, ctrl.hold_point, ctrl.feel, ctrl, ctrl.ism)
	_assert(ctrl.held.carried_actor == vs.server_actor and tut.get_current_step() == 1, "Picking up the server advances the tutorial")
	ctrl.enter_inspect_actor(vs.rack_actor)
	_assert(ctrl.ism.is_inspecting() and tut.get_current_step() == 2, "Inspecting the rack advances the tutorial")
	_assert(ctrl.install_actor_into_slot(vs.rack_actor, "u_9", vs.server_actor).ok, "Install server in rack")
	_assert(tut.get_current_step() == 3, "Mounting the server advances the tutorial")
	_assert(ctrl.ism.current_state == InteractionStateMachine.State.INSPECTING and ctrl.carried_actor == null, "Mounting releases the hand while keeping Inspect")
	ctrl._toggle_actor_panel(vs.server_actor)
	_assert(ctrl.install_actor_into_slot(vs.server_actor, "gpu_0", vs.gpu_actor).ok, "Install GPU in server")
	_assert(ctrl.connect_ports_with_cable(vs.wall_ports[0], vs.rack_actor.ports["rack_ac_in"], vs.cable_actors[0]).ok, "Connect wall to rack")
	_assert(tut.get_current_step() == 3, "Wall connection alone cannot finish wiring")
	_assert(ctrl.connect_ports_with_cable(vs.rack_actor.ports["rack_pdu_out_0"], vs.server_actor.ports["psu_ac_in"], vs.cable_actors[1]).ok, "Connect rack to server")
	_assert(tut.get_current_step() == 4 and not tut.is_completed(), "Cabling advances to the power step")
	ctrl._toggle_actor_panel(vs.server_actor)
	ctrl._toggle_actor_power(vs.server_actor)
	_assert(vs.server_actor.model.is_powered and tut.is_completed(), "Powering the server completes the tutorial")
	_assert(ctrl._checklist_flags[3], "Power checklist follows startup")
	ctrl._toggle_actor_power(vs.server_actor)
	_assert(not ctrl._checklist_flags[3], "Checklist follows shutdown")
	ctrl._toggle_actor_power(vs.server_actor)
	for edge in vs.connection_graph.edges:
		edge.min_bend_violated = false
	var diag_after := vs.diagnostics_panel.refresh(vs.build_root, vs.connection_graph, [])
	_assert((diag_after["issues"] as Array).is_empty(), "DiagnosticsPanel reports 0 issues when wired & powered (got %s)" % str(diag_after["issues"]))
	_assert(int(diag_after["connection_count"]) == 2, "DiagnosticsPanel reports 2 active connections")

	# 6. PlayerSettings persistence
	var tmp_prefs := "user://test_step5_prefs.cfg"
	var ps := PlayerSettings.new()
	ps.mouse_sensitivity = 0.0044
	ps.graphics_quality = 2
	ps.master_volume = 0.45
	ps.tutorial_completed = true
	_assert(ps.save_settings(tmp_prefs) == OK, "PlayerSettings saved to temp file")
	var ps2 := PlayerSettings.new()
	_assert(ps2.load_settings(tmp_prefs), "PlayerSettings loaded from temp file")
	_assert(is_equal_approx(ps2.mouse_sensitivity, 0.0044) and ps2.graphics_quality == 2 and is_equal_approx(ps2.master_volume, 0.45) and ps2.tutorial_completed, "PlayerSettings round-trip matches")
	if FileAccess.file_exists(tmp_prefs):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_prefs))

	# 7. Tutorial replay and skip
	tut.replay_tutorial()
	_assert(not tut.is_completed() and tut.get_current_step() == 0, "Tutorial replay resets to step 0")
	tut.skip_tutorial()
	_assert(tut.is_completed(), "Tutorial skip marks completed")

	# 8. CableLabScene boots cleanly with new UI
	var cl_packed := ResourceLoader.load("res://scenes/cable_lab.tscn") as PackedScene
	_assert(cl_packed != null, "Load cable_lab.tscn")
	var cl := cl_packed.instantiate() as CableLabScene
	get_tree().root.add_child(cl)
	await get_tree().process_frame
	_assert(cl.hud != null and cl.diagnostics_panel != null and cl.pause_menu != null, "CableLabScene wired VSHUD, DiagnosticsPanel, PauseMenu")

	vs.queue_free()
	cl.queue_free()
	hud.queue_free()
	_finish()


func _finish() -> void:
	for line in _lines:
		print(line)
	print("TOTAL FAILURES: %d" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)
