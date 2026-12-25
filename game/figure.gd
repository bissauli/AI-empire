class_name Figure
extends Node3D
## One of the crew, moved by code: she walks, looks, talks and works with real tools in her hands. She faces -Z.
## Every girl has her own model with the same bone, material and face shape names.
## Turns are given in the model's axes: X her right, Y up, -Z ahead, from a pose with the arms out.
## A tool is placed first and the hands are brought to it, so what she holds is always inside them.

const SKIRTS := ["cleaner", "curator"] ## Their skirts have no bones of their own.
const PATH := "res://assets/characters/%s/"
const HEIGHT := {"engineer": 1.0, "electrician": 1.03, "cleaner": 0.97, "curator": 1.02, "network": 0.95, "courier": 0.99, "support": 0.98, "cooler": 1.01, "assembler": 1.0}
const ARM_DOWN := 1.28
const SWITCH := 0.35 ## Seconds from one thing in the hands to the next.
const STRIDE := {"cleaner": 0.85, "curator": 0.85, "cooler": 0.85, "support": 0.85} ## Shorter steps under a skirt.
## What her hands do when nothing calls: "broom" and "clipboard" stay with her while she walks.
const IDLE := {"engineer": "hips", "electrician": "hip", "cleaner": "broom", "curator": "clipboard", "network": "rest", "courier": "rest", "support": "front", "cooler": "front", "assembler": "hip"}
const HALF_STEP := 0.30 ## Metres a foot lands ahead of her and leaves the floor behind.
const ON_FLOOR := 0.6 ## Share of each step that a foot stays put.
const KEPT := ["broom", "clipboard", "carry", "push"]
const SEAT := 0.46 ## Height of the stool.
const SIT_BACK := 0.36 ## Metres her hips go back from where she stood: the feet stay where they are.
const SIT_TIME := 0.95
## Tools seen in each task.
const TOOLS := {
	"broom": ["broom"], "sweep": ["broom"], "dust": ["duster"], "service": ["screwdriver"], "breaker": ["tester"], "plug": ["plug"],
	"clipboard": ["clipboard", "pen"], "write": ["clipboard", "pen"], "tablet": ["tablet"], "measure": ["thermometer", "tablet"],
}
## What the fingers close on, in each tool's own space.
static var SHAPES := {
	"broom": _shape_list([{"a": Vector3(0, 0.2, 0), "b": Vector3(0, 1.385, 0), "r": 0.013}]),
	"duster": _shape_list([{"a": Vector3(0, -0.058, 0), "b": Vector3(0, 0.075, 0), "r": 0.0118}]),
	"screwdriver": _shape_list([{"a": Vector3(0, -0.055, 0), "b": Vector3(0, 0.048, 0), "r": 0.0150}, {"a": Vector3(0, 0.05, 0), "b": Vector3(0, 0.15, 0), "r": 0.004}]),
	"tester": _shape_list([{"at": Vector3(0, 0.018, 0), "half": Vector3(0.033, 0.066, 0.015)}]),
	"clipboard": _shape_list([{"at": Vector3(0, 0, 0.0015), "half": Vector3(0.1075, 0.150, 0.0045)}]),
	"tablet": _shape_list([{"at": Vector3.ZERO, "half": Vector3(0.0925, 0.1275, 0.0055)}]),
	"thermometer": _shape_list([{"at": Vector3(0, -0.004, 0.002), "half": Vector3(0.014, 0.050, 0.022)}, {"at": Vector3(0, 0.068, -0.022), "half": Vector3(0.020, 0.023, 0.064)}]),
	"pen": _shape_list([{"a": Vector3(0, -0.075, 0), "b": Vector3(0, 0.05, 0), "r": 0.0052}]),
	"plug": _shape_list([{"a": Vector3(0, -0.024, 0), "b": Vector3(0, 0.014, 0), "r": 0.0070}]),
	"cable": _shape_list([{"a": Vector3(0, -0.10, 0), "b": Vector3(0, 0.10, 0), "r": 0.0045}]),
	"cart": _shape_list([{"a": Vector3(-0.26, 0, 0), "b": Vector3(0.26, 0, 0), "r": 0.014}]),
	"lever": _shape_list([{"a": Vector3(-0.10, 0, 0), "b": Vector3(0.10, 0, 0), "r": 0.012}]),
}
const HOLDER := {"tester": "L", "clipboard": "L", "tablet": "L"} ## The hand each tool goes with; the others go with the right one.
## Expression -> how much of each shape of the face.
const MOODS := {
	"": {"smile": 0.35}, "smile": {"smile": 1.0, "smile_eye": 0.12}, "happy": {"smile_eye": 1.0, "grin": 0.6, "blush": 0.5, "brow_up": 0.3},
	"grin": {"grin": 1.0, "narrow": 0.2}, "cat": {"cat": 1.0, "smile_eye": 0.25}, "wink": {"wink": 1.0, "smile": 0.9, "blush": 0.3},
	"focus": {"narrow": 0.35, "angry": 0.18, "pout": 0.25}, "calm": {"smile": 0.6, "narrow": 0.25}, "shy": {"blush": 1.0, "smile": 0.5, "sad": 0.25},
	"pout": {"pout": 1.0, "brow_up": 0.2, "blush": 0.4}, "wow": {"wide": 0.7, "oh": 0.6, "brow_up": 0.6}, "sad": {"sad": 1.0, "frown": 0.6},
	"scolded": {"sad": 0.9, "frown": 0.5, "brow_up": 0.6, "blush": 0.7}, "angry": {"angry": 0.8, "frown": 0.6}, "oh": {"oh": 0.8, "brow_up": 0.4},
}
## What the ears say: [out, back]. The tail reads the same moods in tail.gd.
const FEELINGS := {
	"": [0.0, 0.0], "smile": [0.05, -0.05], "happy": [0.16, -0.12], "grin": [-0.06, -0.10], "cat": [-0.08, -0.12], "wink": [0.05, -0.08],
	"focus": [-0.10, -0.16], "calm": [0.04, 0.0], "shy": [0.42, 0.25], "pout": [0.28, 0.30], "wow": [-0.14, -0.22], "oh": [-0.10, -0.18],
	"sad": [0.60, 0.25], "scolded": [0.92, 0.50], "angry": [0.35, 0.65],
}
const NECK := 1.15 ## Radians that neck and head turn to follow somebody; the eyes do the rest.
const EYES := Vector2(0.0065, 0.0030) ## Metres the irises move to each side, and up or down.
const START := 0.7 ## Seconds a scolding takes to go from fright to shame.
const EAR_SHARE := {"engineer": -0.45, "cooler": 0.55} ## Hers hang already, so they press inwards; the wide ones only dip.
## Faces each one pulls by herself: at rest and at work.
const HABITS := {
	"engineer": [["grin", "smile", "wink"], ["focus", "grin", "focus"]], "electrician": [["smile", "cat", "grin"], ["focus", "wow", "focus"]],
	"cleaner": [["happy", "smile", "shy"], ["smile", "happy", "pout"]], "curator": [["calm", "pout", "calm"], ["focus", "calm", "focus"]],
	"network": [["cat", "calm", "grin"], ["focus", "cat", "pout"]], "courier": [["smile", "happy", "wink"], ["smile"]],
	"support": [["smile", "shy", "happy"], ["smile", "happy", "oh"]], "cooler": [["calm", "smile", "cat"], ["focus", "calm"]],
	"assembler": [["calm", "pout", "shy"], ["focus", "calm", "smile"]],
}
const LIVELY := {"engineer": 1.35, "electrician": 1.25, "courier": 1.35, "curator": 0.85, "cooler": 0.8} ## How fast each one wags.

