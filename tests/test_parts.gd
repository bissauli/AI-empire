extends "res://tests/scene_suite.gd"
## Every model against its real-world size, its seats and connectors, and the cable routes.

## category -> smallest and largest real size in millimetres (x, y, z as modelled), brackets and plugs included.
const REAL_MM := {
	"mobo": [Vector3(304, 20, 243), Vector3(308, 45, 252)], "cpu": [Vector3(37, 4, 37), Vector3(41, 6, 41)],
	"cooler": [Vector3(88, 50, 70), Vector3(130, 170, 135)], "ram": [Vector3(133, 29, 3), Vector3(134, 47, 11)],
	"ssd": [Vector3(21, 6, 78), Vector3(71, 12, 102)], "gpu": [Vector3(38, 110, 170), Vector3(72, 155, 340)],
	"psu": [Vector3(149, 85, 139), Vector3(152, 90, 153)], "fan": [Vector3(119, 119, 25), Vector3(121, 122, 28)], "case": [Vector3(210, 430, 380), Vector3(250, 500, 450)],
	"switch": [Vector3(482, 43, 250), Vector3(484, 45, 300)], "node": [Vector3(482, 43, 600), Vector3(484, 180, 820)],
	"accel": [Vector3(38, 100, 265), Vector3(47, 125, 290)],
}
const MAX_TRIANGLES := 75000 ## Seen from up close. Farther away a lighter copy takes its place.
const MAX_FAR := 0.65 ## Share of those triangles that the first lighter copy may keep.
const RIGS := [
	{"case": "case_corbel_mid", "mobo": "mobo_plinth_b1", "cpu": "cpu_scrap_core", "cooler": "cooler_stock", "ram0": "ram_tally_4", "ssd": "ssd_burrow_250", "gpu0": "gpu_varro_spark", "psu": "psu_hearth_300", "fan": "fan_breeze_120"},
	{"case": "case_corbel_mid_white", "mobo": "mobo_plinth_duo", "cpu": "cpu_workhorse_8", "cooler": "cooler_tower_dual", "ram0": "ram_tally_16", "ram1": "ram_tally_32", "ssd": "ssd_burrow_1tb", "gpu0": "gpu_varro_apex40", "gpu1": "gpu_varro_pulse4", "psu": "psu_hearth_1200", "fan": "fan_halo_120", "fan1": "fan_halo_120", "fan4": "fan_halo_120"},
	{"mobo": "mobo_plinth_b1", "cpu": "cpu_scrap_core", "cooler": "cooler_stock", "ram0": "ram_tally_4", "ssd": "ssd_burrow_250", "gpu0": "gpu_varro_spark", "psu": "psu_hearth_300", "fan": "fan_breeze_120"},
	{"mobo": "mobo_plinth_b1", "cpu": "cpu_workhorse_8", "cooler": "cooler_tower_slim", "ram0": "ram_tally_8", "ssd": "ssd_burrow_1tb", "gpu0": "gpu_verdant_v30", "psu": "psu_hearth_650", "fan": "fan_halo_120"},
	{"mobo": "mobo_plinth_duo", "cpu": "cpu_workhorse_8", "cooler": "cooler_tower_dual", "ram0": "ram_tally_16", "ram1": "ram_tally_32", "ssd": "ssd_burrow_1tb", "gpu0": "gpu_varro_apex40", "gpu1": "gpu_varro_surge12", "psu": "psu_hearth_1200", "fan": "fan_breeze_120"},
	{"mobo": "mobo_cinder_x6", "cpu": "cpu_cinder_16", "cooler": "cooler_cinder_halo", "ram0": "ram_quill_24", "ssd": "ssd_burrow_nvme", "gpu0": "gpu_verdant_v90", "gpu1": "gpu_cinder_c900", "psu": "psu_hearth_1200", "fan": "fan_halo_120"},
	{"mobo": "mobo_cinder_x6", "cpu": "cpu_cinder_6", "cooler": "cooler_cinder_halo", "ram0": "ram_quill_24", "ssd": "ssd_burrow_nvme", "gpu0": "gpu_verdant_v60", "psu": "psu_anvil_850"},
	{"mobo": "mobo_cinder_x6", "cpu": "cpu_cinder_6", "cooler": "cooler_cinder_halo", "ram0": "ram_quill_24", "ssd": "ssd_burrow_nvme", "gpu0": "gpu_cinder_c900", "psu": "psu_anvil_850"},
]


func run_in_tree(p_tree: SceneTree) -> int:
	tree = p_tree
	_check_sizes()
	_check_seats()
	_check_shown()
	_check_sounds()
	await _check_cables()
	return failures


func _check_sizes() -> void:
	for id in PartDB.all():
		var node := Build3D.part(tree.root, id)
		var size := Build3D.bounds(node).size * 1000.0
		var limits: Array = REAL_MM[PartDB.category(id)]
		check(size.clamp(limits[0], limits[1]).is_equal_approx(size), "%s has a real size, is %s mm" % [id, size.round()])
		var triangles := 0
		for mesh in Build3D.meshes(node):
			triangles += mesh.mesh.get_faces().size() / 3
		check(triangles <= MAX_TRIANGLES, "%s stays light: %d triangles" % [id, triangles])
		var far := 0
		for mesh: MeshInstance3D in node.find_children("*LOD1*", "MeshInstance3D", true, false):
			far += mesh.mesh.get_faces().size() / 3
		check(triangles <= 30000 or (far > 0 and far < triangles * MAX_FAR), "%s has a lighter copy for far away: %d of %d" % [id, far, triangles])
		node.free()


