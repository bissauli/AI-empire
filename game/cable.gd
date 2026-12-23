class_name Cable
extends Node3D
## One cable: a plug at each end and a bundle of wires along a smoothed path.
## Metres, in the space of the parent node.

## ROUND: a single jacket or a tight round bundle. LOOSE: bare wires held by zip ties.
## RIBBON: flat and tight. SLEEVED: every wire in a woven sleeve, kept apart by combs.
enum Style { ROUND, LOOSE, RIBBON, SLEEVED }

const SIDES := 5
const SAMPLE := 0.006 ## Spacing of the smoothed path before it is thinned out.
const BEND := 0.14 ## Radians of turn that earn another ring of vertices.
const LONGEST := 0.05 ## A straight stretch still gets a ring this often.
const GATHER := 0.035 ## Distance over which the wires go from connector pins to bundle.
const SHADER := "
shader_type spatial;
%s
void fragment() {
	%s
	// COLOR.a marks woven sleeves. The weave fades out before it can shimmer.
	vec2 w = vec2(UV.x * 5.0, UV.y * 650.0);
	float weave = 0.5 + 0.5 * sin((w.x + w.y) * PI) * sin((w.x - w.y) * PI);
	float near = clamp(1.0 - fwidth(w.y) * 0.9, 0.0, 1.0);
	ALBEDO = COLOR.rgb * mix(1.0, mix(0.9, 0.55 + 0.7 * weave, near), COLOR.a);
	ROUGHNESS = mix(0.4, 0.88, COLOR.a);
}"

static var _material: ShaderMaterial
static var _shaders := {} ## growing -> Shader. Compiling one per cable would stall the browser.

var path := PackedVector3Array() ## Centre line, for tests.
var _distance := PackedFloat32Array()
var _far_plug: Node3D
var _mesh := MeshInstance3D.new()


## `spec`: from, to (Transform3D, +Y out along the cable, +X the wide side), plugs [near, far] ("" for none),
## style, cols, rows, pitch, radius, colors, via (waypoints), neck (plug length), ground (Callable: point -> floor height).
static func make(spec: Dictionary) -> Cable:
	var cable := Cable.new()
	cable._build(spec)
	return cable


## Grows the cable from its first end; the far plug snaps in at the end.
func plug_in(delay: float, seconds: float = 0.45) -> void:
	var growing := growing_material()
	growing.set_shader_parameter("reveal", 0.0)
	_mesh.material_override = growing
	if _far_plug != null:
		_far_plug.visible = false
	var tween := create_tween()
	tween.tween_interval(delay)
	tween.tween_method(func(value: float) -> void: growing.set_shader_parameter("reveal", value), 0.0, _distance[-1], seconds).set_trans(Tween.TRANS_SINE)
	tween.tween_callback(func() -> void:
		_mesh.material_override = null
		if _far_plug != null:
			_far_plug.visible = true
		Sfx.play("plug"))


func _build(spec: Dictionary) -> void:
	var from: Transform3D = spec.from
	var to: Transform3D = spec.to
	var plugs: Array = spec.plugs
	var neck: float = spec.get("neck", 0.011)
	for i in 2:
		if plugs[i] != "":
			var plug := Build3D.model(self, "res://assets/models/plugs/plug_%s.glb" % plugs[i], Vector3.ZERO)
			plug.transform = [from, to][i]
			if i == 1:
				_far_plug = plug
	var a := from.origin + from.basis.y.normalized() * (neck if plugs[0] != "" else 0.0)
	var b := to.origin + to.basis.y.normalized() * (neck if plugs[1] != "" else 0.0)
	var points: Array[Vector3] = [a, a + from.basis.y.normalized() * 0.016]
	points.append_array(spec.via)
	points.append_array([b + to.basis.y.normalized() * 0.016, b])
	var count: int = spec.cols * spec.rows
	var radius: float = spec.radius
	var half_height: float = radius
	if count > 1:
		half_height = radius * (1.15 * sqrt(count)) if spec.style in [Style.ROUND, Style.LOOSE] else spec.pitch * 0.43 * (spec.rows - 1) + radius
	path = _thin(_settle(_spline(points), spec.get("ground", Callable()), half_height))
	_distance.resize(path.size())
	for i in range(1, path.size()):
		_distance[i] = _distance[i - 1] + path[i].distance_to(path[i - 1])
	_mesh.mesh = _bundle(spec, _frames(from.basis.x.normalized(), to.basis.x.normalized()))
	add_child(_mesh)