var role := ""
var look := Vector2.ZERO ## Yaw and pitch of the gaze, from her own front.
var pace := 0.0 ## Walking speed, metres per second.
var task := "" ## What her hands do; "" is her own way of waiting.
var focus := Vector3.INF ## The point she works on, in the world. INF is a spot in front of her.
var cargo := Vector3(0.42, 0.20, 0.30) ## Size of what she carries.
var cargo_at := Vector3(0, 1.04, -0.34) ## Where the middle of what she carries is, for whoever draws it.
var cart_at := Vector3(0, 1.02, -0.42) ## Where the middle of the trolley's bar is when she pushes it.
var wave := 0.0 ## 0 to 1: right arm up.
var talking := false
var sitting := false ## She sits down on the stool behind her, or gets up.
var sat := 0.0 ## 0 standing to 1 seated.
var mood := "" ## One of MOODS, or "" to follow her habits.
var held_error := 0.0 ## Metres between the hands and what they should hold. For tests.

var _skeleton: Skeleton3D
var _face: MeshInstance3D
var _springs: SpringBoneSimulator3D
var _rest := {} ## bone -> [index, local rest rotation, model-space rest rotation, model-space rest position]
var _split := false ## Her skirt is open in front and each half already hangs from its leg.
var _laps := {} ## Side -> the bone of that half of the lap.
var _skirts: Array[Array] = [] ## [bone, side, 1.0 in front or -1.0 behind]
var _ears := {} ## side -> [bone, the one after it]
var _springs_of := {} ## What bounces -> [value, speed]
var _gaze := {} ## side -> [bone, its place, her right and up there, in the bone's parent]
var _glance := Vector2.ZERO
var _glance_left := 1.0
var _fright := 0.0 ## Seconds left of being startled.
var _was := "" ## The expression of the last frame.
var tail := Tail.new()
var _tools := {} ## name -> Node3D
var _in_hand := {} ## tool -> [place from the hand, that place when the task began, how much of it shows]
var _wanted := {} ## tool -> where the task puts it
var _writing := 0.0
var _loop := Vector3.ZERO ## Where the cable crosses her left hand, from that hand.
var _sink := Vector3.ZERO ## How far sitting has taken her body from where it stood, in metres.
var _shown := "" ## The task on show, and whether she talks with her hand.
var _cable: MeshInstance3D
var _time := randf() * 10.0
var _stride := 0.0
var _blink := 2.0
var _twitch := 3.0
var _habit := 0
var _habit_left := 4.0
var _eased := {}
var _doing := "?" ## The task on show.
var _since := 1.0 ## Seconds in it.
var _before := {} ## Turns of the arm bones when it began.
var _hands := {} ## side -> [wrist position, rotation, turns of the finger joints]
var _grasps := {} ## side -> Grasp
var _fingers := {} ## side -> the turns on show, on their way to the wanted ones
var _touching := {} ## side -> [shapes, the tool from the hand], for tests
var _cargo_shape := _shape_list([{"at": Vector3.ZERO, "half": Vector3.ONE * 0.1}])


static func _shape_list(list: Array[Dictionary]) -> Array[Dictionary]:
	return list


func setup(p_role: String) -> void:
	role = p_role
	var model := (load(PATH % role + "model.glb") as PackedScene).instantiate() as Node3D
	add_child(model)
	model.scale = Vector3.ONE * float(HEIGHT[role])
	_skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in mesh.mesh.get_surface_count():
			mesh.set_surface_override_material(i, _material(mesh.mesh.surface_get_material(i)))
		if mesh.name == "Face":
			_face = mesh
	for i in _skeleton.get_bone_count():
		var whole := _skeleton.get_bone_global_rest(i)
		_rest[_skeleton.get_bone_name(i)] = [i, _skeleton.get_bone_rest(i).basis.get_rotation_quaternion(), whole.basis.get_rotation_quaternion(), whole.origin]
	for bone: String in _rest:
		if bone.begins_with("SkirtFront") or (bone.begins_with("Skirt_") and ".001" in bone):
			if _skeleton.get_bone_name(_skeleton.get_bone_parent(_rest[bone][0])).begins_with("SkirtRoot."):
				_split = true
			_skirts.append([bone, "L" if ".L" in bone else "R", 1.0 if (_rest[bone][3] as Vector3).z < 0.0 else -1.0])
	if role in SKIRTS:
		_add_lap(model.find_children("Gear*", "MeshInstance3D", true, false)[0])
	for side: String in ["L", "R"]:
		_ears[side] = ["dog_ear.%s.001" % side, "dog_ear.%s.002" % side] if _rest.has("dog_ear.%s.001" % side) else ["HairEar_%s.003" % side, "HairEar_%s.004" % side]
		if _rest.has("Gaze." + side):
			var place := _skeleton.get_bone_rest(_rest["Gaze." + side][0]).origin
			var ahead := (_rest["Gaze." + side][2] as Quaternion) * Vector3.UP # The bone points out of the eye.
			var right := ahead.cross(Vector3.UP).normalized()
			var head := (_rest["Head"][2] as Quaternion).inverse()
			_gaze[side] = [_rest["Gaze." + side][0], place, head * right, head * right.cross(ahead).normalized()]
		_grasps[side] = Grasp.new()
		_grasps[side].setup(side, _rest)
		_fingers[side] = _grasps[side].loose()
	_add_springs()
	tail.setup(self, _skeleton, _rest, role, float(LIVELY.get(role, 1.0)))
	_pose(0.0)


func _material(source: Material) -> Material:
	var material_name := source.resource_name.get_slice(".", 0)
	var picture := PATH % role + material_name + ".webp"
	if ResourceLoader.exists(picture):
		var drawn := material_name in ["face", "iris"]
		return Toon.make(load(picture), Color.WHITE, drawn, 0.0 if drawn else 0.0013, true)
	return Toon.make(null, (source as BaseMaterial3D).albedo_color, material_name.begins_with("lash"), 0.0 if material_name.begins_with("lash") else 0.0012, true)


## Two bones for the front of a skirt that is stitched to her hips and legs: they go with the hips while she stands and
## with the thighs when she sits, so the cloth lies on her lap and does not sink into it.
func _add_lap(cloth: MeshInstance3D) -> void:
	var skin: Skin = cloth.skin.duplicate()
	var names := {}
	for i in skin.get_bind_count():
		var bound := str(skin.get_bind_name(i))
		names[bound if bound != "" else _skeleton.get_bone_name(skin.get_bind_bone(i))] = i
	if not (names.has("Hips") and names.has("UpperLeg_L") and names.has("UpperLeg_R")):
		return
	var lap := {}
	for side: String in ["L", "R"]:
		var bone := _skeleton.add_bone("Lap_" + side)
		_skeleton.set_bone_rest(bone, _skeleton.get_bone_global_rest(_rest["Hips"][0]))
		_laps[side] = bone
		lap[side] = skin.get_bind_count()
		skin.add_named_bind("Lap_" + side, skin.get_bind_pose(names["Hips"]))
	var made := ArrayMesh.new()
	for s in cloth.mesh.get_surface_count():
		var arrays := cloth.mesh.surface_get_arrays(s)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		for v in points.size():
			var hips := -1
			var free := -1
			var legs := 0.0
			var other := 0.0
			for k in range(v * 4, v * 4 + 4):
				if weights[k] <= 0.004:
					free = k
				elif bones[k] == names["Hips"]:
					hips = k
				elif bones[k] == names["UpperLeg_L"] or bones[k] == names["UpperLeg_R"]:
					legs += weights[k]
				else:
					other += weights[k]
			if hips < 0 or free < 0 or legs <= 0.0 or other > 0.02:
				continue
			var share := weights[hips] * clampf(legs / 0.4, 0.0, 1.0) * smoothstep(0.05, -0.04, points[v].z)
			bones[free] = lap["R" if points[v].x > 0.0 else "L"]
			weights[free] = share
			weights[hips] -= share
		arrays[Mesh.ARRAY_BONES] = bones
		arrays[Mesh.ARRAY_WEIGHTS] = weights
		made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		made.surface_set_material(s, cloth.mesh.surface_get_material(s))
	var looks: Array[Material] = []
	for s in made.get_surface_count():
		looks.append(cloth.get_surface_override_material(s))
	cloth.mesh = made
	cloth.skin = skin
	for s in looks.size():
		cloth.set_surface_override_material(s, looks[s])


