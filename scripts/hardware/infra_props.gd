class_name InfraProps
extends Node


class PowerStripProp extends StaticBody3D:
	var input_port: CablePort
	var output_ports: Array[CablePort] = []
	var _led_mat: StandardMaterial3D

	func _ready() -> void:
		add_to_group("infra_props")
		collision_layer = 3
		collision_mask = 1
		_build_mesh_and_ports()
		GameEvents.breaker_state_changed.connect(_on_breaker_changed)
		on_cables_changed()

	func _build_mesh_and_ports() -> void:
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.46, 0.06, 0.14)
		col.shape = box
		col.position = Vector3(0.0, 0.03, 0.0)
		add_child(col)

		var glb_path := "res://assets/models/prop_power_strip.glb"
		if ResourceLoader.exists(glb_path):
			var sc := ResourceLoader.load(glb_path) as PackedScene
			if sc != null:
				add_child(sc.instantiate())
		else:
			var body_mat := StandardMaterial3D.new()
			body_mat.albedo_color = Color(0.88, 0.88, 0.85)
			body_mat.roughness = 0.48
			var body := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.44, 0.042, 0.11)
			body.mesh = bm
			body.material_override = body_mat
			body.position = Vector3(0.0, 0.021, 0.0)
			add_child(body)

		var led := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(0.025, 0.012, 0.018)
		led.mesh = lm
		_led_mat = StandardMaterial3D.new()
		_led_mat.emission_enabled = true
		led.material_override = _led_mat
		led.position = Vector3(-0.17, 0.045, 0.0)
		add_child(led)

		input_port = CablePort.new()
		input_port.cable_kind = "power"
		input_port.port_role = "sink"
		input_port.port_label = "Strip Power In"
		input_port.owner_device = self
		input_port.position = Vector3(-0.23, 0.025, 0.0)
		input_port.rotation_degrees = Vector3(0.0, -90.0, 0.0)
		add_child(input_port)

		for i in range(4):
			var p := CablePort.new()
			p.cable_kind = "power"
			p.port_role = "source"
			p.port_label = "Strip Outlet %d" % (i + 1)
			p.owner_device = self
			p.position = Vector3(-0.09 + float(i) * 0.085, 0.048, 0.0)
			p.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
			add_child(p)
			output_ports.append(p)

	func is_port_energized(_port: CablePort, visited: Array = []) -> bool:
		if input_port == null:
			return false
		return input_port.is_energized(visited)

	func get_best_open_port(cable_kind: String, prefer_role: String = "") -> CablePort:
		if cable_kind != "power":
			return null
		if prefer_role == "sink":
			return input_port if not input_port.is_occupied() else null
		if prefer_role == "source":
			for p in output_ports:
				if not p.is_occupied():
					return p
			return null
		if not input_port.is_occupied():
			return input_port
		for p in output_ports:
			if not p.is_occupied():
				return p
		return null

	func on_cables_changed() -> void:
		var energized := is_port_energized(null)
		if _led_mat != null:
			var col := Color(0.95, 0.45, 0.10) if energized else Color(0.25, 0.15, 0.12)
			_led_mat.albedo_color = col
			_led_mat.emission = col
			_led_mat.emission_energy_multiplier = 2.0 if energized else 0.2
		for p in output_ports:
			p.refresh_led()
			if p.connected_port != null:
				p.connected_port.refresh_led()
				if p.connected_port.owner_device != null and p.connected_port.owner_device.has_method("on_cables_changed"):
					p.connected_port.owner_device.on_cables_changed()

	func _on_breaker_changed(_tripped: bool, _cur: float, _max: float) -> void:
		on_cables_changed()

	func get_interaction_prompt(player: Node = null) -> String:
		var held: Variant = player.get("held_item") if player != null else null
		if held != null and held.get("spec") != null:
			var spec: Dictionary = held.get("spec")
			if int(spec.get("slot_type", -1)) == PartCatalog.SlotType.CABLE and str(spec.get("cable_kind", "")) == "power":
				var open_p := get_best_open_port("power")
				if open_p != null:
					return "[E] Connect Power Cord to %s" % open_p.port_label
				return "All Power Strip ports occupied"
		var status := "ENERGIZED" if is_port_energized(null) else "UNPOWERED (Plug into Wall Outlet)"
		return "4-Socket Power Strip (%s)" % status


