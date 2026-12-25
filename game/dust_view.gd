class_name DustView
extends Node3D
## The dust as a grey film on the PC and the bench, as much as the sim says, and the air that blows it off.

const CLUMPS := 220
const REACH := 2.2
const WIDTH := 0.075 ## Half angle of the jet: metres it spreads per metre, plus NOZZLE.
const NOZZLE := 0.035
const STRENGTH := 3.0 ## Seconds^-1: how fast a clump under the jet gives way.

var sim: GameSim
var bench: Node3D
var _at: Array[Vector3] = [] ## Where each clump of the film lies.
var _held_on: Array[float] = [] ## How much of each clump is left, 0 when it is gone.
var _layout := ""
var _parts := {} ## slot -> {"id", "born", "film"}: each part collects dust from the day it goes in.
var _settled := 0.0 ## All the dust that has fallen since the scene opened.
var _dust_before := -1.0
var _cover := PackedFloat32Array() ## Film in each cell of AREA.
var _stamped: Array[float] = [] ## What each clump has already put into the film.
var _dirty := true
var _rng := RandomNumberGenerator.new()
var _flying := 0

const AREA := Rect2(-0.72, -2.72, 1.44, 0.74) ## What the film covers, seen from above (x, z).
const CELLS := Vector2i(144, 74)
const SPREAD := 8 ## Cells around a clump that its share of the film reaches.
const COLUMNS := 20 ## The clumps lie on a loose grid that never moves: what was blown off stays off.
const SETTLES := 0.3 ## Of new dust, what it takes to coat a part just put in as much as the rest.
const BITS := 24 ## Tufts of lint in the air at once, at most.