## Hermite curve through every point, sampled every SAMPLE metres.
static func _spline(points: Array[Vector3]) -> PackedVector3Array:
	var result := PackedVector3Array()
	for i in points.size() - 1:
		var p1 := points[i]
		var p2 := points[i + 1]
		var length := p1.distance_to(p2)
		# Tangents scaled to the segment keep short end pieces from overshooting.
		var m1 := (p2 - points[maxi(i - 1, 0)]).normalized() * length
		var m2 := (points[mini(i + 2, points.size() - 1)] - p1).normalized() * length
		var steps := maxi(2, int(length / SAMPLE))
		for step in steps:
			var t := step / float(steps)
			var t2 := t * t
			var t3 := t2 * t
			result.append(p1 * (2 * t3 - 3 * t2 + 1) + m1 * (t3 - 2 * t2 + t) + p2 * (3 * t2 - 2 * t3) + m2 * (t3 - t2))
	result.append(points[-1])
	return result


## Rounds the bends the way a stiff cable would, and rests it on whatever is below.
static func _settle(line: PackedVector3Array, ground: Callable, half_height: float) -> PackedVector3Array:
	for pass_index in 10:
		for i in range(3, line.size() - 3):
			var point := line[i].lerp((line[i - 1] + line[i + 1]) * 0.5, 0.6)
			if ground.is_valid():
				point.y = maxf(point.y, ground.call(point) + half_height)
			line[i] = point
	return line


## Keeps a point only where the cable has turned enough, or after a long straight stretch.
static func _thin(line: PackedVector3Array) -> PackedVector3Array:
	var kept := PackedVector3Array([line[0]])
	var last := 0
	for i in range(1, line.size() - 1):
		var turned := (line[last + 1] - line[last]).angle_to(line[i + 1] - line[i])
		if turned > BEND or line[i].distance_to(line[last]) > LONGEST:
			kept.append(line[i])
			last = i
	kept.append(line[-1])
	return kept