## Hair and ribbons swing by themselves: every run of such bones becomes a chain.
func _add_springs() -> void:
	var free := RegEx.create_from_string("^(back\\.|back_|front_|hair_front\\.|ahoge\\.|Hair(?!_?Root|Ear)|BackRibbon_|strap_)")
	var chains: Array[Array] = []
	for bone: String in _rest:
		if free.search(bone) == null:
			continue
		var parent := _skeleton.get_bone_parent(_rest[bone][0])
		if parent >= 0 and free.search(_skeleton.get_bone_name(parent)) != null and _skeleton.get_bone_children(parent)[0] == _rest[bone][0]:
			continue
		var last: int = _rest[bone][0]
		while not _skeleton.get_bone_children(last).is_empty():
			last = _skeleton.get_bone_children(last)[0]
		chains.append([bone, _skeleton.get_bone_name(last)])
	_springs = SpringBoneSimulator3D.new()
	_skeleton.add_child(_springs)
	_springs.setting_count = chains.size()
	for i in chains.size():
		_springs.set_root_bone_name(i, chains[i][0])
		_springs.set_end_bone_name(i, chains[i][1])
		_springs.set_extend_end_bone(i, true)
		_springs.set_end_bone_length(i, 0.05)
		_springs.set_stiffness(i, 1.8)
		_springs.set_drag(i, 0.45)
		_springs.set_gravity(i, 0.2)


## Her eyes, in her own space.
func eyes() -> Vector3:
	return Vector3(0, 1.47, 0) + _sink


## A fright: ears up, eyes wide and the tail stiff.
func startle(seconds: float = 1.3) -> void:
	_fright = maxf(_fright, seconds)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	_fright -= delta
	if mood == "scolded" and _was != "scolded":
		startle(START)
	_was = mood
	_stride += pace * delta * PI * ON_FLOOR / (HALF_STEP * float(STRIDE.get(role, 1.0))) # The foot on the floor does not slip.
	_pose(delta)
	_shapes(delta)


## Where a bone would be if it were nailed to another one.
func _with(holder: String, bone: int) -> Transform3D:
	var held: int = _rest[holder][0]
	return _skeleton.get_bone_global_pose(held) * _skeleton.get_bone_global_rest(held).affine_inverse() * _skeleton.get_bone_global_rest(bone)


func _ease(key: String, target: float, speed: float, delta: float) -> float:
	_eased[key] = lerpf(float(_eased.get(key, target)), target, 1.0 - exp(-speed * delta))
	return _eased[key]


# --- The body ---

func _pose(delta: float) -> void:
	var now := task if task != "" else str(IDLE[role])
	if mood == "scolded" and not now in ["carry", "push", "take", "install", "broom", "clipboard"]:
		now = "front"
	sat = move_toward(sat, 1.0 if sitting else 0.0, delta / SIT_TIME)
	var down := smoothstep(0.0, 1.0, sat)
	if sitting or sat > 0.45:
		now = "lap"
	var gesture := talking and mood != "scolded" and now in ["hip", "rest", "lap"] and pace < 0.1
	if now + str(gesture) != _shown:
		_shown = now + str(gesture)
		_begin(now)
	_since += delta
	var working := not now in ["hips", "hip", "front", "rest", "broom", "clipboard", "carry", "push", "lap"]
	var step := _ease("step", clampf(pace / 1.1, 0.0, 1.0), 8.0, delta)
	var hello := _ease("hello", wave, 7.0, delta)
	var yaw := _ease("yaw", clampf(look.x * 0.88, -NECK, NECK), 5.0, delta)
	var pitch := _ease("pitch", clampf(look.y, -0.6, 0.4), 7.0, delta)
	var bend := _ease("bend", {"sweep": 0.26, "dust": 0.30, "service": 0.24, "install": 0.24, "take": 0.10, "plug": 0.26, "breaker": 0.04, "measure": 0.05, "push": 0.10}.get(now, 0.0), 5.0, delta)
	var twist := _ease("twist", 0.16 * sin(_time * 2.6) if now == "sweep" else 0.0, 12.0, delta)
	var breath := sin(_time * 1.8)
	var feet := {"R": _step_of(_stride), "L": _step_of(_stride + PI)}
	var swing := (float(feet["R"][0]) - float(feet["L"][0])) * 0.5 # 1 with the right leg ahead.
	var still := 1.0 - step
	var lean := sin(_time * 0.55) * still # Her weight goes from one leg to the other.
	var hips := _skeleton.get_bone_rest(_rest["Hips"][0]).origin
	var size := float(HEIGHT[role])
	_sink = Vector3(0, SEAT + 0.10 - (_rest["Hips"][3] as Vector3).y * size, SIT_BACK) * down
	hips += _sink / size
	bend += 0.55 * sin(PI * sat) - 0.04 * down # The trunk leans forward on the way down and up.
	_skeleton.set_bone_pose_position(_rest["Hips"][0], hips + Vector3(lean * 0.010, -0.004 - step * (0.004 + 0.030 * absf(swing)) - 0.002 * absf(breath), 0.02 * bend - 0.035 * step))
	_turn("Hips", _about(Vector3.UP, swing * 0.09 * step) * _about(Vector3.BACK, 0.02 * lean))
	_turn("Spine", _about(Vector3.RIGHT, breath * 0.010 - 0.05 * step - bend) * _about(Vector3.UP, -swing * 0.1 * step + twist) * _about(Vector3.BACK, -0.03 * lean))
	_turn("Chest", _about(Vector3.RIGHT, breath * 0.012 - bend * 0.35) * _about(Vector3.UP, twist * 0.5))
	_turn("Neck", _about(Vector3.UP, yaw * 0.45) * _about(Vector3.RIGHT, pitch * 0.4 + bend * 0.4))
	var tilt := 0.10 * hello + 0.03 * sin(_time * 0.7) + _ease("tilt", {"wink": 0.14, "cat": -0.12, "shy": 0.12, "happy": 0.08, "pout": -0.08}.get(_expression(), 0.0), 4.0, delta)
	var ashamed := _ease("ashamed", 1.0 if _expression() == "scolded" else 0.0, 6.0, delta)
	var nod := 0.05 * sin(_time * 5.0) * _ease("nod", 1.0 if talking else 0.0, 6.0, delta)
	_turn("Head", _about(Vector3.UP, yaw * 0.55) * _about(Vector3.RIGHT, pitch * 0.5 * (1.0 - ashamed) + bend * 0.3 + nod - 0.20 * ashamed) * _about(Vector3.BACK, tilt))
	if _rest.has("neutral_bone"): # Vertices that were left without a bone, as in the waist of a skirt, go with her hips.
		var loose: int = _rest["neutral_bone"][0]
		_skeleton.set_bone_global_pose(loose, _with("Hips", loose))
	var legs := {}
	for side: String in ["L", "R"]:
		legs[side] = _leg(side, feet[side], step, 0.028 if now in ["sweep", "service", "hips"] else 0.006)
	for skirt in _skirts:
		_turn(skirt[0], _about(Vector3.RIGHT, skirt[2] * maxf(0.0, skirt[2] * float(legs[skirt[1]])) * maxf(0.75 * step, 0.0 if _split else 0.92 * down)))
	if down > 0.0:
		for skirt in _skirts:
			var front := 0.0 if _split else clampf(-(_rest[skirt[0]][3] as Vector3).z / 0.08, 0.0, 1.0) * down
			if front > 0.0:
				var bone: int = _rest[skirt[0]][0]
				_skeleton.set_bone_global_pose(bone, _skeleton.get_bone_global_pose(bone).interpolate_with(_with("UpperLeg_" + str(skirt[1]), bone), front))
			else:
				_skeleton.set_bone_pose_position(_rest[skirt[0]][0], _skeleton.get_bone_rest(_rest[skirt[0]][0]).origin)
	for side: String in _laps:
		var bone: int = _laps[side]
		_skeleton.set_bone_pose(bone, _with("Hips", bone).interpolate_with(_with("UpperLeg_" + side, bone), down))
	_look_around(yaw, pitch, ashamed, delta)
	_listen(delta)
	tail.seat = down
	tail.stool = global_transform * Vector3(0, 0, SIT_BACK) if down > 0.0 else Vector3.INF
	tail.update(_expression(), pace, delta)
	for side: String in ["L", "R"]:
		var sign := 1.0 if side == "R" else -1.0
		var leg := swing * sign
		_turn("Shoulder_" + side, _about(Vector3.BACK, 0.20 * ashamed * sign))
		_turn("UpperArm_" + side, _about(Vector3.RIGHT, -leg * 0.42 * step) * _about(Vector3.BACK, -(ARM_DOWN + breath * 0.015 - 0.10 * step) * sign))
		_turn("LowerArm_" + side, _about(Vector3.UP, (0.16 + 0.3 * step) * sign))
		_turn("Hand_" + side, Quaternion.IDENTITY)
	_writing = _ease("writing", 1.0 if now == "write" or step < 0.1 and not talking and fmod(_time, 9.0) < 4.0 else 0.0, 5.0, delta)
	_hands.clear()
	_touching.clear()
	_place_hands(now, step)
	_reach(step, hello, working, delta)
	_carry_tools(delta)


