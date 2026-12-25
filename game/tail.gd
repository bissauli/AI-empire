class_name Tail
extends RefCounted
## A tail that hangs, swings and lags behind her like real hair. A few points on a chain fall, are pulled towards the
## pose of her mood, keep their distances and stay out of her clothes; the bones follow them.
## At ease it is loose and gravity shapes it. Only a fright makes it stiff.

const STEP := 1.0 / 120.0
const GRAVITY := 7.0
const LINK := 0.92 ## Share of each correction that goes back up the tail.
const SPLIT := 4 ## The segment of the middle chain that carries the locks of each side.
const SEAT_EDGE := 0.175 ## Radius of the stool.
const SEAT_TOP := 0.50 ## Its height, with room for the hair.
const TIED := 0.42 ## Radians a lock of the sides may part from the middle of the tail.
const FLOOR := 0.045
const CURVE := 0.19 ## Radius with which it comes to lie on the floor.
const GRIP := 6.0 ## How much the floor holds what lies on it.
const TURNING := 2.5 ## Radians per second a piece may turn there.
const DRAG := 30.0 ## And how soon it stops there.
const FASTEST := 3.5 ## Metres per second.
const RESET := 0.6 ## Metres in one frame from which she was moved and did not walk.
## Mood -> how it is held:
## rise: how high it points at the root and at the tip, in degrees. hold: how firmly, at the root and at the tip.
## wag: how far to each side and how many times per second. wrap: how much it goes round her leg. air: how soon it calms down.
const POSES := {
	"calm": {"rise": Vector2(-22, -80), "hold": Vector2(420, 14), "wag": Vector2(0.13, 0.28), "wrap": 0.0, "air": 2.8, "puff": 1.0},
	"glad": {"rise": Vector2(-6, -72), "hold": Vector2(480, 18), "wag": Vector2(0.42, 0.75), "wrap": 0.0, "air": 2.0, "puff": 1.0},
	"happy": {"rise": Vector2(14, -58), "hold": Vector2(620, 24), "wag": Vector2(0.95, 1.15), "wrap": 0.0, "air": 1.9, "puff": 1.04},
	"alert": {"rise": Vector2(-4, -66), "hold": Vector2(520, 24), "wag": Vector2(0.08, 0.35), "wrap": 0.0, "air": 2.8, "puff": 1.0},
	"cross": {"rise": Vector2(-10, -60), "hold": Vector2(560, 30), "wag": Vector2(0.60, 0.55), "wrap": 0.0, "air": 3.4, "puff": 1.05},
	"fright": {"rise": Vector2(40, 56), "hold": Vector2(1500, 900), "wag": Vector2(0.0, 1.0), "wrap": 0.0, "air": 26.0, "puff": 1.22},
	"hide": {"rise": Vector2(-34, -128), "hold": Vector2(700, 260), "wag": Vector2(0.03, 0.3), "wrap": 0.9, "air": 7.0, "puff": 0.92},
}
const MOOD := {
	"smile": "glad", "grin": "glad", "wink": "glad", "cat": "glad", "happy": "happy", "focus": "alert", "oh": "alert", "wow": "fright",
	"angry": "cross", "pout": "cross", "sad": "hide", "scolded": "hide",
}
## Depth behind her and half width of her clothes at 1.0, 0.9 ... 0.3 m, as build_crew.py prints them.
const OUTLINES := {
	"engineer": [[0.162, 0.236], [0.162, 0.236], [0.074, 0.232], [0.059, 0.173], [0.067, 0.153], [0.08, 0.148], [0.086, 0.152], [0.088, 0.144]],
	"electrician": [[0.096, 0.195], [0.096, 0.206], [0.074, 0.198], [0.059, 0.158], [0.067, 0.149], [0.08, 0.148], [0.086, 0.152], [0.088, 0.146]],
	"cleaner": [[0.111, 0.174], [0.116, 0.192], [0.117, 0.22], [0.136, 0.227], [0.158, 0.228], [0.189, 0.254], [0.223, 0.279], [0.093, 0.142]],
	"curator": [[0.107, 0.172], [0.125, 0.211], [0.124, 0.226], [0.132, 0.226], [0.147, 0.218], [0.163, 0.234], [0.063, 0.127], [0.091, 0.136]],
	"network": [[0.152, 0.24], [0.159, 0.24], [0.074, 0.24], [0.059, 0.172], [0.068, 0.151], [0.08, 0.148], [0.086, 0.152], [0.091, 0.147]],
	"assembler": [[0.093, 0.201], [0.096, 0.209], [0.074, 0.194], [0.059, 0.171], [0.067, 0.152], [0.08, 0.148], [0.086, 0.152], [0.088, 0.144]],
	"cooler": [[0.115, 0.177], [0.188, 0.239], [0.22, 0.24], [0.252, 0.327], [0.311, 0.332], [0.12, 0.2], [0.085, 0.15], [0.078, 0.136]],
	"support": [[0.121, 0.209], [0.132, 0.204], [0.132, 0.223], [0.15, 0.261], [0.155, 0.252], [0.085, 0.15], [0.061, 0.161], [0.085, 0.15]],
	"courier": [[0.065, 0.136], [0.093, 0.162], [0.087, 0.171], [0.065, 0.181], [0.063, 0.186], [0.057, 0.159], [0.085, 0.135], [0.088, 0.133]],
}

