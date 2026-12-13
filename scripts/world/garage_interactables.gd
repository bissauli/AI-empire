class_name GarageInteractables
extends Node


class WallOutlet extends StaticBody3D:
	var is_occupied: bool = false
	var connected_rig: Node = null
	var cable_node: Node3D = null
	var cable_port: CablePort

	var _led_mat: StandardMaterial3D

	func _ready() -> void:
		_build_mesh()
		GameEvents.breaker_state_changed.connect(_on_breaker_state_changed)
		_refresh_led()

	func _build_mesh() -> void:
		var col := CollisionShape3D.new()
		var box_shape := BoxShape3D.new()
		box_shape.size = Vector3(0.22, 0.28, 0.08)
		col.shape = box_shape
		add_child(col)

		var plate := MeshInstance3D.new()
		var plate_mesh := BoxMesh.new()
		plate_mesh.size = Vector3(0.16, 0.22, 0.025)
		plate.mesh = plate_mesh
		var plate_mat := StandardMaterial3D.new()
		plate_mat.albedo_color = Color(0.92, 0.92, 0.90)
		plate_mat.roughness = 0.4
		plate.material_override = plate_mat
		add_child(plate)

		var socket_mat := StandardMaterial3D.new()
		socket_mat.albedo_color = Color(0.10, 0.10, 0.12)
		var lower_socket := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.06, 0.045, 0.015)
		lower_socket.mesh = sm
		lower_socket.material_override = socket_mat
		lower_socket.position = Vector3(0.0, -0.045, 0.012)
		add_child(lower_socket)

		cable_port = CablePort.new()
		cable_port.name = "OutletPowerPort"
		cable_port.cable_kind = "power"
		cable_port.port_role = "source"
		cable_port.is_root_source = true
		cable_port.port_label = "Wall Outlet"
		cable_port.owner_device = self
		cable_port.position = Vector3(0.0, 0.035, 0.014)
		add_child(cable_port)

		var led := MeshInstance3D.new()
		var led_mesh := SphereMesh.new()
		led_mesh.radius = 0.011
		led_mesh.height = 0.022
		led.mesh = led_mesh
		_led_mat = StandardMaterial3D.new()
		_led_mat.emission_enabled = true
		led.material_override = _led_mat
		led.position = Vector3(0.045, 0.075, 0.014)
		add_child(led)

	func get_best_open_port(cable_kind: String, _prefer_role: String = "") -> CablePort:
		if cable_kind == "power" and cable_port != null and not cable_port.is_occupied():
			return cable_port
		return null

	func on_cables_changed() -> void:
		is_occupied = cable_port != null and cable_port.is_occupied()
		if cable_port != null:
			cable_port.refresh_led()
			if cable_port.connected_port != null and cable_port.connected_port.owner_device != null:
				var dev := cable_port.connected_port.owner_device
				if dev.has_method("on_cables_changed"):
					dev.on_cables_changed()
		_refresh_led()

	func _on_breaker_state_changed(_tripped: bool, _cur: float, _max: float) -> void:
		_refresh_led()

	func _refresh_led() -> void:
		if _led_mat == null:
			return
		var col: Color
		if GameState.breaker_tripped:
			col = Color(0.95, 0.15, 0.15)
		elif is_occupied:
			col = Color(0.15, 0.95, 0.35)
		else:
			col = Color(0.95, 0.65, 0.15)
		_led_mat.albedo_color = col
		_led_mat.emission = col
		_led_mat.emission_energy_multiplier = 2.0

	func get_interaction_prompt(player: Node) -> String:
		if player != null and player.get("wiring_rig") != null:
			return "[E] Plug Power Cable into Outlet"
		if is_occupied:
			return "Wall Outlet (Connected)"
		return "Wall Outlet (Hold Power Cable & press [E] on PC)"

	func interact(player: Node) -> void:
		if player != null and player.get("wiring_rig") != null:
			var rig: Node = player.get("wiring_rig")
			var parent_node := get_parent() if get_parent() != null else get_tree().current_scene
			connect_rig(rig, parent_node)
		else:
			GameEvents.notification_pushed.emit("Hold a Power Cable and press [E] on a PC first.", "info")

	func connect_rig(rig: Node, cable_scene_parent: Node) -> void:
		if rig == null:
			return
		connected_rig = rig
		is_occupied = true
		rig.set("has_power_cable", true)
		if rig.has_method("recalculate_stats"):
			rig.recalculate_stats()
		_refresh_led()

		if is_instance_valid(cable_node):
			cable_node.queue_free()

		var start_pos := global_position + global_transform.basis.z * 0.04
		var end_pos: Vector3 = start_pos
		if rig.has_method("get_power_port_global_position"):
			end_pos = rig.get_power_port_global_position()
		elif rig is Node3D:
			end_pos = rig.global_position + Vector3(0.0, 0.12, -0.18)

		var cable := GarageInteractables._instantiate_global_class("PowerCable3D", [
			"res://scripts/hardware/power_cable_3d.gd",
			"res://scripts/world/power_cable_3d.gd"
		])
		if cable != null and cable is Node3D:
			cable_scene_parent.add_child(cable)
			if cable.has_method("setup"):
				cable.setup(end_pos, start_pos)
			elif cable.has_method("setup_endpoints"):
				cable.setup_endpoints(end_pos, start_pos)
			elif cable.has_method("connect_points"):
				cable.connect_points(end_pos, start_pos)
			cable_node = cable
		else:
			cable_node = _spawn_fallback_cable(cable_scene_parent, end_pos, start_pos)

		GameEvents.notification_pushed.emit("PC plugged into wall outlet! Press [E] on PC to power on.", "success")

	func _spawn_fallback_cable(parent_node: Node, from_pos: Vector3, to_pos: Vector3) -> Node3D:
		var root := Node3D.new()
		root.name = "PowerCableFallback"
		parent_node.add_child(root)
		var mid := (from_pos + to_pos) * 0.5 + Vector3(0.0, -0.18, 0.0)
		var pts := [from_pos, mid, to_pos]
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.08, 0.08, 0.10)
		mat.roughness = 0.65
		for i in range(pts.size() - 1):
			var a: Vector3 = pts[i]
			var b: Vector3 = pts[i + 1]
			var dist := a.distance_to(b)
			if dist < 0.01:
				continue
			var seg := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.012
			cyl.bottom_radius = 0.012
			cyl.height = dist
			seg.mesh = cyl
			seg.material_override = mat
			root.add_child(seg)
			seg.global_position = (a + b) * 0.5
			seg.look_at(b, Vector3.UP)
			seg.rotate_object_local(Vector3.RIGHT, PI * 0.5)
		return root


