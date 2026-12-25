class_name Grasp
extends RefCounted
## How the fingers of one hand close. They bend until they touch what she holds and stop there; the thumb goes to the
## other side of it. Everything is worked out as a right hand with its fingers along +X, the palm down and the thumb
## towards -Z, and mirrored for the left one. Metres in the model's own size.

const FINGERS: Array[String] = ["Thumb", "Index", "Middle", "Ring", "Little"]
const JOINTS: Array[String] = ["Proximal", "Intermediate", "Distal"]
const THICK := 0.0085 ## Half the thickness of a finger.
const PALM := 0.017 ## From the bones of the hand to the skin of the palm.
const MOST: Array[float] = [1.55, 1.70, 1.10] ## How far each joint bends.
const STEP := 0.07 ## Radians between one try and the next.
const RELAXED: Array[float] = [0.20, 0.26, 0.31, 0.38] ## Fingers at rest, each a little more closed than the one before.
const FINE := 0.0035 ## Of what she holds, the change of place after which the fingers are worked out again.
## The pen, or whatever is held like one: where it is pinched and where its point goes, for a hand whose middle knuckle is at 71 mm.
const PINCH := Vector3(0.0935, -0.0470, -0.0320)
const PEN_WAY := Vector3(0.46, -0.84, 0.28)

var _sign := 1.0
var _bones: Array[Array] = [] ## finger -> [root, next, last, tip], from the wrist.
var _held: Array[Dictionary] = []
var _seen := Transform3D(Basis.IDENTITY, Vector3.INF)
var _pose: Array[Quaternion] = []


func setup(side: String, rest: Dictionary) -> void:
	_sign = 1.0 if side == "R" else -1.0
	var wrist: Vector3 = rest["Hand_" + side][3]
	for finger in FINGERS:
		var points: Array[Vector3] = []
		for joint in JOINTS:
			points.append(_mirror((rest["%s%s_%s" % [finger, joint, side]][3] as Vector3) - wrist))
		points.append(points[2] + (points[2] - points[1]).normalized() * 0.021)
		_bones.append(points)


func _mirror(p: Vector3) -> Vector3:
	return Vector3(p.x * _sign, p.y, p.z)


## The size of this hand next to the one PINCH was measured on.
func scale() -> float:
	return (_bones[2][0] as Vector3).x / 0.071


## A place in this hand -> that place in the model's axes, from the wrist. The hand is in its rest turn.
func pinch() -> Vector3:
	return _mirror(PINCH * scale())


func pen_way() -> Vector3:
	return _mirror(PEN_WAY.normalized())


## Turns of the fifteen joints, finger by finger, in the model's axes.
func _out(pose: Array[Quaternion]) -> Array[Quaternion]:
	var result: Array[Quaternion] = []
	for turn in pose:
		result.append(turn if _sign > 0.0 else Quaternion(turn.x, -turn.y, -turn.z, turn.w))
	return result


# --- Poses ---

## An empty hand. `more`: 0 at ease, 1 a loose fist, below 0 open.
func loose(more: float = 0.0, index: float = INF) -> Array[Quaternion]:
	var pose: Array[Quaternion] = []
	pose.append_array(_thumb_to(_side_of_index(0.006 + 0.012 * clampf(more, 0.0, 1.0))))
	for f in range(1, 5):
		var by := index if f == 1 and index != INF else more
		var bend := maxf(0.02, RELAXED[f - 1] + by * 0.95)
		pose.append_array([_bend(bend), _bend(bend * 1.15), _bend(bend * 0.7)])
	return _out(pose)


## Fingers around what is held. `shapes` are in the tool's space and `tool` is where it is from the wrist, with the hand in its
## rest turn. `over`: the point the thumb presses, from the wrist too; INF puts it across the fingers.
func around(shapes: Array[Dictionary], tool: Transform3D, over: Vector3 = Vector3.INF, index: float = INF) -> Array[Quaternion]:
	if not _pose.is_empty() and is_same(shapes, _held) and _near(tool):
		return _pose
	_held = shapes
	_seen = tool
	var into := tool.affine_inverse()
	var pose: Array[Quaternion] = []
	pose.append_array(_thumb_on(_mirror(over) if over != Vector3.INF else _over(shapes, into), shapes, into))
	for f in range(1, 5):
		if f == 1 and index != INF:
			var bend := maxf(0.02, index)
			pose.append_array([_bend(bend), _bend(bend), _bend(bend * 0.6)])
		else:
			pose.append_array(_close(f, shapes, into))
	_pose = _out(pose)
	return _pose