var pose := "calm"
var seat := 0.0 ## 0 standing to 1 on a stool, which the tail hangs behind.
var stool := Vector3.INF ## The middle of the stool on the floor, in the world, while she sits on it.
var stiffness := 0.0 ## 0 loose to 1 rigid, for tests.
var _figure: Node3D
var _bones: Skeleton3D
var _rest := {}
var _chains: Array[Dictionary] = [] ## The middle one, then the locks of each side.
var _hips := 0
var _now := {} ## The pose on show, on its way to the wanted one.
var _beat := 0.0
var _time := randf() * 20.0
var _flick := 3.0
var _side := 1.0
var _lively := 1.0
var _outline: Array = []
var _ready := false


func setup(figure: Node3D, bones: Skeleton3D, rest: Dictionary, role: String, lively: float) -> void:
	_figure = figure
	_bones = bones
	_rest = rest
	_lively = lively
	_side = 1.0 if role.length() % 2 == 0 else -1.0
	_outline = OUTLINES.get(role, [])
	_hips = rest["Hips"][0]
	_now = (POSES["calm"] as Dictionary).duplicate()
	for head: String in ["Tail", "TailL", "TailR"]:
		var names: Array[String] = []
		if rest.has(head):
			names.append(head)
		while rest.has("%s.%03d" % [head, names.size() + (0 if rest.has(head) else 1)]):
			names.append("%s.%03d" % [head, names.size() + (0 if rest.has(head) else 1)])
		if names.size() < 2:
			continue
		var chain := {"names": names, "ways": [], "long": [], "at": PackedVector3Array(), "speed": PackedVector3Array(), "side": {"Tail": 0.0, "TailL": -1.0, "TailR": 1.0}[head]}
		for i in names.size():
			var from: Vector3 = rest[names[i]][3]
			var way: Vector3 = (rest[names[i + 1]][3] - from) if i + 1 < names.size() else chain.ways[i - 1] * chain.long[i - 1]
			chain.ways.append(way.normalized())
			chain.long.append(way.length())
		_chains.append(chain)


func _wanted(mood: String, pace: float) -> String:
	var wanted: String = MOOD.get(mood, "calm")
	return "calm" if wanted == "glad" and pace > 0.3 else wanted


