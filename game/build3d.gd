class_name Build3D
extends RefCounted
## Small helpers for code-built geometry. Materials are shared to keep draw state low.

static var _materials: Dictionary = {}


static func material(color: Color, glow: bool = false) -> StandardMaterial3D:
	var key := "%s%s" % [color.to_html(), glow]
	if not _materials.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.85
		if color.a < 1.0:
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		if glow:
			mat.emission_enabled = true
			mat.emission = color
		_materials[key] = mat
	return _materials[key]


static func box(parent: Node, size: Vector3, at: Vector3, color: Color, solid: bool = false) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material(color)
	node.position = at
	parent.add_child(node)
	if solid:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var bounds := BoxShape3D.new()
		bounds.size = size
		shape.shape = bounds
		body.add_child(shape)
		node.add_child(body)
	return node


static func model(parent: Node, path: String, at: Vector3, yaw_deg: float = 0.0) -> Node3D:
	var node := (load(path) as PackedScene).instantiate() as Node3D
	node.position = at
	node.rotation_degrees.y = yaw_deg
	parent.add_child(node)
	# Collision hulls authored in Blender are not visuals; stations define their own shapes.
	for hull in node.find_children("COL_*", "MeshInstance3D", true, false):
		hull.free()
	return node


static func part(parent: Node, id: String) -> Node3D:
	return model(parent, "res://assets/models/%s.glb" % id, Vector3.ZERO)


static func label(parent: Node, text: String, at: Vector3, height: float = 0.05) -> Label3D:
	var node := Label3D.new()
	node.text = text
	node.position = at
	node.pixel_size = height / 32.0
	node.outline_size = 8
	parent.add_child(node)
	return node
