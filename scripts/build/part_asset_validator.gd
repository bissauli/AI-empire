class_name PartAssetValidator
extends RefCounted

const MAX_MATERIALS_PER_PART: int = 4
const MAX_SUBMESHES_PER_PART: int = 12
const SCALE_EPSILON: float = 0.01


## Validation report produced by PartAssetValidator.validate_scene().
class ValidationReport extends RefCounted:
	var asset_name: String = ""
	var passed: bool = true
	var errors: Array[String] = []
	var warnings: Array[String] = []
	var stats: Dictionary = {}

	func format_summary() -> String:
		var lines: Array[String] = []
		lines.append("[%s] %s — meshes=%d, mats=%d, sockets=%d, ports=%d, colliders=%d, lods=%d, lights=%d" % [
			"PASS" if passed else "FAIL",
			asset_name,
			int(stats.get("mesh_count", 0)),
			int(stats.get("material_count", 0)),
			int(stats.get("socket_count", 0)),
			int(stats.get("port_count", 0)),
			int(stats.get("collider_count", 0)),
			int(stats.get("lod_count", 0)),
			int(stats.get("light_count", 0))
		])
		for err in errors:
			lines.append("  ERROR: " + err)
		for warn in warnings:
			lines.append("  WARN:  " + warn)
		return "\n".join(lines)


## Validates a Blender-exported scene against ASSET_PIPELINE.md rules and optional PartData expectations.
static func validate_scene(root: Node, source_path: String = "", expected_part: PartData = null) -> ValidationReport:
	var report := ValidationReport.new()
	var fname: String = source_path.get_file() if not source_path.is_empty() else (String(root.name) if root != null else "unknown")
	report.asset_name = fname

	if root == null:
		report.passed = false
		report.errors.append("Root node is null.")
		return report

	if not source_path.is_empty() and not fname.to_lower().begins_with("part_"):
		report.warnings.append("Filename '%s' does not follow 'part_<category>_<name>_<variant>.glb'." % fname)

	var unique_materials := {}
	var found_sockets := {}
	var found_ports := {}
	var counts := {
		"mesh_count": 0,
		"material_count": 0,
		"socket_count": 0,
		"port_count": 0,
		"collider_count": 0,
		"lod_count": 0,
		"light_count": 0
	}

	_scan_node(root, report, unique_materials, found_sockets, found_ports, counts)
	counts["material_count"] = unique_materials.size()
	report.stats = counts

	if int(counts["light_count"]) > 0:
		report.errors.append("Asset contains %d Light3D node(s). Use emissive LED_* materials instead of real lights." % int(counts["light_count"]))

	if int(counts["material_count"]) > MAX_MATERIALS_PER_PART:
		report.warnings.append("Uses %d unique materials (WebGL 2 budget is <= %d)." % [int(counts["material_count"]), MAX_MATERIALS_PER_PART])

	if int(counts["mesh_count"]) > MAX_SUBMESHES_PER_PART:
		report.warnings.append("Contains %d MeshInstance3D nodes (budget is <= %d; merge static geometry in Blender)." % [int(counts["mesh_count"]), MAX_SUBMESHES_PER_PART])

	if int(counts["collider_count"]) == 0:
		report.warnings.append("No COL_* mesh or AssetColliders found; falling back to PartData bounds box.")

	if expected_part != null:
		for sdef in expected_part.provided_slots:
			if sdef != null and not sdef.socket_empty_name.is_empty():
				if not found_sockets.has(sdef.socket_empty_name.to_upper()):
					report.errors.append("Missing required socket Empty '%s' for slot '%s'." % [sdef.socket_empty_name, sdef.slot_id])
		for cdef in expected_part.connectors:
			if cdef != null and not cdef.socket_empty_name.is_empty():
				if not found_ports.has(cdef.socket_empty_name.to_upper()):
					report.errors.append("Missing required port Empty '%s' for connector '%s'." % [cdef.socket_empty_name, cdef.connector_id])

	report.passed = report.errors.is_empty()
	return report


static func _scan_node(
	node: Node,
	report: ValidationReport,
	unique_materials: Dictionary,
	found_sockets: Dictionary,
	found_ports: Dictionary,
	counts: Dictionary
) -> void:
	var upper_name := node.name.to_upper()

	if node is Node3D:
		var n3 := node as Node3D
		if absf(n3.scale.x - 1.0) > SCALE_EPSILON or absf(n3.scale.y - 1.0) > SCALE_EPSILON or absf(n3.scale.z - 1.0) > SCALE_EPSILON:
			report.warnings.append("Node '%s' has non-unit scale %s (run Ctrl+A All Transforms in Blender)." % [node.name, str(n3.scale)])

	if node is Light3D:
		counts["light_count"] = int(counts["light_count"]) + 1

	if upper_name.begins_with("SOCK_"):
		counts["socket_count"] = int(counts["socket_count"]) + 1
		found_sockets[upper_name] = true
	elif upper_name.begins_with("PORT_"):
		counts["port_count"] = int(counts["port_count"]) + 1
		found_ports[upper_name] = true

	if node is CollisionShape3D or upper_name.begins_with("COL_"):
		counts["collider_count"] = int(counts["collider_count"]) + 1

	if upper_name.ends_with("_LOD0") or upper_name.ends_with("_LOD1") or upper_name.ends_with("_LOD2"):
		counts["lod_count"] = int(counts["lod_count"]) + 1

	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if not upper_name.begins_with("COL_"):
			counts["mesh_count"] = int(counts["mesh_count"]) + 1
			if mi.material_override != null:
				unique_materials[mi.material_override.get_instance_id()] = true
			if mi.mesh != null:
				for si in range(mi.mesh.get_surface_count()):
					var mat := mi.get_active_material(si)
					if mat != null:
						unique_materials[mat.get_instance_id()] = true

	for child in node.get_children():
		_scan_node(child, report, unique_materials, found_sockets, found_ports, counts)