func update(mood: String, pace: float, delta: float) -> void:
	if _chains.is_empty() or not _bones.is_inside_tree():
		return
	delta = minf(delta, 0.1)
	_time += delta
	pose = _wanted(mood, pace)
	var goal: Dictionary = POSES[pose]
	var haste := 1.0 - exp(-(26.0 if pose == "fright" else 7.0 if pose == "hide" else 4.0) * delta)
	for key: String in goal:
		_now[key] = lerp(_now[key], goal[key], haste)
	stiffness = clampf(inverse_lerp(300.0, 900.0, (_now.hold as Vector2).y), 0.0, 1.0)
	_beat += delta * TAU * (_now.wag as Vector2).y * _lively
	# Now and then it flicks by itself, as an animal's does.
	_flick -= delta
	var kick := 0.0
	if _flick < 0.0:
		_flick = randf_range(3.0, 8.0)
		if pose in ["calm", "glad", "alert"]:
			kick = randf_range(0.3, 0.6) * (1.0 if randf() < 0.5 else -1.0)
	var skin := _bones.global_transform
	var size := skin.basis.get_scale().x
	var turn := _bones.get_bone_global_pose(_hips).basis.get_rotation_quaternion() * (_rest["Hips"][2] as Quaternion).inverse()
	var body := skin.basis.get_rotation_quaternion() * turn
	var hips := skin * _bones.get_bone_global_pose(_hips).origin
	# On her way down or up she lifts it over the stool.
	var lift := smoothstep(0.0, 0.3, seat) * (1.0 - smoothstep(0.72, 1.0, seat))
	var sway := sin(_beat) * (_now.wag as Vector2).x + 0.05 * sin(_time * 0.9) + 0.03 * sin(_time * 2.1)
	for c in _chains.size():
		var chain := _chains[c]
		var middle := _chains[0]
		var at: PackedVector3Array = chain.at
		var speed: PackedVector3Array = chain.speed
		var n: int = chain.names.size()
		var root: Vector3
		if c == 0:
			root = hips + body * ((_rest[chain.names[0]][3] - _rest["Hips"][3]) * size)
		else:
			var bone: String = middle.names[SPLIT - 1]
			root = (middle.at as PackedVector3Array)[SPLIT - 1] + (middle.turns[SPLIT - 1] as Quaternion) * ((_rest[chain.names[0]][3] - _rest[bone][3]) * size)
		var ways := PackedVector3Array()
		var holds := PackedFloat32Array()
		for i in n:
			if c == 0:
				var t := i / float(n - 1)
				var rise := deg_to_rad(lerpf((_now.rise as Vector2).x, (_now.rise as Vector2).y, smoothstep(0.0, 0.6, t)))
				rise = lerpf(rise, deg_to_rad(lerpf(30.0, 5.0, t)), lift)
				var way := Vector3(0.0, sin(rise), cos(rise)) # She faces -Z: her back is +Z.
				way.x += float(_now.wrap) * _side * sin(t * PI)
				# The root leads and the rest comes after it, so the wave runs down by itself.
				way = way.normalized().rotated(Vector3(0, 0.7071, 0.7071), sway * lerpf(1.0, 0.35, t))
				way = way.rotated(Vector3.UP, stiffness * (0.55 * _side + 0.02 * sin(_time * 80.0)))
				ways.append(body * way)
				holds.append(lerpf(lerpf((_now.hold as Vector2).x, (_now.hold as Vector2).y, smoothstep(0.0, 0.45, t)), 420.0, lift))
			else:
				var other: PackedVector3Array = middle.at
				var k := mini(SPLIT + i, other.size() - 2)
				var way := (other[k + 1] - other[k]).normalized()
				var spread := 0.16 * (1.0 - 0.6 * stiffness) + 0.05 * sin(_time * 1.3 + c * 2.0)
				ways.append(way.rotated(body * Vector3.BACK, float(chain.side) * spread) if absf(way.dot(body * Vector3.BACK)) < 0.95 else way)
				holds.append(lerpf(170.0, 60.0, i / float(n - 1)) + 1500.0 * stiffness)
		if at.is_empty() or delta <= 0.0 and not _ready:
			at = PackedVector3Array([root])
			speed = PackedVector3Array([Vector3.ZERO])
			for i in n:
				at.append(at[i] + ways[i] * float(chain.long[i]) * size)
				speed.append(Vector3.ZERO)
		var from := at[0]
		if from.distance_to(root) > RESET:
			for i in at.size():
				at[i] += root - from
			from = root
		if kick != 0.0:
			for i in range(1, at.size()):
				speed[i] += body * Vector3.RIGHT * kick * i / float(n)
		var count := ceili(delta / STEP)
		var dt := delta / maxi(count, 1)
		var calm := exp(-float(_now.air) * (1.0 if c == 0 else 1.25) * dt)
		for s in count:
			at[0] = from.lerp(root, (s + 1.0) / count)
			for i in range(1, at.size()):
				var before := at[i]
				var long: float = chain.long[i - 1] * size
				var pull := (at[i - 1] + ways[i - 1] * long - at[i]) * holds[i - 1]
				speed[i] = (speed[i] + (pull + Vector3.DOWN * GRAVITY * (1.0 - stiffness)) * dt) * calm
				# By the floor it drags and gets quiet, or the floor and the pieces above push it from side to side for ever.
				var low := 1.0 - smoothstep(FLOOR, 0.32, at[i].y)
				speed[i] *= exp(-DRAG * low * dt)
				var next := at[i] + (speed[i] * dt).limit_length(FASTEST * dt)
				var free := next
				# It bends as hair does and never folds: each piece keeps some of the way of the one before.
				if i > 1:
					var straight := (at[i - 1] - at[i - 2]).normalized()
					var own := (next - at[i - 1]).normalized()
					var angle := own.angle_to(straight)
					if angle > 0.62:
						own = straight.slerp(own, 0.62 / angle) if angle < 3.1 else ways[i - 1]
					next = at[i - 1] + own * long
				else:
					next = at[0] + (next - at[0]).normalized() * long
				# Pulling a piece back to its distance pulls the one before too. Without that the tip gains speed by itself.
				if i > 1:
					speed[i - 1] -= (next - free) * (LINK * (1.0 - low) / dt)
				if i > 1 or c > 0 or pose == "hide":
					var clear := _outside(next, hips, body, size, pace, 0.030 if c == 0 else 0.022)
					if clear != next:
						next = at[i - 1] + (clear - at[i - 1]).normalized() * long # Aside, and as long as it was.
				next = at[i - 1] + _over_floor(next - at[i - 1], at[i - 1].y, before - at[i - 1], body) * long
				if low > 0.0:
					# Each correction above moves the next piece more: down here none turns faster than this.
					var old := (before - at[i - 1]).normalized()
					var now := (next - at[i - 1]).normalized()
					var most := lerpf(40.0, TURNING, low) * dt
					var turned := old.angle_to(now)
					if turned > most and turned < 3.1:
						next = at[i - 1] + old.slerp(now, most / turned) * long
				at[i] = next
				speed[i] = ((next - before) / dt).limit_length(lerpf(FASTEST, 1.2, low))
			if c > 0:
				_tie(at, middle.at, chain.long, size, body)
		chain.at = at
		chain.speed = speed
		_show(chain, skin.basis.get_rotation_quaternion().inverse(), turn if c == 0 else middle.turns[SPLIT - 1])
	_ready = true