const FILM := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, specular_disabled, shadows_disabled;
uniform sampler2D mask : filter_linear, repeat_disable;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform vec4 area;
uniform float coat = 1.0;
varying vec3 at;
varying float up;
void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up = normalize(mat3(MODEL_MATRIX) * NORMAL).y;
	// A hair toward the eye, along the line of sight: same place on screen, and it never fights the part for depth.
	vec3 eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	VERTEX += (eye - VERTEX) * 0.0015;
}
void fragment() {
	float held = texture(mask, (at.xz - area.xy) / area.zw).r;
	float patches = texture(grain, at.xz * 2.7).r;
	float fine = texture(grain, at.xz * 17.0 + vec2(at.y * 9.0)).r;
	// It settles on what looks up; walls keep only a trace.
	float lies = mix(0.12, 1.0, smoothstep(0.2, 0.95, up));
	ALPHA = clamp(coat * held * lies * mix(0.45, 1.0, smoothstep(0.15, 0.8, patches)) * mix(0.8, 1.15, fine), 0.0, 0.78);
	ALBEDO = mix(vec3(0.27, 0.25, 0.22), vec3(0.43, 0.405, 0.365), fine);
	ROUGHNESS = 1.0;
}
"""

static var _material: StandardMaterial3D
static var _film: ShaderMaterial
static var _mask: ImageTexture


## A tuft of lint: a few curled fibres, drawn here so that there is no texture to ship.
static func material() -> StandardMaterial3D:
	if _material != null:
		return _material
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var image := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.4, 0.375, 0.34, 0.0))
	for strand in 55:
		var at := Vector2(32, 32) + Vector2.from_angle(rng.randf() * TAU) * rng.randf() * 17.0
		var heading := rng.randf() * TAU
		var shade := rng.randf_range(0.75, 1.2)
		for step in rng.randi_range(8, 22):
			heading += rng.randf_range(-0.45, 0.45)
			at += Vector2.from_angle(heading)
			var pixel := Vector2i(at).clamp(Vector2i.ZERO, Vector2i(63, 63))
			var alpha := minf(1.0, image.get_pixelv(pixel).a + 0.3)
			image.set_pixelv(pixel, Color(0.4 * shade, 0.375 * shade, 0.34 * shade, alpha))
	image.generate_mipmaps()
	_material = StandardMaterial3D.new()
	_material.albedo_texture = ImageTexture.create_from_image(image)
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_material.roughness = 1.0
	return _material


## The grey coat laid over the parts, thinner where it has been blown off.
static func film() -> ShaderMaterial:
	if _film != null:
		return _film
	var noise := FastNoiseLite.new()
	noise.seed = 9
	noise.frequency = 0.035
	noise.fractal_octaves = 4
	var grain := noise.get_seamless_image(128, 128)
	grain.generate_mipmaps()
	_mask = ImageTexture.create_from_image(Image.create(CELLS.x, CELLS.y, false, Image.FORMAT_L8))
	_film = ShaderMaterial.new()
	_film.shader = Shader.new()
	_film.shader.code = FILM
	_film.set_shader_parameter("mask", _mask)
	_film.set_shader_parameter("grain", ImageTexture.create_from_image(grain))
	_film.set_shader_parameter("area", Vector4(AREA.position.x, AREA.position.y, AREA.size.x, AREA.size.y))
	return _film


func setup(p_sim: GameSim, p_bench: Node3D) -> void:
	sim = p_sim
	bench = p_bench
	_at.resize(CLUMPS)
	_held_on.resize(CLUMPS)
	_held_on.fill(0.0)
	_stamped.resize(CLUMPS)
	_stamped.fill(0.0)
	_cover.resize(CELLS.x * CELLS.y)
	film()
	_scatter()
func _process(_delta: float) -> void:
	if sim == null:
		return
	if _dust_before >= 0.0:
		_settled += maxf(0.0, sim.upkeep.dust - _dust_before)
	_dust_before = sim.upkeep.dust
	var layout := str([sim.rig.slots, sim.plugged, sim.powered, sim.held])
	if layout != _layout:
		_coat()
		_layout = layout
	_match(roundi(sim.upkeep.dust * CLUMPS))
	for part: Dictionary in _parts.values():
		(part.film as ShaderMaterial).set_shader_parameter("coat", clampf((_settled - part.born) / SETTLES, 0.0, 1.0))
	if _dirty:
		_upload()


func _scatter() -> void:
	_rng.seed = 11
	var rows := CLUMPS / COLUMNS
	for i in CLUMPS:
		var cell := Vector2(i % COLUMNS + _rng.randf(), i / COLUMNS + _rng.randf()) / Vector2(COLUMNS, rows)
		_at[i] = Vector3(lerpf(-0.66, 0.66, cell.x), Garage.BENCH_TOP, lerpf(-2.64, -2.04, cell.y))


## Lays the film over what is on the bench, and finds how high each clump lies so that the air hits what is seen.
func _coat() -> void:
	var opening := _layout == ""
	var roots := {} ## node of a part -> its slot
	for slot: String in sim.rig.slots:
		var id := sim.rig.part_in(slot)
		var node: Node3D = bench.part_node(slot)
		if id == "" or node == null:
			_parts.erase(slot)
			continue
		if not _parts.has(slot) or _parts[slot].id != id:
			# What was there when the garage opened has had its dust for a while.
			_parts[slot] = {"id": id, "born": -SETTLES if opening else _settled, "film": film().duplicate()}
		roots[node] = slot
	var tops: Array[AABB] = []
	for mesh: MeshInstance3D in Build3D.meshes(bench):
		var slot := ""
		var skip := false
		var up: Node = mesh
		while up != bench:
			# Cables and the outlines of what could be installed stay clean.
			skip = skip or up == bench.cables or up in bench._ghosts.values()
			if slot == "" and roots.has(up):
				slot = roots[up]
			up = up.get_parent()
		if skip or mesh.mesh == null or not mesh.is_visible_in_tree():
			continue
		var paint: ShaderMaterial = film() if slot == "" else _parts[slot].film
		mesh.set_meta("overlay", paint)
		mesh.material_overlay = paint
		var box := mesh.global_transform * mesh.get_aabb()
		if box.end.y > Garage.BENCH_TOP + 0.03 and box.end.y < Garage.BENCH_TOP + 0.25 and box.size.x < 0.9:
			tops.append(box)
	for i in CLUMPS:
		_at[i].y = Garage.BENCH_TOP
		for box in tops:
			if _at[i].x >= box.position.x and _at[i].x <= box.end.x and _at[i].z >= box.position.z and _at[i].z <= box.end.z:
				_at[i].y = maxf(_at[i].y, box.end.y)


## Adds `amount` of one clump's share to the film around where it lies.
func _stamp(i: int, amount: float) -> void:
	var at := Vector2(_at[i].x, _at[i].z)
	var centre := Vector2i((at - AREA.position) / AREA.size * Vector2(CELLS))
	for y in range(maxi(0, centre.y - SPREAD), mini(CELLS.y, centre.y + SPREAD + 1)):
		for x in range(maxi(0, centre.x - SPREAD), mini(CELLS.x, centre.x + SPREAD + 1)):
			var near := 1.0 - Vector2(x - centre.x, y - centre.y).length() / SPREAD
			if near > 0.0:
				_cover[y * CELLS.x + x] += near * near * 0.6 * amount
	_dirty = true


func _upload() -> void:
	_dirty = false
	var bytes := PackedByteArray()
	bytes.resize(_cover.size())
	for i in _cover.size():
		bytes[i] = int(clampf(_cover[i], 0.0, 1.0) * 255.0)
	_mask.update(Image.create_from_data(CELLS.x, CELLS.y, false, Image.FORMAT_L8, bytes))


## A place for every clump: mostly on the PC, the rest on the bare bench.
func _lay() -> void:
	_rng.seed = 11
	var parts: Array[AABB] = []
	_cover.fill(0.0)
	_stamped.fill(0.0)
	for mesh: MeshInstance3D in Build3D.meshes(bench):
		if not mesh.is_visible_in_tree() or mesh.mesh == null:
			continue
		var box := mesh.global_transform * mesh.get_aabb()
		if box.end.y < Garage.BENCH_TOP - 0.05:
			continue
		mesh.set_meta("overlay", film())
		mesh.material_overlay = film()
		# The board of the bench itself is wide; what stands on it is the PC.
		if box.end.y > Garage.BENCH_TOP + 0.03 and box.size.x < 0.9:
			parts.append(box)
	for i in CLUMPS:
		var x := _rng.randf_range(-0.66, 0.66)
		var z := _rng.randf_range(-2.64, -2.04)
		if not parts.is_empty() and i % 4 != 0:
			var on: AABB = parts[_rng.randi_range(0, parts.size() - 1)]
			x = _rng.randf_range(on.position.x, on.end.x)
			z = _rng.randf_range(on.position.z, on.end.z)
		_at[i] = Vector3(x, Garage.BENCH_TOP, z)
		_draw_clump(i)


## Adds or takes clumps until there are `wanted`: dust settles by itself and others clean too.
func _match(wanted: int) -> void:
	var there: Array[int] = []
	var gone: Array[int] = []
	for i in CLUMPS:
		(there if _held_on[i] > 0.0 else gone).append(i)
	while there.size() < wanted and not gone.is_empty():
		var i: int = gone.pop_at(randi() % gone.size())
		there.append(i)
		_held_on[i] = 1.0
		_draw_clump(i)
	while there.size() > wanted:
		var i: int = there.pop_at(randi() % there.size())
		_held_on[i] = 0.0
		_draw_clump(i)


func _draw_clump(i: int) -> void:
	var left := _held_on[i]
	if left != _stamped[i]:
		_stamp(i, left - _stamped[i])
		_stamped[i] = left


func _hit(i: int, from: Vector3, way: Vector3) -> bool:
	if _held_on[i] <= 0.0:
		return false
	var to := _at[i] - from
	var along := to.dot(way)
	return along > 0.0 and along < REACH and (to - way * along).length() < NOZZLE + along * WIDTH


## Whether there is dust where the player looks.
func aimed(from: Vector3, way: Vector3) -> bool:
	for i in CLUMPS:
		if _hit(i, from, way):
			return true
	return false


## A tuft torn off: it tumbles away from the air, falls and is gone.
func _fly(from: Vector3, way: Vector3) -> void:
	if _flying >= BITS:
		return
	_flying += 1
	var bit := MeshInstance3D.new()
	var quad := PlaneMesh.new()
	quad.size = Vector2.ONE * randf_range(0.012, 0.028)
	quad.material = material()
	bit.mesh = quad
	bit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(bit)
	var start := from + Vector3(0, 0.03, 0)
	bit.global_position = start
	var away := Vector3(way.x, 0, way.z).normalized().rotated(Vector3.UP, randf_range(-0.7, 0.7)) * randf_range(0.18, 0.45)
	var lift := randf_range(0.05, 0.14)
	var spin := Vector3(randf_range(-9, 9), randf_range(-6, 6), randf_range(-9, 9))
	var tween := bit.create_tween()
	tween.tween_method(func(t: float) -> void:
		bit.global_position = start + away * (1.0 - (1.0 - t) * (1.0 - t)) + Vector3(0, lift * sin(t * PI) - 0.04 * t, 0)
		bit.rotation = spin * t
		bit.scale = Vector3.ONE * minf(1.0, (1.0 - t) * 3.0), 0.0, 1.0, randf_range(0.45, 0.8))
	tween.tween_callback(func() -> void:
		_flying -= 1
		bit.queue_free())


## Blows along the aim for `delta` seconds and tells the sim what came off.
func blow(from: Vector3, way: Vector3, delta: float) -> void:
	var gone := 0
	for i in CLUMPS:
		if not _hit(i, from, way):
			continue
		_held_on[i] -= delta * STRENGTH
		if _held_on[i] <= 0.0:
			_held_on[i] = 0.0
			gone += 1
			_fly(_at[i], way)
		_draw_clump(i)
	if gone == 0:
		return
	var left := _held_on.filter(func(value: float) -> bool: return value > 0.0).size()
	# The last clump takes the rest of the number with it.
	sim.blow(sim.upkeep.dust if left == 0 else float(gone) / CLUMPS)
	Sfx.play("pickup", -16.0)