func _tangent(i: int) -> Vector3:
	return (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()


## Carries the wide direction along the path and spreads the leftover twist evenly.
func _frames(start: Vector3, finish: Vector3) -> PackedVector3Array:
	var sides := PackedVector3Array()
	var tangent := _tangent(0)
	var side := (start - tangent * start.dot(tangent)).normalized()
	for i in path.size():
		var next := _tangent(i)
		var axis := tangent.cross(next)
		if axis.length() > 0.00001:
			side = side.rotated(axis.normalized(), tangent.angle_to(next))
		tangent = next
		sides.append(side)
	var twist := side.signed_angle_to((finish - tangent * finish.dot(tangent)).normalized(), tangent)
	# A bundle looks the same turned half way, so never twist more than a quarter turn.
	twist = wrapf(twist, -PI / 2.0, PI / 2.0)
	for i in path.size():
		sides[i] = sides[i].rotated(_tangent(i), twist * _distance[i] / _distance[-1])
	return sides


func _bundle(spec: Dictionary, sides: PackedVector3Array) -> ArrayMesh:
	var cols: int = spec.cols
	var rows: int = spec.rows
	var pitch: float = spec.pitch
	var radius: float = spec.radius
	var style: Style = spec.style
	var colors: Array = spec.colors
	var total := _distance[-1]
	var round_radius := radius * 1.15 * sqrt(cols * rows)
	var out := {"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(), "uv": PackedVector2Array(), "i": PackedInt32Array()}
	for strand in cols * rows:
		var grid := Vector2(strand % cols - (cols - 1) / 2.0, strand / cols - (rows - 1) / 2.0)
		var at_pins := grid * pitch
		var together := grid * radius * 2.05
		if style == Style.SLEEVED:
			together = grid * pitch * 0.86
		elif style != Style.RIBBON and cols * rows > 1:
			# Fold the pin grid onto a disc, so neighbours stay neighbours.
			var unit := Vector2(grid.x / maxf(0.5, (cols - 1) / 2.0), grid.y / maxf(0.5, (rows - 1) / 2.0))
			together = Vector2(unit.x * sqrt(1.0 - unit.y * unit.y * 0.5), unit.y * sqrt(1.0 - unit.x * unit.x * 0.5)) * round_radius
		var tint: Color = colors[strand % colors.size()].srgb_to_linear()
		tint.a = 1.0 if style == Style.SLEEVED else 0.0
		var centres := PackedVector3Array()
		for i in path.size():
			var along := _distance[i]
			var blend := smoothstep(0.0, GATHER, minf(along, total - along))
			var offset := at_pins.lerp(together, blend)
			if style == Style.LOOSE:
				offset += Vector2(sin(along * 55.0 + strand * 1.7), cos(along * 47.0 + strand * 2.3)) * radius * 0.55 * blend
			centres.append(path[i] + sides[i] * offset.x + _tangent(i).cross(sides[i]) * offset.y)
		_tube(out, centres, sides, radius, radius, tint)
	# Zip ties around loose wires, combs across sleeved ones.
	if style in [Style.LOOSE, Style.SLEEVED] and cols * rows > 2:
		var next := 0.05
		for i in range(1, path.size() - 1):
			if _distance[i] < next or total - _distance[i] < 0.035:
				continue
			next = _distance[i] + (0.1 if style == Style.LOOSE else 0.085)
			var half := Vector2(round_radius + radius * 1.5, round_radius + radius * 1.5)
			if style == Style.SLEEVED:
				half = Vector2((cols - 1) * pitch * 0.43 + radius * 1.9, (rows - 1) * pitch * 0.43 + radius * 1.9)
			var middle := path[i]
			var forward := _tangent(i) * 0.0016
			_tube(out, PackedVector3Array([middle - forward, middle + forward]), PackedVector3Array([sides[i], sides[i]]), half.x, half.y, Color(0.012, 0.012, 0.013, 0.0), 12 if style == Style.LOOSE else 8)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = out.v
	arrays[Mesh.ARRAY_NORMAL] = out.n
	arrays[Mesh.ARRAY_COLOR] = out.c
	arrays[Mesh.ARRAY_TEX_UV] = out.uv
	arrays[Mesh.ARRAY_INDEX] = out.i
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, resting_material())
	return mesh


## Adds a tube of elliptical section. Bands reuse it with only two rings.
func _tube(out: Dictionary, centres: PackedVector3Array, sides: PackedVector3Array, half_w: float, half_h: float, tint: Color, around: int = SIDES) -> void:
	var base: int = out.v.size()
	var last := centres.size() - 1
	var circle := PackedVector2Array()
	for k in around + 1:
		circle.append(Vector2.from_angle(TAU * k / around))
	for i in centres.size():
		var forward := (centres[mini(i + 1, last)] - centres[maxi(i - 1, 0)]).normalized()
		var side := (sides[i] - forward * sides[i].dot(forward)).normalized()
		var up := forward.cross(side)
		for k in around + 1:
			var across := side * circle[k].x
			var above := up * circle[k].y
			out.v.append(centres[i] + across * half_w + above * half_h)
			out.n.append(across + above)
			out.c.append(tint)
			out.uv.append(Vector2(k / float(around), _distance[i] if last > 1 else 0.0))
			if i < last and k < around:
				var p := base + i * (around + 1) + k
				out.i.append_array([p, p + around + 1, p + 1, p + 1, p + around + 1, p + around + 2])


static func resting_material() -> ShaderMaterial:
	if _material == null:
		_material = growing_material(false)
	return _material


static func growing_material(growing: bool = true) -> ShaderMaterial:
	if not _shaders.has(growing):
		var shader := Shader.new()
		shader.code = SHADER % (["uniform float reveal = 0.0;", "if (UV.y > reveal) { discard; }"] if growing else ["", ""])
		_shaders[growing] = shader
	var result := ShaderMaterial.new()
	result.shader = _shaders[growing]
	return result