## Keeps the locks of a side together with the middle of the tail, or they stand up like fingers when it bends.
func _tie(at: PackedVector3Array, along: PackedVector3Array, longs: Array, size: float, body: Quaternion) -> void:
	for i in range(1, at.size()):
		var k := mini(SPLIT + i - 1, along.size() - 2)
		var way := (along[k + 1] - along[k]).normalized()
		var own := (at[i] - at[i - 1]).normalized()
		var angle := own.angle_to(way)
		if angle > TIED and angle < 3.1:
			own = way.slerp(own, TIED / angle)
		elif angle >= 3.1:
			own = way
		at[i] = at[i - 1] + _over_floor(own, at[i - 1].y, way, body) * float(longs[i - 1]) * size


## A way that comes down to the floor in a curve and goes on along it, from a point at this height.
## The floor holds it: the harder it is pressed down, the more it keeps the side it `was` lying to, or the tip skids about.
func _over_floor(step: Vector3, height: float, was: Vector3, body: Quaternion) -> Vector3:
	var way := step.normalized()
	var least := -sin(acos(clampf(1.0 - (height - FLOOR) / CURVE, 0.0, 1.0)))
	if way.y >= least:
		return way
	var back := body * Vector3.BACK
	var side := Vector3(was.x, 0.0, was.z)
	side = side.normalized() if side.length() > 0.2 * was.length() else Vector3(back.x, 0.0, back.z)
	var flat := Vector3(way.x, 0.0, way.z) + side * minf((least - way.y) * GRIP, GRIP)
	return flat.normalized() * sqrt(1.0 - least * least) + Vector3(0, least, 0)


