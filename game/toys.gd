class_name Toys
extends Node3D
## Things of the garage that are worked by hand: the thermal paste, the light switch, the whiteboard and the radio.

signal said(text: String)

const MUG_AT := Vector3(3.0, 0.848, -2.14) ## On top of the tool cabinet, in front of its box.
const MAKER_AT := Vector3(3.25, 0.848, -2.17)
const BREW := 3.0 ## Seconds.
const AWAKE := 90.0 ## Seconds a coffee lasts.
const BOOST := 1.35 ## How much faster one walks meanwhile.

const SWITCH_AT := Vector3(-1.75, 1.3, 2.98)
const RADIO_AT := Vector3(2.68, 0.985, 2.75)
const RADIO_MUSIC := "res://assets/audio/radio" ## Each .ogg in it is a station.
const BOARD_AT := Vector3(-1.95, 1.5, -2.961)
const BOARD_SIZE := Vector2(1.14, 0.73)
const PIXELS := Vector2i(570, 365)
const PENS: Array[Color] = [Color("e8685a"), Color("2f8fa0"), Color("23262b")] ## The markers of the tray, left to right.
const ENOUGH := 0.45 ## Of paste, from none (0) to the most that still fits (1).
const SPILL := 1.25
const LIFT := 0.1 ## How high the cooler is held while the paste goes on.

var sim: GameSim
var garage: Garage
var drawing_path := ""

var _ink: Image
var _ink_texture: ImageTexture
var _pen := PENS[2]
var _last := Vector2(-1, -1)
var _ink_changed := false

var _lit: Array = [] ## [Light3D, its energy]
var _glows: Array = [] ## [mesh, surface, material when on]
var _environment: Environment
var _ambient := 0.0
var _rocker: MeshInstance3D
var _shown_lights := true

var _radio := AudioStreamPlayer3D.new()
var _stations: Array[String] = []
var _station := -1
var _dial: MeshInstance3D

var awake := 0.0 ## Seconds of coffee left. It is a passing thing: it is not saved.
var _mug := Node3D.new()
var _coffee: MeshInstance3D
var _lamp: MeshInstance3D
var _full := true
var _brewing := 0.0
var _sipping := false

var _bead: MeshInstance3D
var _paste := 0.0
var _squeezing := false
var _cooler: Node3D
var _cooler_home := Vector3.ZERO


func setup(p_garage: Garage) -> void:
	garage = p_garage
	sim = garage.sim
	_build_switch()
	_build_board()
	_build_radio()
	_build_coffee()
	var bead := SphereMesh.new()
	bead.radius = 1.0
	bead.height = 2.0
	bead.material = Build3D.material(Color("b9bec4"))
	_bead = MeshInstance3D.new()
	_bead.mesh = bead
	_bead.visible = false
	add_child(_bead)


func _spot(size: Vector3, at: Vector3, title: String, describe: Callable, use: Callable) -> void:
	var spot := Hotspot.make(size, describe, use)
	spot.title = func() -> String: return Lang.t(title)
	spot.position = at
	add_child(spot)


func _process(delta: float) -> void:
	if sim == null:
		return
	_tick_coffee(delta)
	if sim.lights != _shown_lights:
		_light(sim.lights)
	_radio.volume_db = -10.0 + linear_to_db(maxf(Sfx.volume, 0.0001))
	if sim.tool != "paste" and _cooler != null:
		_put_cooler_back()


# --- Lights ---

func _build_switch() -> void:
	Build3D.box(self, Vector3(0.09, 0.13, 0.015), SWITCH_AT, Color("f2efe8"))
	_rocker = Build3D.box(self, Vector3(0.035, 0.06, 0.012), SWITCH_AT + Vector3(0, 0, -0.012), Color("c9c4ba"))
	_spot(Vector3(0.14, 0.18, 0.08), SWITCH_AT + Vector3(0, 0, -0.02), "LIGHTS",
		func() -> String: return Lang.t("Turn the lights off") if sim.lights else Lang.t("Turn the lights on"),
		func() -> String: return sim.toggle_lights())


## The lamps of the room: what they shine and the bulbs that are seen.
func watch(lights: Array, room: MeshInstance3D, environment: Environment) -> void:
	for light: Light3D in lights:
		_lit.append([light, light.light_energy])
	_environment = environment
	_ambient = environment.ambient_light_energy
	for i in room.mesh.get_surface_count():
		if room.mesh.surface_get_material(i).resource_name == "glow":
			_glows.append([room, i, room.get_surface_override_material(i)])