## Where a foot is in its step: [1 ahead to -1 behind, height, how much the toes point up].
## It stays on the floor going back as fast as she advances; then the knee folds and it swings forward.
func _step_of(turn: float) -> Array[float]:
	var part := fposmod(turn / TAU, 1.0)
	if part < ON_FLOOR:
		var u := part / ON_FLOOR
		return [1.0 - 2.0 * u, 0.0, 0.28 * (1.0 - smoothstep(0.0, 0.22, u)) - 0.62 * smoothstep(0.62, 1.0, u)]
	var u := (part - ON_FLOOR) / (1.0 - ON_FLOOR)
	var drag := -2.0 * (1.0 - ON_FLOOR) / ON_FLOOR # Leaves and lands at the speed of the floor.
	var way := (2.0 * u * u * u - 3.0 * u * u + 1.0) * -1.0 + (u * u * u - 2.0 * u * u + u) * drag + (3.0 * u * u - 2.0 * u * u * u) + (u * u * u - u * u) * drag
	return [way, 0.075 * sin(u * PI) * sin(u * PI), lerpf(-0.62, 0.28, smoothstep(0.0, 0.85, u))]


## Bends a leg so that its foot is where the step wants it. Returns how far forward the thigh goes, in radians.
func _leg(side: String, foot: Array[float], step: float, apart: float) -> float:
	var sign := 1.0 if side == "R" else -1.0
	var toes := foot[2] * step
	var ankle: Vector3 = _rest["Foot_" + side][3]
	# On its toes or its heel, the ankle goes up.
	ankle += Vector3(apart * sign * (1.0 - step), foot[1] * step + 0.11 * sin(maxf(0.0, -toes)) + 0.05 * sin(maxf(0.0, toes)), -foot[0] * step * HALF_STEP * float(STRIDE.get(role, 1.0)) / float(HEIGHT[role]))
	var hip := _skeleton.get_bone_global_pose(_rest["UpperLeg_" + side][0]).origin
	var thigh: Vector3 = _rest["LowerLeg_" + side][3] - _rest["UpperLeg_" + side][3]
	var shin: Vector3 = _rest["Foot_" + side][3] - _rest["LowerLeg_" + side][3]
	var upper := thigh.length()
	var lower := shin.length()
	var way := ankle - hip
	var far := minf(way.length(), (upper + lower) * 0.9995)
	way = way.normalized()
	var along := (upper * upper - lower * lower + far * far) / (2.0 * far)
	var pole := (Vector3.FORWARD - way * Vector3.FORWARD.dot(way)).normalized()
	var knee := hip + way * along + pole * sqrt(maxf(0.0, upper * upper - along * along))
	var d1 := (knee - hip).normalized()
	var d2 := (hip + way * far - knee).normalized()
	for pair: Array in [["UpperLeg_", _frame(d1, Vector3.RIGHT) * _frame(thigh.normalized(), Vector3.RIGHT).inverse()], ["LowerLeg_", _frame(d2, Vector3.RIGHT) * _frame(shin.normalized(), Vector3.RIGHT).inverse()], ["Foot_", Quaternion(Vector3.RIGHT, toes)]]:
		var bone: String = pair[0] + side
		var parent := _skeleton.get_bone_global_pose(_skeleton.get_bone_parent(_rest[bone][0])).basis.get_rotation_quaternion()
		_mix(bone, parent.inverse() * (pair[1] as Quaternion) * (_rest[bone][2] as Quaternion), 1.0)
	return (atan2(-d1.z, -d1.y) + atan2(-way.z, -way.y)) * 0.5


## Remembers where the arms were, so that they go over smoothly to the new task.
func _begin(now: String) -> void:
	for side: String in ["L", "R"]:
		for bone: String in ["UpperArm_", "LowerArm_", "Hand_"]:
			var index: int = _rest[bone + side][0]
			_before[bone + side] = _skeleton.get_bone_pose_rotation(index)
	_since = SWITCH if _doing == "?" else 0.0
	_doing = now
	for tool_name: String in TOOLS.get(now, []):
		_tool(tool_name)
	for tool_name: String in _in_hand:
		_in_hand[tool_name][1] = _in_hand[tool_name][0]
	if now == "plug" and _cable == null:
		_cable = MeshInstance3D.new()
		_cable.mesh = ImmediateMesh.new()
		_cable.material_override = Toon.make(null, Color("2fe0d0"), false, 0.0)
		add_child(_cable)
	if _cable != null:
		_cable.visible = now == "plug"


func _tool(tool_name: String) -> Node3D:
	if not _tools.has(tool_name):
		var node := Build3D.model(self, "res://assets/models/props/%s.glb" % tool_name, Vector3.ZERO)
		for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
			for i in mesh.mesh.get_surface_count():
				mesh.set_surface_override_material(i, Toon.make(null, (mesh.mesh.surface_get_material(i) as BaseMaterial3D).albedo_color, false, 0.0010))
		_tools[tool_name] = node
	return _tools[tool_name]


## Puts a tool with its +Y along `up` and its +Z towards `out`.
func _set_tool(tool_name: String, at: Vector3, up: Vector3, out: Vector3) -> void:
	var y := up.normalized()
	var z := (out - y * out.dot(y)).normalized()
	_wanted[tool_name] = Transform3D(Basis(y.cross(z), y, z), at)
	_tool(tool_name).transform = _wanted[tool_name]