class CircuitBreakerBox extends StaticBody3D:
	var _led_mat: StandardMaterial3D
	var _lever_pivot: Node3D

	func _ready() -> void:
		_build_mesh()
		GameEvents.breaker_state_changed.connect(_on_breaker_state_changed)
		_refresh_visuals()

	func _build_mesh() -> void:
		var col := CollisionShape3D.new()
		var box_shape := BoxShape3D.new()
		box_shape.size = Vector3(0.42, 0.58, 0.16)
		col.shape = box_shape
		add_child(col)

		var body := MeshInstance3D.new()
		var body_mesh := BoxMesh.new()
		body_mesh.size = Vector3(0.40, 0.56, 0.12)
		body.mesh = body_mesh
		var body_mat := StandardMaterial3D.new()
		body_mat.albedo_color = Color(0.32, 0.35, 0.39)
		body_mat.metallic = 0.55
		body_mat.roughness = 0.45
		body.material_override = body_mat
		add_child(body)

		var stripe := MeshInstance3D.new()
		var stripe_mesh := BoxMesh.new()
		stripe_mesh.size = Vector3(0.34, 0.06, 0.01)
		stripe.mesh = stripe_mesh
		var stripe_mat := StandardMaterial3D.new()
		stripe_mat.albedo_color = Color(0.92, 0.65, 0.12)
		stripe.material_override = stripe_mat
		stripe.position = Vector3(0.0, 0.19, 0.062)
		add_child(stripe)

		var led := MeshInstance3D.new()
		var led_mesh := SphereMesh.new()
		led_mesh.radius = 0.018
		led_mesh.height = 0.036
		led.mesh = led_mesh
		_led_mat = StandardMaterial3D.new()
		_led_mat.emission_enabled = true
		led.material_override = _led_mat
		led.position = Vector3(0.11, 0.08, 0.068)
		add_child(led)

		_lever_pivot = Node3D.new()
		_lever_pivot.position = Vector3(-0.08, 0.0, 0.065)
		add_child(_lever_pivot)

		var lever := MeshInstance3D.new()
		var lever_mesh := BoxMesh.new()
		lever_mesh.size = Vector3(0.04, 0.14, 0.05)
		lever.mesh = lever_mesh
		var lever_mat := StandardMaterial3D.new()
		lever_mat.albedo_color = Color(0.14, 0.14, 0.16)
		lever.material_override = lever_mat
		lever.position = Vector3(0.0, 0.05, 0.025)
		_lever_pivot.add_child(lever)

	func _on_breaker_state_changed(_tripped: bool, _cur: float, _max: float) -> void:
		_refresh_visuals()

	func _refresh_visuals() -> void:
		if _led_mat == null:
			return
		if GameState.breaker_tripped:
			_led_mat.albedo_color = Color(1.0, 0.15, 0.15)
			_led_mat.emission = Color(1.0, 0.15, 0.15)
			_led_mat.emission_energy_multiplier = 3.0
			_lever_pivot.rotation.x = deg_to_rad(55.0)
		else:
			_led_mat.albedo_color = Color(0.15, 0.95, 0.35)
			_led_mat.emission = Color(0.15, 0.95, 0.35)
			_led_mat.emission_energy_multiplier = 2.0
			_lever_pivot.rotation.x = deg_to_rad(-15.0)

	func get_interaction_prompt(_player: Node) -> String:
		if GameState.breaker_tripped:
			return "[E] Reset Tripped Breaker"
		return "Circuit Breaker (%dW / %dW)" % [int(GameState.circuit_current_watts), int(GameState.circuit_max_watts)]

	func interact(_player: Node) -> void:
		if GameState.breaker_tripped:
			GameState.breaker_tripped = false
			GameEvents.breaker_state_changed.emit(false, GameState.circuit_current_watts, GameState.circuit_max_watts)
			GameEvents.notification_pushed.emit("Breaker reset! Power restored.", "success")
		else:
			GameEvents.notification_pushed.emit("Breaker OK: %dW / %dW" % [int(GameState.circuit_current_watts), int(GameState.circuit_max_watts)], "info")