func _light(on: bool) -> void:
	_shown_lights = on
	for entry: Array in _lit:
		(entry[0] as Light3D).light_energy = entry[1] if on else 0.0
	_environment.ambient_light_energy = _ambient if on else _ambient * 0.3
	for entry: Array in _glows:
		(entry[0] as MeshInstance3D).set_surface_override_material(entry[1], entry[2] if on else Build3D.material(Color("55524c")))
	_rocker.rotation.x = 0.18 if on else -0.18


# --- The whiteboard ---

func _build_board() -> void:
	_ink = Image.create(PIXELS.x, PIXELS.y, false, Image.FORMAT_RGBA8)
	_ink_texture = ImageTexture.create_from_image(_ink)
	var quad := QuadMesh.new()
	quad.size = BOARD_SIZE
	var paint := StandardMaterial3D.new()
	paint.albedo_texture = _ink_texture
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.roughness = 0.6
	quad.material = paint
	var sheet := MeshInstance3D.new()
	sheet.mesh = quad
	sheet.position = BOARD_AT
	add_child(sheet)
	for i in PENS.size():
		var colour := PENS[i]
		_spot(Vector3(0.12, 0.05, 0.07), Vector3(-2.09 + i * 0.13, 1.115, -2.945), "MARKER",
			func() -> String: return "" if sim.hands_full() else Lang.t("Draw with this colour"),
			func() -> String:
				_pen = colour
				Sfx.play("pickup", -10.0)
				return "")


## The picture is kept next to the save.
func load_drawing(path: String) -> void:
	drawing_path = path
	if FileAccess.file_exists(path):
		var saved := Image.load_from_file(path)
		if saved != null and saved.get_size() == PIXELS:
			saved.convert(Image.FORMAT_RGBA8)
			_ink = saved
			_ink_texture.update(_ink)


## The pixel of the board the player looks at, or (-1, -1).
func _board_point(player: Player) -> Vector2:
	var from := player.camera.global_position
	var way := player.camera.project_ray_normal(player.aim_point())
	if way.z > -0.05:
		return Vector2(-1, -1)
	var far := (BOARD_AT.z - from.z) / way.z
	if far <= 0.0 or far > 2.6:
		return Vector2(-1, -1)
	var at := from + way * far - BOARD_AT
	var uv := Vector2(at.x / BOARD_SIZE.x + 0.5, 0.5 - at.y / BOARD_SIZE.y)
	return uv * Vector2(PIXELS) if uv.x >= 0.0 and uv.x < 1.0 and uv.y >= 0.0 and uv.y < 1.0 else Vector2(-1, -1)


func _stroke(to: Vector2, erase: bool) -> void:
	var from := to if _last.x < 0.0 else _last
	var width := 18 if erase else 3
	var colour := Color(0, 0, 0, 0) if erase else _pen
	var steps := maxi(1, int(from.distance_to(to) / 2.0))
	for i in steps + 1:
		var at := Vector2i(from.lerp(to, float(i) / steps))
		_ink.fill_rect(Rect2i(at - Vector2i(width, width), Vector2i(width, width) * 2), colour)
	_last = to
	_ink_texture.update(_ink)
	_ink_changed = true


# --- The radio ---

func _build_radio() -> void:
	Build3D.box(self, Vector3(0.2, 0.11, 0.08), RADIO_AT, Color("c8614a"))
	Build3D.box(self, Vector3(0.09, 0.08, 0.004), RADIO_AT + Vector3(-0.045, 0, -0.042), Color("2b2e33"))
	_dial = Build3D.box(self, Vector3(0.07, 0.025, 0.004), RADIO_AT + Vector3(0.05, 0.022, -0.042), Color("6d675c"))
	for x: float in [0.028, 0.072]:
		Build3D.box(self, Vector3(0.022, 0.022, 0.014), RADIO_AT + Vector3(x, -0.024, -0.045), Color("e8e2d4"))
	Build3D.box(self, Vector3(0.005, 0.14, 0.005), RADIO_AT + Vector3(0.08, 0.12, 0.02), Color("c4ccd2"))
	_radio.position = RADIO_AT
	_radio.unit_size = 3.0
	add_child(_radio)
	if DirAccess.dir_exists_absolute(RADIO_MUSIC):
		for file in ResourceLoader.list_directory(RADIO_MUSIC):
			if file.ends_with(".ogg"):
				_stations.append(RADIO_MUSIC + "/" + file)
	_spot(Vector3(0.24, 0.2, 0.14), RADIO_AT, "RADIO",
		func() -> String:
			if _stations.is_empty():
				return "!" + Lang.t("No station has music yet.")
			return Lang.t("Turn the radio on") if _station < 0 else Lang.t("Change the station"),
		_tune)


