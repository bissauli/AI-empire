class_name Figure
extends Node3D
## One of the crew: the shared body with her own hair, clothes and tools, moved by code. She faces -Z.
## The courier is a model of her own with the same bone and face shape names.
## Turns are given in the model's axes: X her right, Y up, -Z ahead, from a pose with the arms out.

const MODEL := "res://assets/characters/crew/crew.glb"
const TEXTURES := "res://assets/characters/crew/%s_%s.webp"
const COURIER := "res://assets/characters/hiyori/"
const SHIRTS := {"engineer": "4a2f2c", "electrician": "2f4668", "cleaner": "f7fbfa", "curator": "2f3a5c", "network": "1d2030"}
const PANTS := {"engineer": "4a5058", "electrician": "2f4668", "cleaner": "56707a", "curator": "34384a", "network": "272a3d"}
const HEIGHT := {"engineer": 1.0, "electrician": 1.03, "cleaner": 0.97, "curator": 1.02, "network": 0.95, "courier": 1.0}
const HOLDING := {"cleaner": "R", "curator": "L"} ## The hand that carries something.
## Bones that swing by themselves: first of the chain -> last.
const SPRINGS := {
	"back.001": "back.003", "back_.L.001": "back_.L.003", "back_.R.001": "back_.R.003",
	"front_.L.001": "front_.L.003", "front_.R.001": "front_.R.003", "hair_front.001": "hair_front.003", "ahoge.001": "ahoge.004",
	"dog_ear.L.001": "dog_ear.L.002", "dog_ear.R.001": "dog_ear.R.002",
}
const COURIER_SPRINGS := {
	"HairSide_L.001": "HairSide_L.006", "HairSide_R.001": "HairSide_R.006", "HairBackA.001": "HairBackA.005",
	"HairBack_L.001": "HairBack_L.003", "HairBack_R.001": "HairBack_R.003",
}
const ARM_DOWN := 1.28

var role := ""
var look := Vector2.ZERO ## Yaw and pitch of the gaze, from her own front.
var pace := 0.0 ## Walking speed, metres per second.
var work := 0.0 ## 0 to 1: hands busy ahead of her.
var wave := 0.0 ## 0 to 1: right arm up.
var carry := 0.0 ## 0 to 1: both hands holding something in front.
var talking := false
var mood := "" ## A shape held on the face: "smile", "sad", "angry", "oh" or "".

var _skeleton: Skeleton3D
var _face: MeshInstance3D
var _rest := {} ## bone -> [index, local rest rotation, model-space rest rotation]
var _time := randf() * 10.0
var _stride := 0.0
var _blink := 2.0
var _eased := {}


func setup(p_role: String) -> void:
	role = p_role
	var model := (load(COURIER + "hiyori.glb" if role == "courier" else MODEL) as PackedScene).instantiate() as Node3D
	add_child(model)
	model.scale = Vector3.ONE * float(HEIGHT[role])
	_skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var owner_role := mesh.name.get_slice("_", 1) if role != "courier" and "_" in mesh.name else role
		if owner_role != role:
			mesh.free()
			continue
		for i in mesh.mesh.get_surface_count():
			mesh.set_surface_override_material(i, _material(mesh.mesh.surface_get_material(i)))
		if mesh.name == "Face":
			_face = mesh
	for i in _skeleton.get_bone_count():
		_rest[_skeleton.get_bone_name(i)] = [i, _skeleton.get_bone_rest(i).basis.get_rotation_quaternion(), _skeleton.get_bone_global_rest(i).basis.get_rotation_quaternion()]
	var springs := SpringBoneSimulator3D.new()
	_skeleton.add_child(springs)
	var chains: Dictionary = COURIER_SPRINGS if role == "courier" else SPRINGS
	springs.setting_count = chains.size()
	for i in chains.size():
		springs.set_root_bone_name(i, chains.keys()[i])
		springs.set_end_bone_name(i, chains.values()[i])
		springs.set_extend_end_bone(i, true)
		springs.set_end_bone_length(i, 0.05)
		springs.set_stiffness(i, 1.6)
		springs.set_drag(i, 0.45)
		springs.set_gravity(i, 0.25)
	_pose(0.0)


func _material(source: Material) -> Material:
	var name := source.resource_name.get_slice(".", 0)
	if role == "courier":
		return Toon.make(load(COURIER + name + ".webp"), Color.WHITE, name == "face", 0.0 if name == "face" else 0.0012)
	match name:
		"face", "hair", "skin", "cloth": return Toon.make(load(TEXTURES % [role, name]), Color.WHITE, name == "face", 0.0 if name == "face" else 0.0016)
		"shirt": return Toon.make(null, Color(SHIRTS[role]))
		"pants": return Toon.make(null, Color(PANTS[role]))
	return Toon.make(null, (source as BaseMaterial3D).albedo_color, false, 0.0012)


func _process(delta: float) -> void:
	_time += delta
	_stride += pace * delta * 4.4
	_pose(delta)
	_shapes(delta)


func _ease(key: String, target: float, speed: float, delta: float) -> float:
	_eased[key] = lerpf(float(_eased.get(key, target)), target, 1.0 - exp(-speed * delta))
	return _eased[key]


