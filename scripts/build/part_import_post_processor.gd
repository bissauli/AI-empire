@tool
class_name PartImportPostProcessor
extends EditorScenePostImport

const LOD0_BEGIN_M: float = 0.0
const LOD0_END_M: float = 6.0
const LOD1_BEGIN_M: float = 6.0
const LOD1_END_M: float = 15.0
const LOD2_BEGIN_M: float = 15.0
const LOD2_END_M: float = 40.0
const COLLIDER_GROUP_NAME: String = "AssetColliders"


func _post_import(scene: Node) -> Object:
	var processed := process_scene(scene)
	var report := PartAssetValidator.validate_scene(processed, get_source_file())
	for err in report.errors:
		push_error("PartImportPostProcessor (%s): %s" % [report.asset_name, err])
	for warn in report.warnings:
		push_warning("PartImportPostProcessor (%s): %s" % [report.asset_name, warn])
	return processed


## Applies Blender -> Godot asset conventions to an imported scene (callable headlessly in tests).
static func process_scene(scene: Node) -> Node:
	if scene == null:
		return null

	var col_meshes: Array[Dictionary] = []
	_process_recursive(scene, Transform3D.IDENTITY, true, col_meshes)

	if not col_meshes.is_empty():
		var col_group := scene.get_node_or_null(COLLIDER_GROUP_NAME) as Node3D
		if col_group == null:
			col_group = Node3D.new()
			col_group.name = COLLIDER_GROUP_NAME
			col_group.set_meta("is_asset_collider_group", true)
			scene.add_child(col_group)
			if scene.owner != null:
				col_group.owner = scene.owner

		for entry in col_meshes:
			var mi := entry["mesh_node"] as MeshInstance3D
			var rel_tf := entry["rel_transform"] as Transform3D
			var shape := build_shape_from_mesh(mi.mesh)
			if shape != null:
				var cshape := CollisionShape3D.new()
				cshape.name = "Col_" + mi.name
				cshape.shape = shape
				cshape.transform = rel_tf
				col_group.add_child(cshape)
				if scene.owner != null:
					cshape.owner = scene.owner
			if mi.get_parent() != null:
				mi.get_parent().remove_child(mi)
			mi.queue_free()

	return scene


static func build_shape_from_mesh(mesh: Mesh) -> Shape3D:
	if mesh == null:
		return null
	var convex := mesh.create_convex_shape(true, true)
	if convex != null:
		return convex
	var aabb := mesh.get_aabb()
	var box := BoxShape3D.new()
	box.size = Vector3(maxf(aabb.size.x, 0.02), maxf(aabb.size.y, 0.02), maxf(aabb.size.z, 0.02))
	return box


static func _process_recursive(
	node: Node,
	parent_rel_tf: Transform3D,
	is_root: bool,
	col_meshes: Array[Dictionary]
) -> void:
	var cur_tf := parent_rel_tf
	if not is_root and node is Node3D:
		cur_tf = parent_rel_tf * (node as Node3D).transform

	var upper_name := node.name.to_upper()

	if node is MeshInstance3D and upper_name.begins_with("COL_"):
		col_meshes.append({"mesh_node": node as MeshInstance3D, "rel_transform": cur_tf})
		return

	if node is GeometryInstance3D:
		var gi := node as GeometryInstance3D
		if upper_name.ends_with("_LOD0"):
			gi.visibility_range_begin = LOD0_BEGIN_M
			gi.visibility_range_end = LOD0_END_M
			gi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		elif upper_name.ends_with("_LOD1"):
			gi.visibility_range_begin = LOD1_BEGIN_M
			gi.visibility_range_end = LOD1_END_M
			gi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		elif upper_name.ends_with("_LOD2"):
			gi.visibility_range_begin = LOD2_BEGIN_M
			gi.visibility_range_end = LOD2_END_M
			gi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF

	if upper_name.begins_with("SOCK_"):
		node.set_meta("asset_marker_kind", "socket")
	elif upper_name.begins_with("PORT_"):
		node.set_meta("asset_marker_kind", "port")
	elif upper_name.begins_with("SCREW_"):
		node.set_meta("asset_marker_kind", "screw")
	elif upper_name.begins_with("FAN_"):
		node.set_meta("spin_fan", true)
	elif upper_name.begins_with("PANEL_"):
		node.set_meta("is_access_panel", true)
	elif upper_name == "LED_POWER":
		node.set_meta("is_power_led", true)

	for child in node.get_children().duplicate():
		_process_recursive(child, cur_tf, false, col_meshes)