## Off, then each station in turn.
func _tune() -> String:
	_station += 1
	if _station >= _stations.size():
		_station = -1
	Sfx.play("click")
	_dial.material_override = Build3D.material(Color("ffd98a") if _station >= 0 else Color("6d675c"))
	_radio.stop()
	if _station >= 0:
		var music: AudioStream = load(_stations[_station])
		if music is AudioStreamOggVorbis:
			(music as AudioStreamOggVorbis).loop = true
		_radio.stream = music
		_radio.play()
	return ""


# --- Coffee ---

func _cylinder(parent: Node3D, radius: float, height: float, at: Vector3, colour: Color) -> MeshInstance3D:
	var shape := CylinderMesh.new()
	shape.top_radius = radius
	shape.bottom_radius = radius
	shape.height = height
	shape.material = Build3D.material(colour)
	var piece := MeshInstance3D.new()
	piece.mesh = shape
	piece.position = at
	parent.add_child(piece)
	return piece


func _build_coffee() -> void:
	_mug.position = MUG_AT
	add_child(_mug)
	_cylinder(_mug, 0.04, 0.09, Vector3(0, 0.045, 0), Color("f4f1ea"))
	_coffee = _cylinder(_mug, 0.034, 0.002, Vector3(0, 0.091, 0), Color("4a2a17"))
	var handle := TorusMesh.new()
	handle.inner_radius = 0.018
	handle.outer_radius = 0.028
	handle.material = Build3D.material(Color("f4f1ea"))
	var ear := MeshInstance3D.new()
	ear.mesh = handle
	ear.position = Vector3(0, 0.048, 0.045)
	ear.rotation.z = PI * 0.5
	_mug.add_child(ear)
	Build3D.box(self, Vector3(0.16, 0.05, 0.16), MAKER_AT + Vector3(0, 0.025, 0), Color("2b2e33"))
	Build3D.box(self, Vector3(0.07, 0.24, 0.16), MAKER_AT + Vector3(0.05, 0.17, 0), Color("c8614a"))
	Build3D.box(self, Vector3(0.17, 0.07, 0.16), MAKER_AT + Vector3(0, 0.31, 0), Color("c8614a"))
	_cylinder(self, 0.05, 0.1, MAKER_AT + Vector3(-0.03, 0.1, 0), Color("6b3a22"))
	_lamp = Build3D.box(self, Vector3(0.006, 0.02, 0.02), MAKER_AT + Vector3(-0.088, 0.31, 0), Color("6d675c"))
	_spot(Vector3(0.11, 0.13, 0.12), MUG_AT + Vector3(0, 0.06, 0), "MUG",
		func() -> String:
			if sim.hands_full() or _sipping:
				return ""
			return Lang.t("Drink the coffee") if _full else "!" + Lang.t("The mug is empty."),
		_drink)
	_spot(Vector3(0.18, 0.36, 0.17), MAKER_AT + Vector3(0, 0.18, 0), "COFFEE MAKER",
		func() -> String:
			if _brewing > 0.0:
				return "!" + Lang.t("It is brewing.")
			return "!" + Lang.t("The mug is full.") if _full or _sipping else Lang.t("Make coffee"),
		func() -> String:
			_brewing = BREW
			_lamp.material_override = Build3D.material(Color("ff8a3c"))
			Sfx.play("click")
			return "")


## The mug comes up to the mouth, tips and goes back.
func _drink() -> String:
	_sipping = true
	var player := garage.get_viewport().get_camera_3d()
	var mouth := player.global_transform * Vector3(0.0, -0.13, -0.3)
	var tilted := Vector3(0.0, 0.0, 0.0)
	var toward := player.global_position - mouth
	tilted = Vector3(toward.z, 0, -toward.x).normalized() * -0.9
	var tween := _mug.create_tween().set_trans(Tween.TRANS_SINE)
	tween.tween_property(_mug, "position", mouth, 0.45)
	tween.tween_property(_mug, "rotation", tilted, 0.35)
	tween.tween_callback(func() -> void:
		_full = false
		_coffee.visible = false
		awake = AWAKE
		Sfx.play("success", -14.0)
		said.emit(Lang.t("Coffee! You walk faster for a while.")))
	tween.tween_interval(0.35)
	tween.tween_property(_mug, "rotation", Vector3.ZERO, 0.25)
	tween.tween_property(_mug, "position", MUG_AT, 0.4)
	tween.tween_callback(func() -> void: _sipping = false)
	return ""