## Tools go where the hand really is: on its way to a new task they travel with it, and they come and go in her palm.
func _carry_tools(delta: float) -> void:
	var blend := smoothstep(0.0, SWITCH, _since)
	var size := float(HEIGHT[role])
	for tool_name: String in _tools:
		var side: String = HOLDER.get(tool_name, "R")
		var bone: int = _rest["Hand_" + side][0]
		var pose := _skeleton.get_bone_global_pose(bone)
		var hand := Transform3D(Basis(pose.basis.get_rotation_quaternion() * (_rest["Hand_" + side][2] as Quaternion).inverse()), pose.origin * size)
		var used: bool = tool_name in TOOLS.get(_doing, []) and _wanted.has(tool_name) and _hands.has(side)
		if used:
			var goal := Transform3D(Basis(_hands[side][1] as Quaternion), (_hands[side][0] as Vector3) * size)
			var place: Transform3D = goal.affine_inverse() * (_wanted[tool_name] as Transform3D)
			if not _in_hand.has(tool_name) or _in_hand[tool_name][2] <= 0.0:
				_in_hand[tool_name] = [place, place, 1.0 if delta <= 0.0 else 0.001]
			_in_hand[tool_name][0] = (_in_hand[tool_name][1] as Transform3D).interpolate_with(place, blend)
		if not _in_hand.has(tool_name):
			continue
		var held: Array = _in_hand[tool_name]
		held[2] = move_toward(held[2], 1.0 if used else 0.0, delta * 6.0)
		var node := _tools[tool_name] as Node3D
		node.visible = held[2] > 0.0
		if node.visible:
			node.transform = hand * (held[0] as Transform3D) * Transform3D(Basis.from_scale(Vector3.ONE * maxf(0.01, held[2])), Vector3.ZERO)
	_wanted.clear()
	if _doing == "plug":
		var pose := _skeleton.get_bone_global_pose(_rest["Hand_L"][0])
		var loop := Transform3D(Basis(pose.basis.get_rotation_quaternion() * (_rest["Hand_L"][2] as Quaternion).inverse()), pose.origin * size) * _loop
		var plug := (_tools["plug"] as Node3D).transform.orthonormalized()
		var end := plug.origin - plug.basis.y * 0.03
		_draw_cable([end, end - plug.basis.y * 0.10 + Vector3(0, -0.05, 0), loop + Vector3(0.10, 0.06, -0.02), loop, loop + Vector3(-0.05, -0.12, 0.0), Vector3(-0.21, 0.55, -0.22), Vector3(-0.24, 0.12, -0.25), Vector3(-0.32, 0.012, -0.40), Vector3(-0.12, 0.012, -0.52)])


# --- The hands ---

## A closed hand around a tool, or whatever has `shapes` and stands at `tool`. `thumb` runs along it, `palm` is where the
## palm faces, `thick` how far its surface is from `at` and `slant` how much the hand leans along it, in radians.
func _grip(side: String, at: Vector3, thumb: Vector3, palm: Vector3, shapes: Array[Dictionary], tool: Transform3D, thick: float, slant: float = 0.0, index: float = INF) -> void:
	var along := thumb.normalized()
	var facing := (palm - along * palm.dot(along)).normalized()
	var fingers := facing.cross(along) if side == "R" else along.cross(facing)
	_place_hand(side, at, fingers * cos(slant) + along * sin(slant), facing, 1.06, Grasp.PALM + thick)
	_close_on(side, shapes, tool, Vector3.INF, index)


## An empty hand. `at` is where it touches, `reach` how far from the wrist: 1 is the root of the fingers and 2 their tips.
func _flat_hand(side: String, at: Vector3, fingers: Vector3, palm: Vector3, more: float = 0.0, reach: float = 1.0, depth: float = Grasp.PALM, index: float = INF) -> void:
	_place_hand(side, at, fingers, palm, reach, depth)
	_hands[side][2] = (_grasps[side] as Grasp).loose(more, index)


func _place_hand(side: String, at: Vector3, fingers: Vector3, palm: Vector3, reach: float, depth: float) -> void:
	var f := fingers.normalized()
	var n := (palm - f * palm.dot(f)).normalized()
	var knuckle := (_rest["MiddleProximal_" + side][3] as Vector3).distance_to(_rest["Hand_" + side][3])
	var wrist := at / float(HEIGHT[role]) - f * knuckle * reach - n * depth
	var out := Vector3.RIGHT if side == "R" else Vector3.LEFT
	var turn := Basis(f, n, f.cross(n)) * Basis(out, Vector3.DOWN, out.cross(Vector3.DOWN)).inverse()
	_hands[side] = [wrist, turn.get_rotation_quaternion(), []]


## A place in her own space, seen from the wrist with the hand in its rest turn.
func _from_hand(side: String, place: Transform3D) -> Transform3D:
	var size := float(HEIGHT[role])
	return Transform3D(Basis(_hands[side][1] as Quaternion), _hands[side][0]).affine_inverse() * Transform3D(place.basis, place.origin / size)


## The fingers bend until they touch. `over`: where the thumb presses, in her own space.
func _close_on(side: String, shapes: Array[Dictionary], tool: Transform3D, over: Vector3 = Vector3.INF, index: float = INF) -> void:
	var place := _from_hand(side, tool)
	var press := over if over == Vector3.INF else _from_hand(side, Transform3D(Basis.IDENTITY, over)).origin
	_hands[side][2] = (_grasps[side] as Grasp).around(shapes, place, press, index)
	_touching[side] = [shapes, place]


## Her left hand under something flat, with the thumb over its edge. `up`: metres from its middle.
func _hold_plate(tool_name: String, up: float) -> void:
	var board: Transform3D = _wanted[tool_name]
	var shape: Dictionary = SHAPES[tool_name][0]
	var half: Vector3 = shape.half
	var middle := board * (shape.at as Vector3)
	var page := board.basis
	var size := (_grasps["L"] as Grasp).scale()
	_place_hand("L", middle + page.x * (-half.x + 0.030 * size) + page.y * up - page.z * half.z, page.x + page.y * 0.5, page.z, 1.0, Grasp.PALM)
	_close_on("L", SHAPES[tool_name], board, middle + page.x * (-half.x + 0.020 * size) + page.y * (up + 0.052 * size) + page.z * (half.z + Grasp.THICK))


## Held as a pen, between thumb and two fingers. `at`: metres along the tool; `low`: where the little finger's side faces.
func _pinch(tool: Transform3D, along: Vector3, low: Vector3, at: float) -> void:
	var grasp: Grasp = _grasps["R"]
	var turn := _frame(along, low) * _frame(grasp.pen_way(), Vector3.BACK).inverse()
	_hands["R"] = [tool * Vector3(0, at, 0) / float(HEIGHT[role]) - turn * grasp.pinch(), turn, grasp.tripod()]


func _pinch_tool(tool_name: String, at: float, low: Vector3) -> void:
	var tool: Transform3D = _wanted[tool_name]
	_pinch(tool, tool.basis.y, low, at)
	_touching["R"] = [SHAPES[tool_name], _from_hand("R", tool)]


## The point she works on, in her own space.
func _spot(otherwise: Vector3) -> Vector3:
	return to_local(focus) if focus != Vector3.INF else otherwise


