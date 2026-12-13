class_name PartAssetLoader
extends RefCounted

const PREFIX_SOCKET: String = "SOCK_"
const PREFIX_PORT: String = "PORT_"
const PREFIX_SCREW: String = "SCREW_"
const PREFIX_PANEL: String = "PANEL_"
const PREFIX_LED: String = "LED_"
const PREFIX_FAN: String = "FAN_"
const PREFIX_COLLIDER: String = "COL_"


## Parsed visual tree and extracted Blender Empty/marker metadata for a PartData item.
class ParsedAsset extends RefCounted:
	var root: Node3D = null
	var sockets: Dictionary = {}          # exact Empty name (e.g. "SOCK_GPU_0") & lowercase suffix -> Transform3D
	var ports: Dictionary = {}            # exact Empty name (e.g. "PORT_PWR_IN") & lowercase suffix -> Transform3D
	var screws: Dictionary = {}           # Empty name -> Transform3D
	var panel_node: Node3D = null
	var power_led: MeshInstance3D = null
	var fan_nodes: Array[Node3D] = []
	var collision_shapes: Array[Dictionary] = [] # [{ "shape": Shape3D, "transform": Transform3D }]
	var used_glb: bool = false


## Loads a PartData's .glb/.tscn visual if use_glb_visual is enabled, otherwise builds the grey-box mesh.
static func load_part_visual(part_data: PartData) -> ParsedAsset:
	if part_data != null and part_data.use_glb_visual:
		var packed: PackedScene = part_data.visual_scene
		if packed == null and not part_data.visual_scene_path.is_empty() and ResourceLoader.exists(part_data.visual_scene_path):
			packed = ResourceLoader.load(part_data.visual_scene_path) as PackedScene
		if packed != null:
			var inst := packed.instantiate()
			if inst is Node3D:
				var parsed := extract_metadata(inst as Node3D)
				parsed.used_glb = true
				return parsed
			elif inst != null:
				inst.queue_free()

	var grey_root := VSGreyboxMesh.build_part_visual(part_data)
	var fallback := extract_metadata(grey_root)
	fallback.used_glb = false
	return fallback


## Extracts SOCK_*, PORT_*, SCREW_*, PANEL_*, LED_*, FAN_*, and COL_* metadata relative to root.
static func extract_metadata(root: Node3D) -> ParsedAsset:
	var parsed := ParsedAsset.new()
	parsed.root = root
	if root == null:
		return parsed

	var unprocessed_cols: Array[MeshInstance3D] = []
	_extract_recursive(root, Transform3D.IDENTITY, true, parsed, unprocessed_cols)

	# Safety: if a .glb was loaded without running PartImportPostProcessor, convert COL_* meshes now.
	for mi in unprocessed_cols:
		if mi.get_parent() != null:
			mi.get_parent().remove_child(mi)
		mi.queue_free()

	return parsed


static func _extract_recursive(
	node: Node,
	parent_rel_tf: Transform3D,
	is_root: bool,
	parsed: ParsedAsset,
	unprocessed_cols: Array[MeshInstance3D]
) -> void:
	var cur_tf := parent_rel_tf
	if not is_root and node is Node3D:
		cur_tf = parent_rel_tf * (node as Node3D).transform

	var upper_name := node.name.to_upper()

	if node is CollisionShape3D:
		var cs := node as CollisionShape3D
		if cs.shape != null:
			parsed.collision_shapes.append({"shape": cs.shape, "transform": cur_tf})
	elif node is MeshInstance3D and upper_name.begins_with(PREFIX_COLLIDER):
		var mi := node as MeshInstance3D
		var shape := PartImportPostProcessor.build_shape_from_mesh(mi.mesh)
		if shape != null:
			parsed.collision_shapes.append({"shape": shape, "transform": cur_tf})
		unprocessed_cols.append(mi)
		return
	elif upper_name.begins_with(PREFIX_SOCKET):
		parsed.sockets[node.name] = cur_tf
		parsed.sockets[node.name.substr(PREFIX_SOCKET.length()).to_lower()] = cur_tf
	elif upper_name.begins_with(PREFIX_PORT):
		parsed.ports[node.name] = cur_tf
		parsed.ports[node.name.substr(PREFIX_PORT.length()).to_lower()] = cur_tf
	elif upper_name.begins_with(PREFIX_SCREW):
		parsed.screws[node.name] = cur_tf
	elif upper_name.begins_with(PREFIX_FAN) and node is Node3D:
		node.set_meta("spin_fan", true)
		parsed.fan_nodes.append(node as Node3D)
	elif (upper_name.begins_with(PREFIX_PANEL) or node.name == "AccessPanel" or node.has_meta("is_access_panel")) and node is Node3D:
		if parsed.panel_node == null:
			parsed.panel_node = node as Node3D
	elif (upper_name == "LED_POWER" or node.name == "PowerLED" or node.has_meta("is_power_led")) and node is MeshInstance3D:
		if parsed.power_led == null:
			parsed.power_led = node as MeshInstance3D

	for child in node.get_children().duplicate():
		_extract_recursive(child, cur_tf, false, parsed, unprocessed_cols)