class GarageDoor extends StaticBody3D:
	var is_open: bool = false

	var _leaf: Node3D
	var _col_shape: CollisionShape3D
	var _open_progress: float = 0.0

	func _ready() -> void:
		_build_mesh()

	func _build_mesh() -> void:
		_col_shape = CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(3.6, 2.55, 0.12)
		_col_shape.shape = box
		_col_shape.position = Vector3(0.0, 1.275, 0.0)
		add_child(_col_shape)

		_leaf = Node3D.new()
		add_child(_leaf)

		var panel_mat := StandardMaterial3D.new()
		panel_mat.albedo_color = Color(0.84, 0.85, 0.87)
		panel_mat.roughness = 0.6

		var trim_mat := StandardMaterial3D.new()
		trim_mat.albedo_color = Color(0.28, 0.30, 0.34)
		trim_mat.metallic = 0.4

		var panel_count := 5
		var panel_h := 2.55 / float(panel_count)
		for i in range(panel_count):
			var panel := MeshInstance3D.new()
			var pm := BoxMesh.new()
			pm.size = Vector3(3.56, panel_h - 0.025, 0.08)
			panel.mesh = pm
			panel.material_override = panel_mat
			panel.position = Vector3(0.0, panel_h * (float(i) + 0.5), 0.0)
			_leaf.add_child(panel)

			var seam := MeshInstance3D.new()
			var sm := BoxMesh.new()
			sm.size = Vector3(3.58, 0.02, 0.09)
			seam.mesh = sm
			seam.material_override = trim_mat
			seam.position = Vector3(0.0, panel_h * float(i), 0.0)
			_leaf.add_child(seam)

		var handle := MeshInstance3D.new()
		var hm := BoxMesh.new()
		hm.size = Vector3(0.28, 0.04, 0.05)
		handle.mesh = hm
		handle.material_override = trim_mat
		handle.position = Vector3(0.0, 0.42, -0.05)
		_leaf.add_child(handle)

	func _process(delta: float) -> void:
		var target := 1.0 if is_open else 0.0
		if not is_equal_approx(_open_progress, target):
			_open_progress = move_toward(_open_progress, target, delta * 1.35)
			var y_lift := _open_progress * 2.45
			_leaf.position.y = y_lift
			_col_shape.position.y = 1.275 + y_lift

	func get_interaction_prompt(_player: Node) -> String:
		return "[E] Close Garage Door" if is_open else "[E] Open Garage Door (Cool Room)"

	func interact(_player: Node) -> void:
		is_open = not is_open
		GameState.garage_door_open = is_open
		if is_open:
			GameEvents.notification_pushed.emit("Garage door opened — outside air cooling the room!", "info")
		else:
			GameEvents.notification_pushed.emit("Garage door closed.", "info")