func _place_hands(now: String, step: float) -> void:
	match now:
		"broom":
			# Upright beside her; a little off the floor and leaning while she walks.
			var foot := Vector3(0.27, 0.05 * step, -0.17 - 0.10 * step)
			var up := Vector3(0.02, 1.0, 0.04 + 0.22 * step).normalized()
			_set_tool("broom", foot, up, Vector3.RIGHT)
			_grip("R", foot + up * 1.02, up, Vector3(-1, 0, -0.25), SHAPES.broom, _wanted.broom, 0.013)
		"sweep":
			var beat := _time * 2.6
			var top := Vector3(0.07 - 0.05 * sin(beat), 1.18, -0.32)
			var foot := Vector3(0.30 * sin(beat), 0.055 * maxf(0.0, -cos(beat)), -0.66 + 0.05 * cos(beat))
			var up := (top - foot).normalized()
			foot = top - up * 1.24
			_set_tool("broom", foot, up, Vector3(0.0, 0.3, 1.0))
			_grip("R", top - up * 0.02, up, Vector3(-1, 0, -0.35), SHAPES.broom, _wanted.broom, 0.013)
			_grip("L", top - up * 0.19, up, Vector3(1, 0, -0.30), SHAPES.broom, _wanted.broom, 0.013)
		"dust":
			var beat := _time * 5.0
			var at := _spot(Vector3(0.05, 0.98, -0.52)) + Vector3(0.10 * sin(beat), 0.02 * absf(cos(beat)), 0.05 * cos(beat * 0.5))
			var way := Vector3(-0.25, -0.50, -0.80).normalized()
			_set_tool("duster", at - way * 0.20, way, Vector3.UP)
			_grip("R", at - way * 0.20, way, Vector3(-1, 0.1, 0), SHAPES.duster, _wanted.duster, 0.012, 0.65)
			_flat_hand("L", Vector3(-0.17, 0.99, -0.30), Vector3(0.25, -0.15, -1), Vector3(0, -1, 0))
		"service":
			var at := _spot(Vector3(0.06, 1.02, -0.50))
			var way := Vector3(-0.30, -0.42, -0.85).normalized()
			var roll := 0.55 * sin(_time * 4.2)
			var bite := 0.010 * maxf(0.0, cos(_time * 4.2)) # Out of the screw while the wrist goes back.
			var grip := at - way * (0.150 + bite)
			_set_tool("screwdriver", grip, way, Vector3.UP.rotated(way, roll))
			_grip("R", grip, way, Vector3(-1, 0.2, 0).rotated(way, roll), SHAPES.screwdriver, _wanted.screwdriver, 0.015, 0.75)
			_flat_hand("L", at + Vector3(-0.17, 0.02, 0.03), Vector3(0.35, -0.35, -0.85), Vector3(0.7, -0.6, -0.1), 0.15, 1.5)
		"breaker":
			var at := _spot(Vector3(0.10, 1.25, -0.44))
			_place_hand("R", at, Vector3(-0.12, 0.05, -1), Vector3(0, -1, 0), 1.10, Grasp.PALM + 0.012)
			_close_on("R", SHAPES.lever, Transform3D(Basis.IDENTITY, at))
			var meter := Vector3(-0.13, 1.08, -0.27) + Vector3(0.02, 0.07, -0.02) * smoothstep(0.1, 0.9, sin(_time * 1.3)) # Now and then she reads it.
			_set_tool("tester", meter, Vector3(0.05, 1.0, -0.25), Vector3(0.25, 0.35, 1.0))
			_hold_plate("tester", -0.012)
		"plug":
			var port := _spot(Vector3(0.05, 0.98, -0.50))
			var way := Vector3(-0.10, -0.22, -0.95).normalized()
			var out := 0.045 + 0.075 * smoothstep(-0.2, 0.7, sin(_time * 1.7))
			var at := port - way * out
			_set_tool("plug", at, way, Vector3.UP)
			_pinch_tool("plug", -0.004, Vector3.DOWN)
			var loop := Vector3(-0.15, 1.03, -0.26)
			var along := Vector3(0.45, 0.85, -0.1).normalized()
			_grip("L", loop, along, Vector3(1, -0.4, -0.4), SHAPES.cable, Transform3D(Basis(Quaternion(Vector3.UP, along)), loop), 0.005)
			_loop = Transform3D(Basis(_hands["L"][1] as Quaternion), (_hands["L"][0] as Vector3) * float(HEIGHT[role])).affine_inverse() * loop
		"clipboard", "write":
			var middle := Vector3(-0.07, 1.07, -0.31)
			var up := Vector3(0.10, 0.62, -0.78).normalized()
			var out := Vector3(0.05, 0.78, 0.62)
			_set_tool("clipboard", middle, up, out)
			var page: Basis = _tool("clipboard").transform.basis
			_hold_plate("clipboard", -0.03)
			# Line after line, with the pen off the paper on the way back.
			var beat := _time * 0.8
			var word := fmod(beat, 1.0)
			var back := smoothstep(0.78, 1.0, word)
			var line := lerpf(fmod(floorf(beat), 5.0), fmod(floorf(beat) + 1.0, 5.0), back)
			var tip := middle + page.x * (-0.06 + 0.13 * (smoothstep(0.0, 0.78, word) - back)) + page.y * (0.06 - 0.022 * line + 0.004 * sin(_time * 21.0) * (1.0 - back)) + page.z * (0.007 + 0.022 * sin(back * PI))
			var way := (-page.z * 0.80 - page.x * 0.35 + page.y * 0.30).normalized()
			# Between lines of thought the pen waits beside the board, held the same way.
			var wait := 1.0 - _writing
			way = way.lerp(Vector3(-0.50, -0.62, -0.60).normalized(), wait).normalized()
			tip = tip.lerp(Vector3(0.085, 1.015, -0.335), wait)
			_set_tool("pen", tip - way * 0.070, way, page.y)
			_pinch_tool("pen", 0.036, (-page.z).lerp(Vector3(0.1, -1.0, 0.0), wait))
		"tablet", "measure":
			var side := now == "measure"
			var middle := Vector3(-0.14, 1.03, -0.27) if side else Vector3(-0.05, 1.08, -0.29)
			var up := Vector3(0.12, 0.66, -0.74).normalized()
			_set_tool("tablet", middle, up, Vector3(0.05, 0.74, 0.66))
			var page: Basis = _tool("tablet").transform.basis
			_hold_plate("tablet", -0.03)
			if side:
				var at := Vector3(0.15, 1.22, -0.40)
				var aim := (_spot(Vector3(0.0, 1.0, -1.2)) + Vector3(0.16 * sin(_time * 1.1), 0.05 * sin(_time * 1.9), 0.0) - at).normalized()
				var top := (Vector3.UP - aim * aim.y).normalized()
				_set_tool("thermometer", at, top, -aim)
				_grip("R", at, top, Vector3(-1, 0, 0), SHAPES.thermometer, _wanted.thermometer, 0.014)
			else:
				var beat := _time * 1.9
				var key := floorf(beat)
				var place := Vector2(sin((key - 1.0) * 2.3) * 0.055, cos((key - 1.0) * 1.7) * 0.075).lerp(Vector2(sin(key * 2.3) * 0.055, cos(key * 1.7) * 0.075), smoothstep(0.0, 0.5, beat - key))
				var press := 0.028 * (1.0 - smoothstep(0.25, 0.5, fmod(beat, 1.0)) + smoothstep(0.75, 1.0, fmod(beat, 1.0)))
				_flat_hand("R", middle + page.x * place.x + page.y * place.y + page.z * (0.010 + press), Vector3(-0.35, -0.42, -0.84), -page.z - page.x * 0.35, 0.85, 1.95, 0.0, 0.0)
		"carry", "take", "install":
			var at := Vector3(0, 1.04 + maxf(0.0, cargo.y * 0.5 - 0.13), -0.34) # A tall box goes higher, so that her hands get under it.
			if now != "carry":
				at = at.lerp(_spot(Vector3(0, 1.0, -0.46)), smoothstep(0.1, 0.9, _since) * (0.85 + 0.15 * sin(_time * 3.0)))
			at += Vector3(0, 0.008 * absf(sin(_stride)) * step, 0)
			cargo_at = at
			var half := cargo * 0.5
			var held := Transform3D(Basis.IDENTITY, at)
			if _cargo_shape[0].half != half:
				_cargo_shape = _shape_list([{"at": Vector3.ZERO, "half": half}])
			var tiny := cargo.x < 0.14 and cargo.y < 0.05
			if tiny: # One hand holds it by its edge and the other goes open under it.
				_pinch(Transform3D(Basis.IDENTITY, at + Vector3(half.x - 0.008, 0, half.z * 0.3)), Vector3(-0.25, 0.35, 0.9).normalized(), Vector3(-0.8, -0.6, 0.0), 0.0)
				_flat_hand("L", at + Vector3(-0.015, -half.y - 0.045, 0.01), Vector3(0.45, 0.05, -0.9), Vector3(0.1, 1.0, 0.0), 0.12)
			for side: String in ([] if tiny else ["L", "R"]):
				var sign := 1.0 if side == "R" else -1.0
				# By its lower corners: the palms on its sides and the fingers under it.
				var low := at + Vector3(half.x * sign, -half.y - 0.004, minf(half.z, 0.10) * 0.5)
				_place_hand(side, low, Vector3(0.0, -0.72, -0.70), Vector3(-1.0 * sign, 0, 0), 1.0, Grasp.PALM)
				var over := Vector3.INF
				if cargo.y < 0.09:
					over = low + Vector3(-0.016 * sign, cargo.y + 0.004 + Grasp.THICK, -0.035)
				_close_on(side, _cargo_shape, held, over)
		"push":
			for side: String in ["L", "R"]:
				var sign := 1.0 if side == "R" else -1.0
				_grip(side, cart_at + Vector3(0.17 * sign, 0, 0), Vector3(-sign, 0, 0), Vector3(0, -0.80, -0.60), SHAPES.cart, Transform3D(Basis.IDENTITY, cart_at), 0.014)
		"hips", "hip":
			for side: String in (["L", "R"] if now == "hips" else ["L"]):
				var sign := 1.0 if side == "R" else -1.0
				_flat_hand(side, Vector3(0.150 * sign, 1.005, -0.03), Vector3(-0.42 * sign, -0.25, -0.86), Vector3(-0.92 * sign, 0, 0.35), 0.15)
		"lap":
			var tall := float(HEIGHT[role])
			for side: String in ["L", "R"]:
				var sign := 1.0 if side == "R" else -1.0
				var hip := _skeleton.get_bone_global_pose(_rest["UpperLeg_" + side][0]).origin * tall
				var knee := _skeleton.get_bone_global_pose(_rest["LowerLeg_" + side][0]).origin * tall
				_flat_hand(side, hip.lerp(knee, 0.66) + Vector3(-0.012 * sign, 0.082, 0), Vector3(-0.42 * sign, -0.05, -0.9), Vector3(0, -1, 0), -0.08)
		"front":
			_flat_hand("R", Vector3(-0.015, 0.93, -0.185), Vector3(-0.92, -0.30, -0.10), Vector3(-0.1, 0.1, 1), 0.0)
			_flat_hand("L", Vector3(0.015, 0.94, -0.205), Vector3(0.92, -0.30, -0.10), Vector3(0.1, 0.1, 1), 0.0)
	if _shown.ends_with("true"):
		_flat_hand("R", _sink + Vector3(0.21 + 0.03 * sin(_time * 2.2), 1.10 + 0.04 * sin(_time * 3.1), -0.29), Vector3(0.25, 0.35, -0.9), Vector3(-0.45, 0.8, 0.1), -0.05)


