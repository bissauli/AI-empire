extends SceneTree
## Takes the photos of the places that the computer shows, out of the real game. Run it again, with a window, after changing one.
## godot --path . --script res://tools/place_photos.gd

const SIZE := Vector2i(640, 360)
## place -> [where the camera stands, what it looks at], in the place's own space.
const SHOTS := {
	"garage": [Vector3(4.6, 1.75, 8.3), Vector3(-0.3, 1.55, 2.0)],
	"workshop": [Vector3(4.6, 1.75, 8.3), Vector3(-0.3, 1.55, 2.0)],
	"warehouse": [Vector3(-10.9, 2.3, -4.6), Vector3(-3.6, 1.15, -11.6)],
}


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	root.size = SIZE
	root.msaa_3d = Viewport.MSAA_4X
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.fov = 58
	camera.make_current()
	for id: String in SHOTS:
		var sim := GameSim.new()
		sim.owned_places.assign(Places.LIST.keys())
		if id == "warehouse":
			Cheats.run("hall", sim)
		else:
			sim.home = id
			Cheats.run("build", sim)
		sim.door_open = true
		var garage := Garage.new()
		root.add_child(garage)
		garage.setup(sim)
		garage.refresh()
		camera.look_at_from_position(SHOTS[id][0], SHOTS[id][1])
		for i in 150:
			await process_frame
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		image.convert(Image.FORMAT_RGB8)
		image.resize(SIZE.x, SIZE.y, Image.INTERPOLATE_LANCZOS)
		image.save_webp("res://assets/models/garage/photo_%s.webp" % id, true, 0.88)
		garage.free()
	quit()