## Thumb, index and middle finger around a pen that rests between thumb and index.
func tripod() -> Array[Quaternion]:
	var size := scale()
	var at := PINCH * size
	var way := PEN_WAY.normalized()
	var pose: Array[Quaternion] = []
	pose.append_array(_thumb_to(at - way * 0.004 + Vector3(-0.35, -0.25, -0.9).normalized() * (0.005 + THICK)))
	pose.append_array(_finger_to(1, at + way * 0.004 + _off(Vector3(0.9, 0.42, 0.0), way) * (0.005 + THICK)))
	pose.append_array(_finger_to(2, at + way * 0.010 + _off(Vector3(0.35, -0.2, 0.9), way) * (0.005 + THICK)))
	for more: float in [0.95, 1.08]:
		pose.append_array([_bend(more), _bend(more * 1.15), _bend(more * 0.6)])
	return _out(pose)


static func _off(way: Vector3, axis: Vector3) -> Vector3:
	return (way - axis * way.dot(axis)).normalized()


func _near(tool: Transform3D) -> bool:
	if tool.origin.distance_to(_seen.origin) > FINE:
		return false
	return tool.basis.x.distance_to(_seen.basis.x) < 0.04 and tool.basis.y.distance_to(_seen.basis.y) < 0.04


# --- Fingers ---

static func _bend(angle: float) -> Quaternion:
	return Quaternion(Vector3.BACK, -angle)


## Closes one finger joint by joint: each bends until what comes after it touches.
func _close(f: int, shapes: Array[Dictionary], into: Transform3D) -> Array[Quaternion]:
	var bends: Array[float] = [0.0, 0.0, 0.0]
	# It opens first as far as needed to go over what is in the palm.
	while bends[0] > -0.35 and _depth(f, bends, 0, shapes, into) < -0.0005:
		bends[0] -= STEP
	for joint in 3:
		while bends[joint] < MOST[joint]:
			bends[joint] += STEP
			if _depth(f, bends, joint, shapes, into) < 0.0:
				# Half a step at a time, back to the surface.
				for i in 3:
					bends[joint] -= STEP * 0.34
					if _depth(f, bends, joint, shapes, into) >= 0.0:
						break
				break
	# With nothing in its way a finger closes softly, not into a claw.
	if bends[0] >= MOST[0] - STEP and bends[1] >= MOST[1] - STEP:
		bends = [1.05, 1.15, 0.7]
	return [_bend(bends[0]), _bend(bends[1]), _bend(bends[2])]


## Metres of air between what is held and the finger, from `joint` on. Below 0 it is inside.
func _depth(f: int, bends: Array[float], joint: int, shapes: Array[Dictionary], into: Transform3D) -> float:
	var points := _chain(f, [_bend(bends[0]), _bend(bends[1]), _bend(bends[2])])
	var least := INF
	for k in range(joint, 3):
		for t: float in ([0.35, 0.65, 1.0] if k < 2 else [0.5, 1.0]):
			least = minf(least, distance(shapes, into * _mirror(points[k].lerp(points[k + 1], t) + Vector3(0, -0.003, 0))) - THICK)
	return least


## Where root, next, last and tip of a finger are with these turns.
func _chain(f: int, turns: Array) -> Array[Vector3]:
	var rest: Array = _bones[f]
	var points: Array[Vector3] = [rest[0]]
	var turn := Quaternion.IDENTITY
	for k in 3:
		turn = turn * (turns[k] as Quaternion)
		points.append(points[k] + turn * ((rest[k + 1] as Vector3) - (rest[k] as Vector3)))
	return points


## A finger that puts its tip on a point.
func _finger_to(f: int, at: Vector3) -> Array[Quaternion]:
	return _reach(_bones[f], at, Vector3(0.5, 1.0, 0.0), 0.35, Vector3.BACK)


## The thumb goes to `at`, with its knuckle out, away from the palm.
func _thumb_to(at: Vector3) -> Array[Quaternion]:
	return _reach(_bones[0], at, Vector3(0.45, -0.35, -1.0), 0.18, Vector3.ZERO)