class NetworkRouterProp extends StaticBody3D:
	var lan_ports: Array[CablePort] = []

	func _ready() -> void:
		add_to_group("infra_props")
		collision_layer = 3
		collision_mask = 1
		_build_mesh_and_ports()

	func _build_mesh_and_ports() -> void:
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.36, 0.18, 0.18)
		col.shape = box
		col.position = Vector3(0.0, 0.08, 0.0)
		add_child(col)

		var glb_path := "res://assets/models/prop_garage_router.glb"
		if ResourceLoader.exists(glb_path):
			var sc := ResourceLoader.load(glb_path) as PackedScene
			if sc != null:
				add_child(sc.instantiate())
		else:
			var body_mat := StandardMaterial3D.new()
			body_mat.albedo_color = Color(0.12, 0.14, 0.18)
			body_mat.roughness = 0.45
			var body := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.32, 0.06, 0.16)
			body.mesh = bm
			body.material_override = body_mat
			body.position = Vector3(0.0, 0.03, 0.0)
			add_child(body)

			var ant_mat := StandardMaterial3D.new()
			ant_mat.albedo_color = Color(0.08, 0.09, 0.11)
			for ax in [-0.12, 0.12]:
				var ant := MeshInstance3D.new()
				var am := CylinderMesh.new()
				am.top_radius = 0.007
				am.bottom_radius = 0.011
				am.height = 0.18
				ant.mesh = am
				ant.material_override = ant_mat
				ant.position = Vector3(ax, 0.14, -0.04)
				add_child(ant)

		var led_mat := StandardMaterial3D.new()
		led_mat.albedo_color = Color(0.20, 0.85, 1.0)
		led_mat.emission_enabled = true
		led_mat.emission = Color(0.20, 0.85, 1.0)
		led_mat.emission_energy_multiplier = 2.0
		var strip := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.22, 0.012, 0.006)
		strip.mesh = sm
		strip.material_override = led_mat
		strip.position = Vector3(0.0, 0.04, 0.082)
		add_child(strip)

		for i in range(2):
			var p := CablePort.new()
			p.cable_kind = "network"
			p.port_role = "source"
			p.is_root_source = true
			p.port_label = "Router LAN %d" % (i + 1)
			p.owner_device = self
			p.position = Vector3(-0.055 + float(i) * 0.11, 0.025, 0.086)
			add_child(p)
			lan_ports.append(p)

	func get_best_open_port(cable_kind: String, _prefer_role: String = "") -> CablePort:
		if cable_kind != "network":
			return null
		for p in lan_ports:
			if not p.is_occupied():
				return p
		return null

	func on_cables_changed() -> void:
		for p in lan_ports:
			p.refresh_led()

	func get_interaction_prompt(player: Node = null) -> String:
		var held: Variant = player.get("held_item") if player != null else null
		if held != null and held.get("spec") != null:
			var spec: Dictionary = held.get("spec")
			if int(spec.get("slot_type", -1)) == PartCatalog.SlotType.CABLE and str(spec.get("cable_kind", "")) == "network":
				var open_p := get_best_open_port("network")
				if open_p != null:
					return "[E] Plug Blue Network Cable into %s" % open_p.port_label
				return "Router ports full (Buy a 4-Port Network Switch!)"
		return "Garage Router (Hold Blue Network Cable to connect)"


