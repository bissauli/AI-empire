class_name Build3D
extends RefCounted
## Small helpers for code-built geometry. Materials are shared to keep draw state low.

const LOD_NEAR := 1.7 ## Metres up to which a part shows its full model.
const LOD_FAR := 4.2 ## From here on, the lightest one.
## The models are real size, but a real RAM stick is lost in a room seen from standing height: the parts of the PC
## are shown this much bigger on the bench. What goes in the rack is not, because it must fit there.
const GROWN := 1.5
## The same for parts that are not mounted: the smallest ones grow more there, where nothing has to fit in its seat.
const GROWS := {"mobo": 1.5, "cpu": 2.4, "cooler": 1.5, "ram": 1.9, "ssd": 1.9, "gpu": 1.5, "psu": 1.5, "fan": 1.5, "case": 1.25}

static var _materials: Dictionary = {}
static var _unlit: Dictionary = {}
static var _glow: ShaderMaterial
static var _font: Font
static var hall_warm := false ## The shaders of a hall are ready.
static var _scenes: Dictionary = {} ## path -> PackedScene, kept so that no click reads a model again.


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
	if not _scenes.has(path):
		_scenes[path] = load(path)
	var node := (_scenes[path] as PackedScene).instantiate() as Node3D
	node.position = at
	node.rotation_degrees.y = yaw_deg
	parent.add_child(node)
	# Collision hulls authored in Blender are not visuals; stations define their own shapes.
	for hull in node.find_children("COL_*", "MeshInstance3D", true, false):
		hull.free()
	_set_lods(node)
	return node


## Models from the pack carry lighter copies of themselves under LOD1 and LOD2.
static func _set_lods(node: Node3D) -> void:
	if node.find_child("LOD1", true, false) == null:
		return
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		var lod := _lod_of(mesh)
		mesh.visibility_range_begin = [0.0, LOD_NEAR, LOD_FAR][lod]
		mesh.visibility_range_end = [LOD_NEAR, LOD_FAR, 0.0][lod]


static func _lod_of(mesh: Node) -> int:
	return 1 if mesh.name.ends_with("_LOD1") else 2 if mesh.name.ends_with("_LOD2") else 0


## Keeps only the full model, for photos and for what is held in the hand.
static func sharpen(node: Node3D) -> Node3D:
	for lod: String in ["LOD1", "LOD2"]:
		var light := node.find_child(lod, true, false)
		if light != null:
			light.free()
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		mesh.visibility_range_end = 0.0
	return node


static func part(parent: Node, id: String) -> Node3D:
	return model(parent, "res://assets/models/%s.glb" % id, Vector3.ZERO)


## How much bigger than real a loose part is shown, or less if it would then be over `most` metres. Never smaller than real.
static func grown(id: String, longest: float = 0.0, most: float = INF) -> float:
	var by: float = GROWS.get(PartDB.category(id), 1.0)
	return clampf(most / longest, 1.0, by) if longest > 0.0 else by


## Bigger things keep their full model from farther away.
static func stretch_lods(node: Node3D, by: float) -> void:
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		mesh.visibility_range_begin *= by
		mesh.visibility_range_end *= by


## A part as big as it is shown around the garage.
static func grown_part(parent: Node, id: String) -> Node3D:
	var node := part(parent, id)
	var by := grown(id)
	node.scale = Vector3.ONE * by
	stretch_lods(node, by)
	return node


## `node`'s transform relative to `root`, without needing either in the tree.
static func relative(root: Node, node: Node3D) -> Transform3D:
	var result := Transform3D.IDENTITY
	var current: Node = node
	while current != root and current is Node3D:
		result = (current as Node3D).transform * result
		current = current.get_parent()
	return result


## The meshes of the full model, without the lighter copies.
static func meshes(root: Node3D) -> Array[Node]:
	return root.find_children("*", "MeshInstance3D", true, false).filter(func(mesh: Node) -> bool: return _lod_of(mesh) == 0)