## The same, moving the point until no piece of the thumb is inside what is held.
func _thumb_on(at: Vector3, shapes: Array[Dictionary], into: Transform3D) -> Array[Quaternion]:
	var best: Array[Quaternion] = []
	var best_air := -INF
	for i in 14:
		var pose := _thumb_to(at)
		var points := _chain(0, pose)
		var least := INF
		var deepest := Vector3.ZERO
		for k in 3:
			for t: float in [0.35, 0.65, 1.0]:
				var p := points[k].lerp(points[k + 1], t)
				var air := distance(shapes, into * _mirror(p)) - THICK
				if air < least:
					least = air
					deepest = p
		if least > best_air:
			best_air = least
			best = pose
		if least >= -0.0005:
			break
		var out := Vector3.ZERO
		for axis: Vector3 in [Vector3.RIGHT, Vector3.UP, Vector3.BACK]:
			out += axis * (distance(shapes, into * _mirror(deepest + axis * 0.001)) - distance(shapes, into * _mirror(deepest - axis * 0.001)))
		at += (out.normalized() if out != Vector3.ZERO else Vector3.UP) * (0.001 - least)
	return best


## Two pieces, the second one with its last joint bent by `hook`, so that the tip gets to `at` and the elbow towards `pole`.
static func _reach(rest: Array, at: Vector3, pole: Vector3, hook: float, hinge: Vector3) -> Array[Quaternion]:
	var a: Vector3 = rest[1] - rest[0]
	var b: Vector3 = rest[2] - rest[1]
	var c: Vector3 = rest[3] - rest[2]
	var to: Vector3 = at - rest[0]
	var way := to.normalized()
	var out := (pole - way * pole.dot(way)).normalized()
	var turning := way.cross(out).normalized() # Bending turns the finger from `out` back to `way`.
	var last := Quaternion(hinge if hinge != Vector3.ZERO else _axis_of(a, turning), -hook)
	var second := b + last * c
	var upper := a.length()
	var lower := second.length()
	var far := clampf(to.length(), absf(upper - lower) + 0.003, (upper + lower) * 0.999)
	var along := (upper * upper - lower * lower + far * far) / (2.0 * far)
	var elbow := way * along + out * sqrt(maxf(0.0, upper * upper - along * along))
	var first := Quaternion(a.normalized(), elbow.normalized())
	var middle := first.inverse() * (way * far - elbow).normalized()
	return [first, Quaternion(second.normalized(), middle), last]


static func _axis_of(way: Vector3, axis: Vector3) -> Vector3:
	return (axis - way.normalized() * axis.dot(way.normalized())).normalized()


## Beside the index finger, where the thumb rests in an empty hand.
func _side_of_index(low: float) -> Vector3:
	var root: Vector3 = _bones[1][0]
	return Vector3(root.x + 0.006, root.y - 0.010 - low, root.z - THICK * 2.0 - 0.004)


## The far side of what is held, just past the index finger: there the thumb closes the fist.
func _over(shapes: Array[Dictionary], into: Transform3D) -> Vector3:
	var root: Vector3 = _bones[1][0]
	var from := Vector3(root.x - 0.006, -0.10, root.z - THICK * 1.6)
	if distance(shapes, into * _mirror(from)) < THICK:
		return _side_of_index(0.0) # Too big to go around: the thumb lies along its side.
	# Straight up from under the hand until it touches.
	for i in 40:
		var air := distance(shapes, into * _mirror(from)) - THICK
		if air < 0.0006 or from.y > -PALM:
			break
		from.y += maxf(air, 0.0006)
	return from


# --- What is held ---

## {a, b, r}: a rod from a to b. {at, half}: a box.
static func distance(shapes: Array[Dictionary], p: Vector3) -> float:
	var least := INF
	for shape in shapes:
		if shape.has("half"):
			var q: Vector3 = (p - (shape.at as Vector3)).abs() - (shape.half as Vector3)
			least = minf(least, q.max(Vector3.ZERO).length() + minf(q[q.max_axis_index()], 0.0))
		else:
			var line: Vector3 = shape.b - shape.a
			var t := clampf((p - (shape.a as Vector3)).dot(line) / line.length_squared(), 0.0, 1.0)
			least = minf(least, p.distance_to((shape.a as Vector3) + line * t) - float(shape.r))
	return least


## Air between what is held and each finger tip, and the deepest any finger goes into it. For tests.
func contact(shapes: Array[Dictionary], tool: Transform3D, pose: Array[Quaternion]) -> Array[float]:
	var into := tool.affine_inverse()
	var native := _out(pose) # Mirroring twice gives the right hand back.
	var result: Array[float] = []
	for f in 5:
		var points := _chain(f, native.slice(f * 3, f * 3 + 3))
		var least := INF
		for k in 3:
			for t: float in [0.35, 0.65, 1.0]:
				least = minf(least, distance(shapes, into * _mirror(points[k].lerp(points[k + 1], t) + Vector3(0, -0.003 if f > 0 else 0.0, 0))) - THICK)
		result.append(least)
	return result
