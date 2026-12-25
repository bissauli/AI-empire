class_name FittingView
extends Node3D
## One machine bolted to a hall: its model, the box where it is connected and switched on, its plug and cable, the cold air
## it blows and the dust of its filter. It stands in the hall's space; everything is derived from sim.fittings.

const SPIN_NEAR := 14.0
const EVERY := 0.25 ## Seconds between looks at what changes by itself.
const DIRTY := 0.25 ## Of the filter, from which cleaning it is offered.
## fitting -> the boxes that stop the player: [size, middle]. What hangs on the wall has none, and one walks through the aisle's strips.
const SOLIDS := {
	"wall_ac": [],
	"crac": [[Vector3(1.49, 2.0, 0.90), Vector3(0.085, 1.0, 0.0)]],
	"battery": [[Vector3(1.32, 2.2, 0.86), Vector3(0.0, 1.1, 0.03)]],
	"generator": [[Vector3(2.60, 2.0, 1.23), Vector3(0.0, 1.0, 0.015)]],
	"aisle": [
		[Vector3(0.13, 2.3, 0.13), Vector3(-3.22, 1.15, -1.15)], [Vector3(0.13, 2.3, 0.13), Vector3(3.22, 1.15, -1.15)],
		[Vector3(0.13, 2.3, 0.13), Vector3(-3.22, 1.15, 1.15)], [Vector3(0.13, 2.3, 0.13), Vector3(3.22, 1.15, 1.15)],
	],
}
## fitting -> where to aim at it. The aisle's is its roof: under it are the servers.
const TARGETS := {
	"wall_ac": [Vector3(1.14, 0.60, 0.42), Vector3(0.0, 0.245, 0.21)],
	"crac": [Vector3(1.55, 2.06, 0.98), Vector3(0.085, 1.03, 0.0)],
	"battery": [Vector3(1.38, 2.30, 0.94), Vector3(0.0, 1.15, 0.03)],
	"generator": [Vector3(2.66, 2.06, 1.31), Vector3(0.0, 1.03, 0.015)],
	"aisle": [Vector3(6.50, 0.16, 2.40), Vector3(0.0, 2.32, 0.0)],
}
const BOX_HIGH := 1.35
## fitting -> of each one (the last serves for the rest): where its box is on the wall (X, Z) and where its cable comes out.
const BOXES := {
	"wall_ac": [[Vector2(-0.20, 0.0), Vector3(-0.44, 0.02, 0.05)]],
	"crac": [[Vector2(1.30, -0.55), Vector3(0.72, 0.20, -0.30)]],
	"battery": [[Vector2(-0.95, -0.5), Vector3(-0.60, 0.20, -0.20)], [Vector2(0.90, -0.5), Vector3(0.60, 0.20, -0.20)]],
	"generator": [[Vector2(-1.72, 0.30), Vector3(-1.20, 0.20, 0.35)]],
}
const MOUTH := Vector3(0.0, -0.18, 0.07) ## Of the socket, in the box.
const SHEATH := 0.15 ## From the face of the plug to where its cable leaves.
const THICK := 0.013
## fitting -> [middle, half the width, direction, speed] of each stream of cold air.
const STREAMS := {
	"wall_ac": [[Vector3(0.0, 0.06, 0.24), 0.40, Vector3(0.0, -0.65, 0.8), 1.0]],
	"crac": [[Vector3(0.0, 1.55, 0.48), 0.50, Vector3(0.0, -0.15, 1.0), 1.1], [Vector3(0.0, 3.55, 0.28), 0.36, Vector3(0.0, -0.35, 1.0), 1.0]],
}
## fitting -> [size, middle, pitch] of each patch of dust on its grille.
const GRILLES := {
	"wall_ac": [[Vector2(0.92, 0.15), Vector3(0.0, 0.388, 0.115), -90.0], [Vector2(0.92, 0.20), Vector3(0.0, 0.265, 0.279), 0.0]],
	"crac": [[Vector2(0.52, 0.76), Vector3(-0.312, 0.60, 0.462), 0.0], [Vector2(0.52, 0.76), Vector3(0.312, 0.60, 0.462), 0.0]],
}
const EXHAUST := Vector3(0.72, 5.0, -0.10)