func _tick_coffee(delta: float) -> void:
	awake = maxf(0.0, awake - delta)
	if _brewing <= 0.0:
		return
	_brewing -= delta
	if _brewing <= 0.0:
		_full = true
		_coffee.visible = true
		_lamp.material_override = Build3D.material(Color("6d675c"))
		Sfx.play("done", -12.0)


# --- Held buttons: drawing and pasting ---

## Why no paste can go on now, or "".
func _paste_reason() -> String:
	if sim.powered:
		return Lang.t("Turn the rig off first.")
	if sim.upkeep.wear < 0.03:
		return Lang.t("It is in perfect shape.")
	if garage.bench.part_node("cpu") == null or garage.bench.part_node("cooler") == null:
		return Lang.t("The paste goes between a processor and its cooler.")
	return ""


func _aimed_cooler(player: Player) -> bool:
	var under: Node3D = garage.bench.part_node("cpu")
	if under == null:
		under = garage.bench.part_node("cooler")
	if under == null:
		return false
	var home := under.global_position
	var from := player.camera.global_position
	var way := player.camera.project_ray_normal(player.aim_point())
	var to := home - from
	return to.length() < 2.4 and (to - way * to.dot(way)).length() < 0.13


## Whether the mouse buttons belong to one of these now, so that a click does nothing else.
func claims(player: Player) -> bool:
	if sim.tool == "paste":
		return _aimed_cooler(player)
	return not sim.hands_full() and player.aimed_now() == null and _board_point(player).x >= 0.0


## Runs every frame with what is held down. Returns what to say under the crosshair.
func hold(player: Player, left: bool, right: bool, delta: float) -> String:
	if sim.tool == "paste":
		return _squeeze(player, left, delta)
	_squeezing = false
	if not claims(player):
		_last = Vector2(-1, -1)
		return ""
	if left or right:
		_stroke(_board_point(player), right)
		return ""
	_last = Vector2(-1, -1)
	if _ink_changed and drawing_path != "":
		_ink_changed = false
		_ink.save_png(drawing_path)
	return Lang.t("Hold to draw  ·  Right click: erase")


func _squeeze(player: Player, left: bool, delta: float) -> String:
	var aimed := _aimed_cooler(player)
	if not aimed:
		_squeezing = false
		return ""
	var reason := _paste_reason()
	if reason != "":
		return "!" + reason
	if left:
		if _cooler == null:
			_lift_cooler()
		_squeezing = true
		_paste += delta / 1.6
		if _paste >= SPILL:
			said.emit(Lang.t("Too much paste: it spilled. Start again."))
			Sfx.play("error", -12.0)
			_paste = 0.0
			_squeezing = false
		_draw_bead()
		return ""
	if _squeezing:
		_squeezing = false
		if _paste >= ENOUGH and _paste <= 1.0:
			_put_cooler_back()
			said.emit(Lang.t("Just right. Good as new."))
			sim.service()
	return Lang.t("Hold to squeeze the paste")


func _lift_cooler() -> void:
	_cooler = garage.bench.part_node("cooler")
	_cooler_home = _cooler.position
	var cpu: Node3D = garage.bench.part_node("cpu")
	var box := cpu.global_transform * Build3D.bounds(cpu)
	_bead.position = Vector3(box.get_center().x, box.end.y, box.get_center().z)
	_cooler.create_tween().tween_property(_cooler, "position", _cooler_home + Vector3(0, LIFT, 0), 0.2)
	Sfx.play("remove", -10.0)


func _put_cooler_back() -> void:
	if is_instance_valid(_cooler):
		_cooler.create_tween().tween_property(_cooler, "position", _cooler_home, 0.25)
		Sfx.play("seat", -10.0)
	_cooler = null
	_paste = 0.0
	_squeezing = false
	_bead.visible = false


func _draw_bead() -> void:
	_bead.visible = _paste > 0.0
	var wide := 0.004 + 0.02 * _paste
	_bead.scale = Vector3(wide, wide * 0.4, wide)