## Real models, shown bigger: on the bench, on the shelf and lying around.
func _check_shown() -> void:
	var garage := Garage.new()
	tree.root.add_child(garage)
	var sim := GameSim.new()
	garage.setup(sim)
	for all: bool in [false, true]:
		if all:
			sim.inventory.assign(Array(PartDB.all().keys() if PartDB.all() is Dictionary else PartDB.all()))
		garage.refresh()
		for id: String in garage.shelf_spots:
			var node := (garage.shelf_spots[id] as Hotspot).get_parent().get_child(0) as Node3D
			var by := node.scale.x
			check(by >= 0.999 and (all or by > 1.4 or not PartDB.category(id) in ["cpu", "ram", "ssd", "gpu", "psu"]), "%s can be seen on the shelf, %.2f times bigger" % [id, by])
			var high := Build3D.bounds(node.get_parent()).size.y
			check(high < (0.5 if PartDB.category(id) in ["node", "case"] else 0.31), "%s fits on its level: %.2f m" % [id, high])
	check(garage.bench.scale.is_equal_approx(Vector3.ONE * Build3D.GROWN), "the bench is shown bigger")
	var tray := garage.bench.transform * Build3D.bounds(garage.bench._bench)
	check(tray.position.x > -1.0 and tray.end.x < Garage.TOOLS_AT.x - 0.02 and tray.position.z > -2.85 and tray.end.z < -1.95, "the test bench fits on the table, clear of the tools: %s" % tray)
	garage.free()


func _check_sounds() -> void:
	for sound: String in Sfx.SOUNDS:
		for file: String in Sfx.SOUNDS[sound]:
			check(load(Sfx.ROOT + file + ".ogg") is AudioStream, "sound %s has its recording %s" % [sound, file])


## No cable may run through a part. The first and last centimetres sit in the connectors.
func _check_cables() -> void:
	main = Node3D.new()
	tree.root.add_child(main)
	for index in RIGS.size():
		var sim := GameSim.new()
		for slot: String in RIGS[index]:
			sim.rig.slots[slot] = RIGS[index][slot]
		var bench := BenchView.new()
		main.add_child(bench)
		bench.setup(sim)
		bench.refresh(Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(-0.65, 0.23, -0.85)))
		var boxes := {}
		for slot: String in RIGS[index]:
			if not slot in ["mobo", "case"]:
				var part := bench.part_node(slot)
				var box: AABB = part.transform * Build3D.bounds(part)
				# Touching a surface is fine, so the box shrinks a little, less for thin parts.
				boxes[slot] = box.grow(-minf(0.003, box.size[box.get_shortest_axis_index()] * 0.4))
		var cables := bench.cables.all()
		for key: String in cables:
			var path: PackedVector3Array = (cables[key] as Cable).path
			var worst := {}
			for i in path.size():
				if path[i].distance_to(path[0]) < 0.045 or path[i].distance_to(path[-1]) < 0.045:
					continue
				for slot: String in boxes:
					if (boxes[slot] as AABB).has_point(path[i]):
						worst[slot] = path[i]
			check(worst.is_empty(), "rig %d: cable %s clears the parts, enters %s" % [index, key, worst])
		bench.free()
	main.free()
	await _frames(1)


## The slots in code must match the markers modelled into each motherboard, and every
## part must carry the connectors its cables need.
func _check_seats() -> void:
	for id in PartDB.all():
		var node := Build3D.part(tree.root, id)
		var ports: Array = {"mobo": ["PORT_atx24", "PORT_eps8", "PORT_sata", "PORT_fan", "PORT_cpufan"], "cooler": ["PORT_lead"], "fan": ["PORT_lead"],
			"ssd": [] if PartDB.text(id, "seat") == "m2" else ["PORT_power", "PORT_data"], "accel": ["PORT_pwr0"], "node": ["PORT_net0", "BTN_power"], "psu": ["PORT_ac", "PORT_atx24", "PORT_eps8", "PORT_sata", "PORT_pcie0", "PORT_pcie1"]}.get(PartDB.category(id), [])
		for port: String in ports:
			check(node.find_child(port, true, false) != null, "%s has %s" % [id, port])
		if PartDB.category(id) == "mobo":
			for slot: String in ["cpu", "cooler", "ram0", "ram1", "gpu0", "gpu1", "m2"]:
				var marker := node.find_child("SLOT_" + slot, true, false) as Node3D
				check((marker != null) == (slot != "gpu1" or PartDB.stat(id, "gpu_slots") > 1.0), "%s SLOT_%s matches its rules" % [id, slot])
				if marker != null:
					var seat: Vector3 = (BenchView.M2 if slot == "m2" else BenchView.LAYOUT[slot]) - BenchView.BOARD
					check(Build3D.relative(node, marker).origin.distance_to(seat) < 0.0002, "%s %s seat" % [id, slot])
		node.free()