## Box around every mesh under `root`, in root's own space.
static func bounds(root: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for mesh: MeshInstance3D in meshes(root):
		var part_box := relative(root, mesh) * mesh.get_aabb()
		box = part_box if first else box.merge(part_box)
		first = false
	return box


static func paint(root: Node3D, override: Material) -> void:
	for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = override
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Glow on the part being aimed at. `on` false clears it.
static func highlight(root: Node3D, on: bool) -> void:
	for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		mesh.material_overlay = _glow_material() if on else (mesh.get_meta("overlay") if mesh.has_meta("overlay") else null)


static func _glow_material() -> ShaderMaterial:
	if _glow == null:
		_glow = ShaderMaterial.new()
		_glow.shader = Shader.new()
		_glow.shader.code = "shader_type spatial; render_mode unshaded, blend_add, shadows_disabled; void fragment() { ALBEDO = vec3(0.25, 0.75, 1.0) * (0.045 + 0.4 * pow(1.0 - abs(dot(NORMAL, VIEW)), 4.0)); }"
	return _glow


## Compiles the shaders while the game loads, not at the player's first click, where a browser
## would freeze for a third of a second. A material needs one shader per set of lights that
## reaches it, so specks of everything are drawn in the hand and on the bench, and the room is
## drawn from two corners.
static func warm_up(room: Node3D, camera: Camera3D, ids: Array[String]) -> void:
	var made: Array[Node] = []
	var hall := room is Garage and Places.hall((room as Garage).sim.home)
	hall_warm = hall_warm or hall
	var effects: Array[Material] = [_glow_material(), material(BenchView.GHOST), material(BenchView.GHOST_AIMED), material(Color("ff3b24"), true), Cable.resting_material(), Cable.growing_material(), DustView.material(), DustView.film()]
	for place: Array in [[camera, Vector3(0.1, -0.1, -0.5)], [room, Vector3(0.05, 0.9, -2.14)]]:
		var specks := Node3D.new()
		specks.position = place[1]
		(place[0] as Node).add_child(specks)
		made.append(specks)
		for effect in effects:
			box(specks, Vector3.ONE * 0.001, Vector3.ZERO, Color.BLACK).material_override = effect
		for id in ids:
			part(specks, id).scale = Vector3.ONE * 0.01
		for seat: String in ["stool", "side_table"]: # They come out with the first candidate.
			model(specks, "res://assets/models/garage/%s.glb" % seat, Vector3.ZERO).scale = Vector3.ONE * 0.01
		if hall: # What the shop sells for it, and glass.
			for id: String in Fittings.LIST:
				Garage.dressed(specks, "hall_" + id).scale = Vector3.ONE * 0.01
			FittingView.rehearse(specks)
		for plug: String in ["atx24", "c13", "wall"]:
			model(specks, "res://assets/models/plugs/plug_%s.glb" % plug, Vector3.ZERO).scale = Vector3.ONE * 0.01
	var corners: Array[Vector3] = [Vector3(3.3, 2.6, 2.8), Vector3(-3.3, 2.6, -2.8)]
	if hall:
		corners.append_array([Vector3(-11.8, 3.2, 2.4), Vector3(3.0, 3.2, -18.4)])
	for corner in corners:
		var view := SubViewport.new()
		view.size = Vector2i(64, 64)
		view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		room.add_child(view)
		made.append(view)
		var eye := Camera3D.new()
		eye.fov = 100.0
		view.add_child(eye)
		eye.look_at_from_position(corner, Vector3(0, 0.6, 0) if absf(corner.x) < 3.4 and corner.z > -3.0 else Vector3(-4.5, 0.6, -9.0))
	var lamps := (room as Garage).lamps if room is Garage else null
	if lamps != null:
		lamps.rehearse(true)
	for i in 4:
		await room.get_tree().process_frame
	if is_instance_valid(lamps):
		lamps.rehearse(false)
	for node in made:
		if is_instance_valid(node):
			node.queue_free()


## Fan rotors are separate nodes that turn about their own Y. They cast no shadow, so that
## a spinning fan does not force the shadow map to be redrawn every frame.
static func rotors(root: Node3D) -> Array[Node3D]:
	var found: Array[Node3D] = []
	for node: MeshInstance3D in root.find_children("FanRotor*", "MeshInstance3D", true, false):
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		found.append(node)
	return found


static func spin(fans: Array[Node3D], delta: float) -> void:
	for fan in fans:
		fan.rotate_object_local(Vector3.UP, 14.0 * delta)


## Surfaces named led_*, and those with a glow texture, shine only when lit; unlit ones go dark or show `standby`.
static func set_lit(root: Node3D, lit: bool, standby: Color = Color.BLACK) -> void:
	for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for i in mesh.mesh.get_surface_count():
			var source := mesh.mesh.surface_get_material(i) as BaseMaterial3D
			if source == null:
				continue
			var led := source.resource_name.begins_with("led_")
			if not led and not (source.emission_enabled and source.emission_texture != null):
				continue
			var dark: Material = null
			if not lit and led and standby != Color.BLACK:
				dark = material(standby, true)
			elif not lit:
				if not _unlit.has(source.resource_name):
					var off := source.duplicate() as BaseMaterial3D
					off.emission_enabled = false
					if led:
						off.albedo_color = Color(0.35, 0.35, 0.36)
					_unlit[source.resource_name] = off
				dark = _unlit[source.resource_name]
			mesh.set_surface_override_material(i, dark)


static func label(parent: Node, text: String, at: Vector3, height: float = 0.05) -> Label3D:
	if _font == null:
		# Mipmaps keep small signs readable from across the room.
		_font = ThemeDB.fallback_font
		if _font is FontFile:
			_font = _font.duplicate()
			(_font as FontFile).generate_mipmaps = true
	var node := Label3D.new()
	node.font = _font
	node.font_size = 64
	node.text = text
	node.position = at
	node.pixel_size = height / 64.0
	node.outline_size = 0
	node.modulate = Color("23292e")
	parent.add_child(node)
	return node