static var _dust: ImageTexture
static var _soft: StandardMaterial3D

var sim: GameSim
var place := ""
var id := ""
var index := 0
var model: Node3D
var box: Node3D ## Null for what needs no current.
var plug: Node3D
var spot: Hotspot ## The machine itself.
var box_spot: Hotspot
var running := false ## Shown: its fans turn and its cold air comes out.
var lit := false
var _shown := "?"
var _wait := 0.0
var _rotors: Array[Node3D] = []
var _cable: Cable
var _handle: Node3D
var _turn := 0.0 ## Of the handle, 0 to 1.
var _air: Array[CPUParticles3D] = []
var _smoke: CPUParticles3D
var _patches: Array[MeshInstance3D] = []
var _grime: StandardMaterial3D


func setup(p_sim: GameSim, p_place: String, p_id: String, p_index: int) -> void:
	sim = p_sim
	place = p_place
	id = p_id
	index = p_index
	transform = Places.fitting_at(id, index)
	model = Garage.dressed(self, "hall_" + id)
	_rotors = Build3D.rotors(model)
	spot = Hotspot.make(TARGETS[id][0], _describe, _use)
	spot.position = TARGETS[id][1]
	spot.visual = func() -> Node3D: return model
	add_child(spot)
	for solid: Array in SOLIDS[id]:
		_solid(solid[0], solid[1])
	for stream: Array in STREAMS.get(id, []):
		_air.append(_stream(stream))
	if GRILLES.has(id):
		_grime = _dusty()
		for grille: Array in GRILLES[id]:
			_patches.append(_patch(grille))
	if id == "generator":
		_smoke = _cloud(Color(0.22, 0.23, 0.26, 0.55), 14, 2.6)
		_smoke.position = EXHAUST
		_smoke.direction = Vector3.UP
		_smoke.initial_velocity_min = 0.35
		_smoke.initial_velocity_max = 0.6
	if BOXES.has(id):
		_build_box()
	refresh()