## Bends each arm so that the wrist gets where the tool wants it.
func _reach(step: float, hello: float, working: bool, delta: float) -> void:
	var blend := smoothstep(0.0, SWITCH, _since)
	held_error = 0.0
	for side: String in ["L", "R"]:
		var sign := 1.0 if side == "R" else -1.0
		var grasp: Grasp = _grasps[side]
		var fingers: Array[Quaternion] = grasp.loose()
		if _hands.has(side):
			var hand: Array = _hands[side]
			var share := 1.0 if working or _doing in KEPT or talking else 1.0 - step
			_solve(side, sign, hand[0], hand[1], share)
			if share > 0.5:
				fingers = hand[2]
			if share > 0.99 and blend >= 1.0:
				held_error = maxf(held_error, _skeleton.get_bone_global_pose(_rest["Hand_" + side][0]).origin.distance_to(hand[0]))
		if side == "R" and hello > 0.001 and not _doing in KEPT:
			for pair: Array in [["UpperArm_R", _about(Vector3.BACK, -0.75)], ["LowerArm_R", _about(Vector3.BACK, 2.1 + sin(_time * 9.0) * 0.28) * _about(Vector3.RIGHT, PI * 0.5)], ["Hand_R", Quaternion.IDENTITY]]:
				_mix(pair[0], _local(pair[0], pair[1]), hello)
			if hello > 0.4:
				fingers = grasp.loose(-0.30)
		if blend < 1.0:
			for bone: String in ["UpperArm_", "LowerArm_", "Hand_"]:
				_mix(bone + side, _before[bone + side], 1.0 - blend)
		var shown: Array[Quaternion] = _fingers[side]
		var haste := 1.0 - exp(-14.0 * delta) if delta > 0.0 else 1.0
		for i in 15:
			shown[i] = shown[i].slerp(fingers[i], haste)
			_turn("%s%s_%s" % [Grasp.FINGERS[i / 3], Grasp.JOINTS[i % 3], side], shown[i])


## Metres of air between each finger and what that hand holds, thumb first; empty when it holds nothing. For tests.
func finger_air(side: String) -> Array[float]:
	if not _touching.has(side):
		return []
	return (_grasps[side] as Grasp).contact(_touching[side][0], _touching[side][1], _fingers[side])


func _solve(side: String, sign: float, wrist: Vector3, turn: Quaternion, share: float) -> void:
	var out := Vector3.RIGHT * sign
	var hinge0 := Vector3.UP * sign
	var shoulder := _skeleton.get_bone_global_pose(_rest["UpperArm_" + side][0]).origin
	var upper := (_rest["LowerArm_" + side][3] as Vector3).distance_to(_rest["UpperArm_" + side][3])
	var lower := (_rest["Hand_" + side][3] as Vector3).distance_to(_rest["LowerArm_" + side][3])
	var way := wrist - shoulder
	var far := clampf(way.length(), absf(upper - lower) + 0.02, (upper + lower) * 0.998)
	way = way.normalized()
	var along := (upper * upper - lower * lower + far * far) / (2.0 * far)
	var aside := sqrt(maxf(0.0, upper * upper - along * along))
	var pole := Vector3(1.15 * sign, -1.0, 0.35)
	pole = (pole - way * pole.dot(way)).normalized()
	var elbow := shoulder + way * along + pole * aside
	var hand := shoulder + way * far
	var d1 := (elbow - shoulder).normalized()
	var d2 := (hand - elbow).normalized()
	var hinge := d1.cross(d2).normalized()
	var arm := _frame(d1, hinge) * _frame((_rest["LowerArm_" + side][3] - _rest["UpperArm_" + side][3]).normalized(), hinge0).inverse()
	var fore := _frame(d2, hinge) * _frame((_rest["Hand_" + side][3] - _rest["LowerArm_" + side][3]).normalized(), hinge0).inverse()
	# Half of the wrist's roll is taken by the forearm, as in a real arm.
	var roll := turn * fore.inverse()
	var twist := d2 * Vector3(roll.x, roll.y, roll.z).dot(d2)
	var part := Quaternion(twist.x, twist.y, twist.z, roll.w)
	if part.length_squared() > 0.001:
		part = part.normalized()
		if part.w < 0.0:
			part = -part
		fore = Quaternion.IDENTITY.slerp(part, 0.5) * fore
	for pair: Array in [["UpperArm_", arm], ["LowerArm_", fore], ["Hand_", turn]]:
		var bone: String = pair[0] + side
		var parent := _skeleton.get_bone_global_pose(_skeleton.get_bone_parent(_rest[bone][0])).basis.get_rotation_quaternion()
		_mix(bone, parent.inverse() * (pair[1] as Quaternion) * (_rest[bone][2] as Quaternion), share)