class NetworkSwitchProp extends StaticBody3D:
	var uplink_port: CablePort
	var output_ports: Array[CablePort] = []
	var _led_mat: StandardMaterial3D

	func _ready() -> void:
		add_to_group("infra_props")
		collision_layer = 3
		collision_mask = 1
		_build_mesh_and_ports()
		on_cables_changed()

	func _build_mesh_and_ports() -> void:
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.36, 0.07, 0.16)
		col.shape = box
		col.position = Vector3(0.0, 0.035, 0.0)
		add_child(col)

		var glb_path := "res://assets/models/prop_net_switch.glb"
		if ResourceLoader.exists(glb_path):
			var sc := ResourceLoader.load(glb_path) as PackedScene
			if sc != null:
				add_child(sc.instantiate())
		else:
			var body_mat := StandardMaterial3D.new()
			body_mat.albedo_color = Color(0.16, 0.20, 0.28)
			body_mat.metallic = 0.45
			body_mat.roughness = 0.42
			var body := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.34, 0.048, 0.14)
			body.mesh = bm
			body.material_override = body_mat
			body.position = Vector3(0.0, 0.024, 0.0)
			add_child(body)

		var led := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(0.022, 0.012, 0.012)
		led.mesh = lm
		_led_mat = StandardMaterial3D.new()
		_led_mat.emission_enabled = true
		led.material_override = _led_mat
		led.position = Vector3(-0.14, 0.050, 0.04)
		add_child(led)

		uplink_port = CablePort.new()
		uplink_port.cable_kind = "network"
		uplink_port.port_role = "sink"
		uplink_port.port_label = "Switch Uplink In"
		uplink_port.owner_device = self
		uplink_port.position = Vector3(-0.175, 0.025, 0.0)
		uplink_port.rotation_degrees = Vector3(0.0, -90.0, 0.0)
		add_child(uplink_port)

		for i in range(4):
			var p := CablePort.new()
			p.cable_kind = "network"
			p.port_role = "source"
			p.port_label = "Switch LAN %d" % (i + 1)
			p.owner_device = self
			p.position = Vector3(-0.08 + float(i) * 0.075, 0.025, 0.076)
			add_child(p)
			output_ports.append(p)

	func is_port_network_linked(_port: CablePort, visited: Array = []) -> bool:
		if uplink_port == null:
			return false
		return uplink_port.is_network_linked(visited)

	func get_best_open_port(cable_kind: String, prefer_role: String = "") -> CablePort:
		if cable_kind != "network":
			return null
		if prefer_role == "sink":
			return uplink_port if not uplink_port.is_occupied() else null
		if prefer_role == "source":
			for p in output_ports:
				if not p.is_occupied():
					return p
			return null
		if not uplink_port.is_occupied():
			return uplink_port
		for p in output_ports:
			if not p.is_occupied():
				return p
		return null

	func on_cables_changed() -> void:
		var linked := is_port_network_linked(null)
		if _led_mat != null:
			var col := Color(0.20, 0.88, 1.0) if linked else Color(0.20, 0.25, 0.30)
			_led_mat.albedo_color = col
			_led_mat.emission = col
			_led_mat.emission_energy_multiplier = 2.0 if linked else 0.2
		for p in output_ports:
			p.refresh_led()
			if p.connected_port != null:
				p.connected_port.refresh_led()
				if p.connected_port.owner_device != null and p.connected_port.owner_device.has_method("on_cables_changed"):
					p.connected_port.owner_device.on_cables_changed()

	func get_interaction_prompt(player: Node = null) -> String:
		var held: Variant = player.get("held_item") if player != null else null
		if held != null and held.get("spec") != null:
			var spec: Dictionary = held.get("spec")
			if int(spec.get("slot_type", -1)) == PartCatalog.SlotType.CABLE and str(spec.get("cable_kind", "")) == "network":
				var open_p := get_best_open_port("network")
				if open_p != null:
					return "[E] Connect Network Cable to %s" % open_p.port_label
				return "All Network Switch ports occupied"
		var status := "ONLINE" if is_port_network_linked(null) else "NO UPLINK (Connect to Router)"
		return "4-Port Network Switch (%s)" % status