class DeskMonitor extends StaticBody3D:
	var linked_rig: Node = null

	var _viewport: SubViewport
	var _lbl_model: Label
	var _lbl_smarts: Label
	var _lbl_temp: Label
	var _lbl_cash: Label
	var _lbl_power: Label
	var _refresh_accum: float = 0.0

	func _ready() -> void:
		_build_mesh_and_viewport()
		_refresh_stats()

	func _build_mesh_and_viewport() -> void:
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.76, 0.52, 0.22)
		col.shape = box
		col.position = Vector3(0.0, 0.26, 0.0)
		add_child(col)

		var dark_mat := StandardMaterial3D.new()
		dark_mat.albedo_color = Color(0.11, 0.12, 0.15)
		dark_mat.roughness = 0.45

		var base := MeshInstance3D.new()
		var base_m := BoxMesh.new()
		base_m.size = Vector3(0.24, 0.025, 0.18)
		base.mesh = base_m
		base.material_override = dark_mat
		base.position = Vector3(0.0, 0.012, -0.02)
		add_child(base)

		var neck := MeshInstance3D.new()
		var neck_m := BoxMesh.new()
		neck_m.size = Vector3(0.07, 0.16, 0.05)
		neck.mesh = neck_m
		neck.material_override = dark_mat
		neck.position = Vector3(0.0, 0.09, -0.04)
		add_child(neck)

		var frame := MeshInstance3D.new()
		var frame_m := BoxMesh.new()
		frame_m.size = Vector3(0.74, 0.46, 0.04)
		frame.mesh = frame_m
		frame.material_override = dark_mat
		frame.position = Vector3(0.0, 0.30, 0.0)
		add_child(frame)

		_viewport = SubViewport.new()
		_viewport.size = Vector2i(512, 320)
		_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(_viewport)

		var bg := ColorRect.new()
		bg.color = Color(0.05, 0.08, 0.13)
		bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		_viewport.add_child(bg)

		var margin := MarginContainer.new()
		margin.set_anchors_preset(Control.PRESET_FULL_RECT)
		margin.add_theme_constant_override("margin_left", 20)
		margin.add_theme_constant_override("margin_right", 20)
		margin.add_theme_constant_override("margin_top", 16)
		margin.add_theme_constant_override("margin_bottom", 16)
		_viewport.add_child(margin)

		var vbox := VBoxContainer.new()
		vbox.add_theme_constant_override("separation", 10)
		margin.add_child(vbox)

		var header := Label.new()
		header.text = "AI EMPIRE OS // LIVE TELEMETRY"
		header.add_theme_font_size_override("font_size", 20)
		header.add_theme_color_override("font_color", Color(0.30, 0.85, 1.0))
		vbox.add_child(header)

		var sep := HSeparator.new()
		vbox.add_child(sep)

		_lbl_model = _make_stat_label(vbox, Color(0.92, 0.95, 1.0))
		_lbl_smarts = _make_stat_label(vbox, Color(0.40, 0.95, 0.55))
		_lbl_temp = _make_stat_label(vbox, Color(1.0, 0.72, 0.30))
		_lbl_cash = _make_stat_label(vbox, Color(0.35, 0.95, 0.45))
		_lbl_power = _make_stat_label(vbox, Color(0.80, 0.85, 0.95))

		var hint := Label.new()
		hint.text = "Press [E] to open AI Empire OS"
		hint.add_theme_font_size_override("font_size", 15)
		hint.add_theme_color_override("font_color", Color(0.55, 0.65, 0.78))
		vbox.add_child(hint)

		var screen := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(0.69, 0.41)
		screen.mesh = quad
		var screen_mat := StandardMaterial3D.new()
		screen_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		screen_mat.albedo_texture = _viewport.get_texture()
		screen.material_override = screen_mat
		screen.position = Vector3(0.0, 0.30, 0.022)
		add_child(screen)

	func _make_stat_label(parent_box: VBoxContainer, col: Color) -> Label:
		var lbl := Label.new()
		lbl.add_theme_font_size_override("font_size", 18)
		lbl.add_theme_color_override("font_color", col)
		parent_box.add_child(lbl)
		return lbl

	func _process(delta: float) -> void:
		_refresh_accum += delta
		if _refresh_accum >= 0.25:
			_refresh_accum = 0.0
			_refresh_stats()

	func _refresh_stats() -> void:
		if _lbl_model == null:
			return
		var active_gen := "Autocomplete"
		var best_grade := "-"
		for entry in GameState.leaderboard:
			if entry.get("is_player", false):
				active_gen = str(entry.get("gen", "Autocomplete"))
				best_grade = str(entry.get("grade", "-"))
				break

		var smarts_pct := clampf(GameState.active_rig_tf * 12.5, 0.0, 100.0)
		_lbl_model.text = "Model: %s (Grade: %s)" % [active_gen, best_grade]
		_lbl_smarts.text = "Compute: %.1f TF | RAM: %dGB | Smarts: %d%%" % [
			GameState.active_rig_tf, GameState.active_rig_ram_gb, int(smarts_pct)
		]
		_lbl_temp.text = "Room Temp: %.1f C (Throttle: %d%%)" % [
			GameState.room_temp_c, int(GameState.throttle_factor * 100.0)
		]
		_lbl_cash.text = "Cash: $%.2f (+$%.0f/min)" % [GameState.money, GameState.passive_income_per_min]

		var power_str := "OFF"
		if GameState.breaker_tripped:
			power_str = "BREAKER TRIPPED!"
		elif GameState.active_rig_powered:
			power_str = "ONLINE"
		_lbl_power.text = "Power: %s (%dW / %dW)" % [
			power_str, int(GameState.circuit_current_watts), int(GameState.circuit_max_watts)
		]

	func get_interaction_prompt(_player: Node) -> String:
		return "[E] Open AI Empire OS"

	func interact(_player: Node) -> void:
		GameEvents.os_focus_requested.emit(linked_rig)


static func _instantiate_global_class(target_class: String, fallback_paths: Array[String]) -> Node:
	for entry in ProjectSettings.get_global_class_list():
		if str(entry.get("class", "")) == target_class:
			var script_res := load(str(entry.get("path", "")))
			if script_res != null and script_res.can_instantiate():
				return script_res.new()
	for path in fallback_paths:
		if ResourceLoader.exists(path):
			var script_res := load(path)
			if script_res != null and script_res.can_instantiate():
				return script_res.new()
	return null