func _pose(delta: float) -> void:
	var step := _ease("step", clampf(pace / 1.1, 0.0, 1.0), 8.0, delta)
	var busy := _ease("busy", work, 5.0, delta)
	var hello := _ease("hello", wave, 7.0, delta)
	var yaw := _ease("yaw", clampf(look.x, -1.0, 1.0), 7.0, delta)
	var pitch := _ease("pitch", clampf(look.y, -0.5, 0.4), 7.0, delta)
	var breath := sin(_time * 1.8)
	var swing := sin(_stride)
	var hips := _skeleton.get_bone_rest(_rest["Hips"][0]).origin
	_skeleton.set_bone_pose_position(_rest["Hips"][0], hips + Vector3(0, -0.012 * step * (0.5 + 0.5 * cos(_stride * 2.0)) - 0.004 * absf(breath), 0))
	_turn("Hips", _about(Vector3.UP, swing * 0.09 * step))
	_turn("Spine", _about(Vector3.RIGHT, breath * 0.012 - 0.05 * step - 0.16 * busy) * _about(Vector3.UP, -swing * 0.1 * step))
	_turn("Neck", _about(Vector3.UP, yaw * 0.4) * _about(Vector3.RIGHT, pitch * 0.4))
	_turn("Head", _about(Vector3.UP, yaw * 0.5) * _about(Vector3.RIGHT, pitch * 0.5) * _about(Vector3.BACK, 0.1 * hello + 0.03 * sin(_time * 0.7)))
	for side: String in ["L", "R"]:
		var sign := 1.0 if side == "R" else -1.0
		var leg := swing * sign
		_turn("UpperLeg_" + side, _about(Vector3.RIGHT, (0.16 + leg * 0.46) * step))
		_turn("LowerLeg_" + side, _about(Vector3.RIGHT, -(0.12 + maxf(0.0, -cos(_stride) * sign) * 0.85) * step))
		_turn("Foot_" + side, _about(Vector3.RIGHT, 0.16 * leg * step))
		var free := 0.25 if HOLDING.get(role, "") == side else 1.0
		var reach := busy * free
		var arm := _about(Vector3.RIGHT, -leg * 0.42 * step * free + reach * (0.62 + 0.06 * sin(_time * 5.0 + sign))) * _about(Vector3.BACK, -(ARM_DOWN + breath * 0.015 - 0.12 * step) * sign)
		var elbow := _about(Vector3.UP, (0.14 + 0.3 * step * free + reach * (0.95 + 0.16 * sin(_time * 7.0 + sign * 1.4))) * sign)
		if role == "curator" and side == "L":
			elbow = _about(Vector3.UP, -1.35)
		if side == "R" and HOLDING.get(role, "") != "R":
			arm = arm.slerp(_about(Vector3.BACK, -0.75), hello)
			elbow = elbow.slerp(_about(Vector3.BACK, 2.1 + sin(_time * 9.0) * 0.28) * _about(Vector3.RIGHT, PI * 0.5), hello)
		var held := _ease("carry", carry, 6.0, delta)
		if held > 0.001:
			arm = arm.slerp(_about(Vector3.RIGHT, 0.45) * _about(Vector3.BACK, -ARM_DOWN * sign), held)
			elbow = elbow.slerp(_about(Vector3.UP, 1.45 * sign), held)
		_turn("UpperArm_" + side, arm)
		_turn("LowerArm_" + side, elbow)
		# Half-closed fingers; a closed hand around whatever it carries.
		var grip := 1.25 if HOLDING.get(role, "") == side else 0.35
		for finger: String in ["Index", "Middle", "Ring", "Little"]:
			for joint: String in ["Proximal", "Intermediate", "Distal"]:
				_turn("%s%s_%s" % [finger, joint, side], _about(Vector3.BACK, -grip * sign * (1.0 - 0.8 * (hello if side == "R" else 0.0))))


func _shapes(delta: float) -> void:
	if _face == null:
		return
	_blink -= delta
	if _blink < -0.12:
		_blink = randf_range(1.8, 5.0)
	_shape("blink", 1.0 if _blink < 0.0 else 0.0)
	_shape("open", _ease("mouth", absf(sin(_time * 12.0)) * 0.75 if talking else 0.0, 25.0, delta))
	for shape: String in ["smile", "sad", "angry", "oh"]:
		_shape(shape, _ease(shape, 1.0 if mood == shape and not (talking and shape in ["smile", "oh"]) else 0.0, 9.0, delta))
	_shape("smile_eye", _ease("eyes", (0.15 if role == "courier" else 0.55) if mood == "smile" else 0.0, 9.0, delta))


func _shape(shape: String, value: float) -> void:
	var index := _face.find_blend_shape_by_name(shape)
	if index >= 0:
		_face.set_blend_shape_value(index, value)


static func _about(axis: Vector3, angle: float) -> Quaternion:
	return Quaternion(axis, angle)


func _turn(bone: String, turn: Quaternion) -> void:
	var rest: Array = _rest[bone]
	var world: Quaternion = rest[2]
	_skeleton.set_bone_pose_rotation(rest[0], (rest[1] as Quaternion) * world.inverse() * turn * world)