func _solid(size: Vector3, at: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var solid := BoxShape3D.new()
	solid.size = size
	shape.shape = solid
	body.add_child(shape)
	body.position = at
	add_child(body)


func unit() -> Dictionary:
	return sim.fittings.unit(id, index, place)


func _here() -> bool:
	return place == sim.home


# --- The box, the plug and the cable ---

func _way() -> Array:
	var ways: Array = BOXES[id]
	return ways[mini(index, ways.size() - 1)]


func _build_box() -> void:
	var at: Vector2 = _way()[0]
	box = Garage.dressed(self, "hall_outlet", Vector3(at.x, BOX_HIGH - position.y, at.y))
	_handle = box.find_child("Handle", true, false)
	plug = Garage.dressed(self, "hall_plug")
	if id == "generator": # Far from any wall: on a post.
		Build3D.box(self, Vector3(0.07, BOX_HIGH + 0.12, 0.05), Vector3(at.x, (BOX_HIGH + 0.12) * 0.5, at.y - 0.025), Color("3a4047"))
		Build3D.box(self, Vector3(0.24, 0.015, 0.20), Vector3(at.x, 0.0075, at.y - 0.025), Color("3a4047"))
		_solid(Vector3(0.12, 1.5, 0.12), Vector3(at.x, 0.75, at.y - 0.02))
	box_spot = Hotspot.make(Vector3(0.34, 0.62, 0.20), _describe_box, _use_box)
	box_spot.position = box.position + Vector3(0.0, -0.08, 0.09)
	box_spot.visual = func() -> Node3D: return box
	add_child(box_spot)


## Where the plug is: in its socket, or lying on the floor in front of the box.
func plug_at(plugged: bool) -> Transform3D:
	if plugged:
		return Transform3D(Basis.IDENTITY, box.position + MOUTH)
	var ahead := Vector3(0.35, 0.0, 1.0).normalized()
	return Transform3D(Basis(ahead.cross(Vector3.DOWN).normalized(), ahead, Vector3.DOWN).orthonormalized(), _coil() + ahead * 0.42 + Vector3(0.0, 0.034, 0.0))


## The middle of the coil, on the floor.
func _coil() -> Vector3:
	return Vector3(box.position.x, -position.y, box.position.z + 0.32)


func _lay_cable(plugged: bool) -> Cable:
	var start: Vector3 = _way()[1]
	var floor_y := -position.y + THICK
	var side := signf(box.position.x - start.x)
	var end := plug_at(plugged)
	var leaves := end * Vector3(0.0, -SHEATH + 0.004, 0.0)
	var via: Array[Vector3] = []
	var from := Transform3D(Basis(Vector3.BACK, side * -PI * 0.5), start)
	if id == "wall_ac":
		from.basis = Basis(Vector3.RIGHT, PI)
		via.append(Vector3(start.x, box.position.y + 0.1, 0.025))
		via.append(Vector3(start.x, box.position.y - 0.45, 0.03) if plugged else Vector3(start.x, floor_y + 0.25, 0.04))
	else:
		via.append(Vector3(start.x + side * 0.16, floor_y, start.z))
	if plugged: # It hangs in a loop under the socket.
		var low := leaves.y - 0.22 if id == "wall_ac" else floor_y + 0.02
		via.append(Vector3(lerpf(start.x, leaves.x, 0.65), low, lerpf(start.z, leaves.z, 0.6)))
		via.append(leaves + Vector3(-side * 0.012, -0.16, 0.0))
	else:
		var middle := _coil()
		var first := (Vector2(start.x, start.z) - Vector2(middle.x, middle.z)).angle()
		for i in 21: # Two turns and a half, one over the other.
			var angle := first + i * TAU / 8.0
			var radius := 0.17 - 0.012 * floorf(i / 8.0)
			via.append(Vector3(middle.x + cos(angle) * radius, floor_y + i * 0.0032, middle.z + sin(angle) * radius))
	return Cable.make({"from": from, "to": Transform3D(end.basis * Basis(Vector3.RIGHT, PI), leaves), "plugs": ["", ""], "style": Cable.Style.ROUND,
		"cols": 1, "rows": 1, "pitch": 0.0, "radius": THICK, "colors": [Color("23272c")], "via": via, "ground": func(_at: Vector3) -> float: return -position.y})


# --- What it shows ---

func refresh() -> void:
	var it := unit()
	var here := _here()
	var out := here and sim.power.is_out(sim.power.circuit_of(id, sim), sim)
	running = here and sim.fittings.running(id, index, sim)
	# The bank feeds its own display, and the generator's too is worth seeing in the dark.
	lit = running or (here and it.plugged and not id in Fittings.COOLERS and id != "aisle" and not sim.has_current() and sim.fittings.battery(sim) > 0.0) or id == "aisle" and here and sim.has_current()
	var key := "%s %s %s %s %s %s" % [it.plugged, it.on, running, lit, out, here and sim.has_current()]
	if _grime != null:
		_grime.albedo_color.a = smoothstep(0.05, 1.0, float(it.dirt)) * 0.95
		for patch in _patches:
			patch.visible = it.dirt > 0.05
	if key != _shown:
		var first := _shown == "?"
		_shown = key
		_glow(model, lit)
		if box != null:
			_glow(box.find_child("LampOn", true, false), running)
			_glow(box.find_child("LampOff", true, false), it.plugged and not running and (out or sim.has_current()) and here)
			if _cable == null or bool(_cable.get_meta("plugged")) != bool(it.plugged):
				_connect(it.plugged, not first and is_inside_tree())
		for stream in _air:
			stream.emitting = running
	spot.refresh()
	if box_spot != null:
		box_spot.refresh()


func _connect(plugged: bool, slowly: bool) -> void:
	if _cable != null:
		_cable.free()
	_cable = _lay_cable(plugged)
	_cable.set_meta("plugged", plugged)
	add_child(_cable)
	if slowly:
		_cable.plug_in(0.0, 0.5)
		plug.create_tween().tween_property(plug, "transform", plug_at(plugged), 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	else:
		plug.transform = plug_at(plugged)
		_turn = 1.0 if unit().plugged and unit().on else 0.0


static func _glow(root: Node, on: bool) -> void:
	for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false) + ([root] if root is MeshInstance3D else []):
		for i in mesh.mesh.get_surface_count():
			if mesh.mesh.surface_get_material(i).resource_name == "glow":
				mesh.set_surface_override_material(i, Garage._surface("glow" if on else "glow_off"))


func _process(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		_wait = EVERY
		refresh()
	if _handle != null:
		var it := unit()
		_turn = move_toward(_turn, 1.0 if it.plugged and it.on else 0.0, delta * 5.0)
		_handle.rotation.z = -PI * 0.5 * smoothstep(0.0, 1.0, _turn)
	var working := running
	if id == "generator": # Its engine only runs when the street gives nothing.
		working = _here() and sim.events.happening("blackout") and sim.fittings.generator_on(sim)
		_smoke.emitting = working
		model.position = Vector3(randf_range(-0.001, 0.001), 0.0, randf_range(-0.001, 0.001)) if working else Vector3.ZERO
	if not working:
		return
	var camera := get_viewport().get_camera_3d()
	if camera != null and camera.global_position.distance_to(global_position) < SPIN_NEAR:
		Build3D.spin(_rotors, delta)


## It comes out of nothing when it is bought.
func pop() -> void:
	model.scale = Vector3.ONE * 0.6
	model.create_tween().tween_property(model, "scale", Vector3.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# --- What can be done with it ---

func _describe() -> String:
	if sim.hands_full():
		return ""
	var it: Dictionary = Fittings.LIST[id]
	if _here() and id in Fittings.COOLERS and unit().dirt > DIRTY:
		return Lang.t("Clean the filter (%d%% clean)", [int(100.0 - unit().dirt * 100.0)])
	var called := Lang.t(it.name)
	if float(it.cooling) > 0.0:
		return "!" + Lang.t("%s: keeps %s W cool, uses %d W", [called, Hud._thousands(GameSim.heat_held(float(it.cooling))), int(it.watts)])
	if float(it.watts) > 0.0:
		return "!" + Lang.t("%s: %s, %d W", [called, Lang.t(it.note), int(it.watts)])
	return "!%s: %s" % [called, Lang.t(it.note)]


func _use() -> String:
	if not id in Fittings.COOLERS:
		return ""
	var reason := sim.clean_fitting(id, index)
	if reason == "":
		_puff()
		Sfx.play("wipe")
	return reason


func _describe_box() -> String:
	if not _here():
		return ""
	var it := unit()
	if not it.plugged:
		return Lang.t("Connect the %s", [Lang.t(Fittings.LIST[id].name).to_lower()])
	if id in Fittings.COOLERS:
		return Lang.t("Switch off") if it.on else Lang.t("Switch on")
	if id == "battery":
		return "!" + Lang.t("Connected. Charged: %d%%", [int(sim.fittings.battery(sim) * 100.0)])
	return "!" + Lang.t("Connected. It starts by itself in a blackout.")


func _use_box() -> String:
	if not unit().plugged:
		return sim.plug_fitting(id, index)
	var was: bool = unit().on
	var reason := sim.toggle_fitting(id, index)
	if unit().on != was:
		Sfx.play("power_off" if was else "power_on", -10.0)
	return reason


# --- Air, smoke and dust ---

static func _soft_material() -> StandardMaterial3D:
	if _soft == null:
		var fade := Gradient.new()
		fade.set_color(0, Color.WHITE)
		fade.set_color(1, Color(1, 1, 1, 0))
		var round_spot := GradientTexture2D.new()
		round_spot.gradient = fade
		round_spot.fill = GradientTexture2D.FILL_RADIAL
		round_spot.fill_from = Vector2(0.5, 0.5)
		round_spot.fill_to = Vector2(1.0, 0.5)
		_soft = StandardMaterial3D.new()
		_soft.albedo_texture = round_spot
		_soft.vertex_color_use_as_albedo = true
		_soft.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_soft.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_soft.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		_soft.billboard_keep_scale = true
	return _soft


static func _make_cloud(tint: Color, amount: int, life: float) -> CPUParticles3D:
	var cloud := CPUParticles3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 0.42
	quad.material = _soft_material()
	cloud.mesh = quad
	cloud.emitting = false
	cloud.amount = amount
	cloud.lifetime = life
	cloud.spread = 12.0
	cloud.gravity = Vector3.ZERO
	cloud.local_coords = true
	cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cloud.visibility_range_end = SPIN_NEAR
	var grows := Curve.new()
	grows.add_point(Vector2(0.0, 0.35))
	grows.add_point(Vector2(1.0, 1.0))
	cloud.scale_amount_curve = grows
	var fades := Gradient.new()
	fades.set_color(0, Color(tint, 0.0))
	fades.set_color(1, Color(tint, 0.0))
	fades.add_point(0.2, tint)
	cloud.color_ramp = fades
	return cloud


func _cloud(tint: Color, amount: int, life: float) -> CPUParticles3D:
	var cloud := _make_cloud(tint, amount, life)
	add_child(cloud)
	return cloud


func _stream(spec: Array) -> CPUParticles3D:
	var air := _cloud(Color(0.60, 0.86, 1.0, 0.70), 16, 1.5)
	air.position = spec[0]
	air.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	air.emission_box_extents = Vector3(spec[1], 0.03, 0.01)
	air.direction = spec[2]
	air.initial_velocity_min = spec[3] * 0.7
	air.initial_velocity_max = spec[3]
	return air


## The dust that flies off a filter when it is cleaned.
func _puff() -> void:
	for grille: Array in GRILLES[id]:
		var cloud := _cloud(Color(0.62, 0.57, 0.50, 0.55), 14, 1.1)
		cloud.position = grille[1]
		cloud.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		cloud.emission_box_extents = Vector3(grille[0].x * 0.45, grille[0].y * 0.4, 0.02)
		cloud.direction = Vector3.BACK
		cloud.spread = 40.0
		cloud.initial_velocity_min = 0.3
		cloud.initial_velocity_max = 0.9
		cloud.one_shot = true
		cloud.explosiveness = 0.85
		cloud.emitting = true
		cloud.finished.connect(cloud.queue_free)


## Fluff in clumps over a transparent ground.
static func _dusty() -> StandardMaterial3D:
	if _dust == null:
		var noise := FastNoiseLite.new()
		noise.seed = 5
		noise.frequency = 0.06
		noise.fractal_octaves = 4
		var image := Image.create(128, 128, true, Image.FORMAT_RGBA8)
		for y in 128:
			for x in 128:
				var clump := 0.35 + 0.65 * smoothstep(-0.45, 0.45, noise.get_noise_2d(x, y))
				var grain := 0.5 + 0.5 * noise.get_noise_2d(x * 7.0, y * 7.0)
				var edge := smoothstep(0.0, 0.10, minf(minf(x, 127 - x), minf(y, 127 - y)) / 128.0)
				image.set_pixel(x, y, Color(Color("a89c8a") * (0.75 + 0.35 * grain), clump * edge))
		image.generate_mipmaps()
		_dust = ImageTexture.create_from_image(image)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _dust
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 1.0
	mat.uv1_scale = Vector3.ONE
	return mat


func _patch(grille: Array) -> MeshInstance3D:
	var patch := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = grille[0]
	patch.mesh = quad
	patch.material_override = _grime
	patch.position = grille[1]
	patch.rotation_degrees.x = grille[2]
	patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	patch.visible = false
	add_child(patch)
	return patch


## One of each effect, to draw them while the game loads.
static func rehearse(parent: Node3D) -> void:
	var cloud := _make_cloud(Color.WHITE, 2, 1.0)
	parent.add_child(cloud)
	cloud.scale = Vector3.ONE * 0.01
	cloud.preprocess = 0.5
	cloud.emitting = true
	Build3D.box(parent, Vector3.ONE * 0.001, Vector3.ZERO, Color.BLACK).material_override = _dusty()