## Moves a point out of her clothes, taken as an oval at each height, and out of the stool.
func _outside(point: Vector3, hips: Vector3, body: Quaternion, size: float, pace: float, room: float) -> Vector3:
	# Only once she is over it: before that the tail is still passing above.
	var edge := (SEAT_EDGE + room) * smoothstep(0.55, 0.95, seat)
	if stool != Vector3.INF and point.y < SEAT_TOP:
		var off := Vector2(point.x - stool.x, point.z - stool.z)
		if off.length() < edge:
			var back := body * Vector3.BACK
			off = off.normalized() if off.length() > 0.02 else Vector2(back.x, back.z)
			off = (off + Vector2(back.x, back.z) * 0.6).normalized() * edge
			point = Vector3(stool.x + off.x, point.y, stool.z + off.y)
	if _outline.is_empty():
		return point
	var own := body.inverse() * (point - hips) / size + (_rest["Hips"][3] as Vector3)
	var row := (1.0 - own.y) * 10.0
	if row < 0.0 or row > _outline.size() - 1:
		return point
	var i := mini(int(row), _outline.size() - 2)
	var back := lerpf(_outline[i][0], _outline[i + 1][0], row - i) + room + minf(pace, 1.2) * 0.05 * row / 7.0
	var wide := lerpf(_outline[i][1], _outline[i + 1][1], row - i) + room
	if seat > 0.0 and own.y < (_rest["Hips"][3] as Vector3).y + 0.02:
		back = lerpf(back, SEAT_EDGE + room, seat)
		wide = lerpf(wide, SEAT_EDGE + room, seat)
	var deep := minf(wide, 0.17 + room)
	var from := Vector2(own.x / wide, (own.z - (back - deep)) / deep)
	var far := from.length()
	if far >= 1.0:
		return point
	from = from / far if far > 0.05 else Vector2(0, 1)
	own.x = from.x * wide
	own.z = from.y * deep + back - deep
	return hips + body * ((own - (_rest["Hips"][3] as Vector3)) * size)


## Turns the bones along the points, each one twisting as little as it can.
func _show(chain: Dictionary, to_model: Quaternion, first: Quaternion) -> void:
	var turns: Array[Quaternion] = []
	var before := first
	var at: PackedVector3Array = chain.at
	for i in chain.names.size():
		var bone: Array = _rest[chain.names[i]]
		var way := to_model * (at[i + 1] - at[i]).normalized()
		var was: Vector3 = before * (chain.ways[i] as Vector3)
		var turned := (Quaternion(was, way) * before).normalized() if was.dot(way) > -0.999 else before
		var parent := _bones.get_bone_parent(bone[0])
		var above := before * _bones.get_bone_global_rest(parent).basis.get_rotation_quaternion()
		_bones.set_bone_pose_rotation(bone[0], (above.inverse() * turned * (bone[2] as Quaternion)).normalized())
		if i == 2 and chain.side == 0.0:
			_bones.set_bone_pose_scale(bone[0], Vector3.ONE * float(_now.puff))
		turns.append(turned)
		before = turned
	chain["turns"] = turns


## How far the tip is to her right of the root, in metres, and how high above it. For tests.
func tip() -> Vector2:
	var at: PackedVector3Array = _chains[0].at
	var way := _figure.global_basis.orthonormalized().inverse() * (at[-1] - at[0])
	return Vector2(way.x, way.y)


## Metres between where the tail begins and where her hips put it. For tests.
func root_error() -> float:
	var bone := _bones.get_bone_global_pose(_rest[_chains[0].names[0]][0]).origin
	return (_bones.global_transform * bone).distance_to((_chains[0].at as PackedVector3Array)[0])
