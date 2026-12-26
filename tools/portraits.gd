extends SceneTree
## Takes the photos of the crew and Blubi that the interface shows, out of the game's own models.
## godot --path . --script res://tools/portraits.gd

const MOODS := {"calm": "smile", "happy": "happy", "sad": "scolded"}
const BACKS := {"engineer": "f0b49a", "electrician": "f3d488", "cleaner": "bfe0ec", "curator": "d9cdf0", "network": "a9ddd4", "cooler": "b3cdf0", "support": "bfe8da", "assembler": "cdbdec", "courier": "f0c6a0"}
const SIZE := 320


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	root.size = Vector2i(SIZE, SIZE)
	root.msaa_3d = Viewport.MSAA_4X
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/portraits"))
	var garage := Garage.new()
	root.add_child(garage)
	garage.setup(GameSim.new())
	garage.crew.set_process(false)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.fov = 21
	camera.near = 0.02
	camera.make_current()
	var wall := MeshInstance3D.new()
	wall.mesh = QuadMesh.new()
	(wall.mesh as QuadMesh).size = Vector2(6, 6)
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wall.material_override = paint
	root.add_child(wall)
	for role: String in BACKS:
		var girl := Figure.new()
		garage.add_child(girl)
		girl.position = Vector3(0, 0, 0.7)
		girl.setup(role)
		paint.albedo_color = Color(BACKS[role])
		for mood: String in MOODS:
			girl.mood = MOODS[mood]
			girl._blink = 90.0
			for i in 90:
				await process_frame
			girl._blink = 90.0
			var head := girl._skeleton.global_transform * girl._skeleton.get_bone_global_pose(girl._rest["Head"][0]).origin
			camera.look_at_from_position(head + Vector3(0.30, 0.10, -1.42), head + Vector3(0, 0.045, 0))
			wall.global_transform = Transform3D(camera.global_basis, head - camera.global_basis.z * 0.9)
			await _snap("%s_%s" % [role, mood])
		girl.free()
	paint.albedo_color = Color("b9d6ef")
	var player := Player.new()
	root.add_child(player)
	var blubi := Blubi.new()
	root.add_child(blubi)
	blubi.setup(garage, player)
	blubi.set_process(false)
	blubi.set_physics_process(false)
	blubi._tablet.visible = false
	blubi._duster.visible = false
	blubi.global_transform = Transform3D(Basis(Vector3.UP, 0.0), Vector3(0, 1.5, 0.7))
	blubi._next_act = 99.0
	player.camera.global_position = blubi.global_position + Vector3(0.1, 0.4, -1.0)
	for i in 90: # Her arms come down, and her hair settles.
		blubi._look(1.0 / 60.0, false)
		blubi._trail(1.0 / 60.0)
	camera.cull_mask = 0xFFFFF
	camera.make_current()
	player.visible = false
	for mood: String in ["calm", "happy", "sad"]:
		blubi.show_mood({"calm": "idle", "happy": "star", "sad": "sad"}[mood])
		var head := blubi._neck.global_position + Vector3(0, 0.075, 0)
		camera.look_at_from_position(head + Vector3(0.16, 0.05, -0.92), head)
		wall.global_transform = Transform3D(camera.global_basis, head - camera.global_basis.z * 0.9)
		await _snap("blubi_" + mood)
	quit()


func _snap(name: String) -> void:
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	image.resize(256, 256, Image.INTERPOLATE_LANCZOS)
	image.save_webp("res://assets/portraits/%s.webp" % name, true, 0.86)