static func _frame(way: Vector3, hinge: Vector3) -> Quaternion:
	var h := (hinge - way * hinge.dot(way)).normalized()
	return Basis(way, h, way.cross(h)).get_rotation_quaternion()


func _mix(bone: String, turn: Quaternion, share: float) -> void:
	var index: int = _rest[bone][0]
	_skeleton.set_bone_pose_rotation(index, _skeleton.get_bone_pose_rotation(index).slerp(turn.normalized(), share))


## The network cable: from the plug, through her other hand, down to the floor.
func _draw_cable(points: Array) -> void:
	var line := Curve3D.new()
	for i in points.size():
		var slope: Vector3 = ((points[mini(i + 1, points.size() - 1)] as Vector3) - (points[maxi(i - 1, 0)] as Vector3)) * 0.18
		line.add_point(points[i], -slope, slope)
	var baked := line.tessellate(3, 6.0)
	var mesh := _cable.mesh as ImmediateMesh
	mesh.clear_surfaces()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	mesh.surface_set_color(Color.WHITE)
	var before: Array[Vector3] = []
	for i in baked.size():
		var way := (baked[mini(i + 1, baked.size() - 1)] - baked[maxi(i - 1, 0)]).normalized()
		var side := way.cross(Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT).normalized()
		var over := side.cross(way)
		var ring: Array[Vector3] = []
		for k in 6:
			ring.append(side * cos(k * TAU / 6.0) + over * sin(k * TAU / 6.0))
		if i > 0:
			for k in 6:
				var n := (k + 1) % 6
				for corner: Array in [[baked[i - 1], before[k]], [baked[i], ring[k]], [baked[i], ring[n]], [baked[i - 1], before[k]], [baked[i], ring[n]], [baked[i - 1], before[n]]]:
					mesh.surface_set_normal(corner[1])
					mesh.surface_add_vertex(corner[0] + corner[1] * 0.0042)
		before = ring
	mesh.surface_end()


# --- Eyes, ears and face ---

## The eyes get there before the head, and wander a little.
func _look_around(yaw: float, pitch: float, ashamed: float, delta: float) -> void:
	_glance_left -= delta
	if _glance_left < 0.0:
		_glance_left = randf_range(0.8, 3.0)
		_glance = Vector2(randf_range(-0.22, 0.22), randf_range(-0.2, 0.15)) if randf() < 0.6 else Vector2.ZERO
	var way := Vector2(clampf((clampf(look.x, -1.5, 1.5) - yaw) * 1.6, -1.0, 1.0), clampf((look.y - pitch * 0.9) * 1.6, -1.0, 1.0)) + _glance
	# Ashamed, she cannot hold the look: down and aside, and up again now and then.
	var peek := smoothstep(0.55, 0.8, sin(_time * 1.1))
	way = way.lerp(Vector2(-0.7 if role.length() % 2 == 0 else 0.7, -0.6).lerp(way + Vector2(0, 0.7), peek), ashamed)
	var x := _ease("gaze_x", clampf(way.x, -1.0, 1.0), 16.0, delta) * EYES.x
	var y := _ease("gaze_y", clampf(way.y, -1.0, 1.0), 16.0, delta) * EYES.y
	for side: String in _gaze:
		var eye: Array = _gaze[side]
		# A positive yaw is to her left.
		_skeleton.set_bone_pose_position(eye[0], (eye[1] as Vector3) - (eye[2] as Vector3) * x + (eye[3] as Vector3) * y)


## A value that overshoots and settles, as an ear does.
func _bounce(key: String, target: float, delta: float) -> float:
	var held: Array = _springs_of.get_or_add(key, [target, 0.0])
	var left := minf(delta, 0.1)
	while left > 0.0:
		var dt := minf(left, 1.0 / 120.0)
		held[1] += ((target - float(held[0])) * 380.0 - float(held[1]) * 15.0) * dt
		held[0] += float(held[1]) * dt
		left -= dt
	return held[0]


func _listen(delta: float) -> void:
	var expression := _expression()
	var feeling: Array = FEELINGS["smile" if talking and not expression in ["scolded", "sad", "happy", "wow"] else expression]
	_twitch -= delta
	if _twitch < -0.32:
		_twitch = randf_range(1.2, 3.0) if talking else randf_range(2.0, 6.5)
	var flick := sin(clampf(-_twitch / 0.32, 0.0, 1.0) * TAU * 1.5) * 0.26 if _twitch < 0.0 and expression != "scolded" else 0.0
	var share := float(EAR_SHARE.get(role, 1.0))
	var step := 0.05 * sin(_stride * 2.0) * clampf(pace, 0.0, 1.0)
	var out := (_bounce("ear_out", feeling[0], delta) + step) * share + (0.03 * sin(_time * 34.0) if expression == "scolded" else 0.0)
	var back := _bounce("ear_back", feeling[1], delta) * absf(share)
	for side: String in ["L", "R"]:
		var sign := 1.0 if side == "R" else -1.0
		var mine := flick if (int(_time) % 2 == 0) == (side == "R") else 0.0
		_turn(_ears[side][0], _about(Vector3.BACK, -sign * (out + mine)) * _about(Vector3.RIGHT, back))
		_turn(_ears[side][1], _about(Vector3.BACK, -sign * (out * 0.35 + mine * 0.4)) * _about(Vector3.RIGHT, back * 0.3))


func _expression() -> String:
	if _fright > 0.0:
		return "wow"
	if mood != "":
		return mood
	var busy := task != "" and not task in ["carry", "push"]
	if _habit_left > 2.6:
		return "focus" if busy else ""
	var faces: Array = HABITS[role][1 if busy else 0]
	return faces[_habit % faces.size()]


func _shapes(delta: float) -> void:
	if _face == null:
		return
	_habit_left -= delta
	if _habit_left < 0.0:
		_habit += 1
		_habit_left = randf_range(5.0, 9.0)
	_blink -= delta
	if _blink < -0.13:
		_blink = 0.18 if randf() < 0.15 else randf_range(1.8, 5.0) # Now and then she blinks twice.
	var face: Dictionary = MOODS[_expression()]
	var shut := maxf(float(face.get("smile_eye", 0.0)), float(face.get("wink", 0.0)))
	_shape("blink", (1.0 - shut) * sin(clampf(-_blink / 0.13, 0.0, 1.0) * PI) if _blink < 0.0 else 0.0)
	var mouth := absf(sin(_time * 12.0)) * (0.6 + 0.4 * sin(_time * 3.7)) if talking else 0.0
	_shape("open", _ease("open", mouth * 0.75, 25.0, delta))
	_shape("ee", _ease("ee", (0.4 if sin(_time * 5.3) > 0.4 else 0.0) if talking else 0.0, 18.0, delta))
	for shape: String in ["smile", "smile_eye", "grin", "cat", "frown", "angry", "sad", "wide", "narrow", "pout", "brow_up", "blush", "oh", "wink"]:
		var target := float(face.get(shape, 0.0))
		if talking and shape in ["smile", "grin", "cat", "pout", "oh", "frown"]:
			target *= 0.25 # The mouth is busy.
		_shape(shape, _ease("face_" + shape, target, 9.0, delta))


func _shape(shape: String, value: float) -> void:
	var index := _face.find_blend_shape_by_name(shape)
	if index >= 0:
		_face.set_blend_shape_value(index, value)


static func _about(axis: Vector3, angle: float) -> Quaternion:
	return Quaternion(axis, angle)


func _local(bone: String, turn: Quaternion) -> Quaternion:
	var world: Quaternion = _rest[bone][2]
	return (_rest[bone][1] as Quaternion) * world.inverse() * turn * world


func _turn(bone: String, turn: Quaternion) -> void:
	if _rest.has(bone):
		_skeleton.set_bone_pose_rotation(_rest[bone][0], _local(bone, turn))
