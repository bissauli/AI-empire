class_name Blubi
extends Node3D
## The tiny whale maid who lives in the garage. What she does and says comes from GameSim.mascot;
## this only makes her fly, sit, work, look and pull faces.

const MODEL := "res://assets/characters/blubi/blubi.glb"
const PICTURE := "res://assets/characters/blubi/blubi_%s.webp"
## Material of the model -> its picture, whether it is lit flat, and whether it has an outline.
const LOOKS := {"body": ["body", false, true], "hair": ["head", false, true], "skin": ["head", true, false], "sclera": ["head", true, false],
	"eye": ["eye", true, false], "bits": ["bits", true, false], "headset": ["headset", false, true], "tail": ["tail", false, true], "paint": ["", false, true]}
## Mood -> how much of each expression of the model, for eyes, brows and mouth.
const EYES := {"smug": {"relaxed_eye": 1.0}, "sad": {"sad_eye": 0.12}, "wow": {"surprised_eye": 1.0}, "dizzy": {"squint": 1.0}}
const BROWS := {"smug": {"angry_brow": 0.4}, "sad": {"sad_brow": 1.0}, "wow": {"surprised_brow": 1.0}, "dizzy": {"sad_brow": 0.7}, "star": {"happy_brow": 1.0}}
const MOUTHS := {"smug": {"relaxed_mouth": 1.0}, "sad": {"angry_mouth": 0.8}, "wow": {"surprised_mouth": 0.6}, "dizzy": {"oh": 0.5}, "star": {"happy_mouth": 1.0}}
## The mouths she talks with.
const SYLLABLES: Array[Dictionary] = [{"Mouth_Open": 0.7}, {"ih": 0.8}, {"oh": 0.7}, {"ee": 0.8}, {"ou": 0.9}, {}, {"Mouth_Open": 0.4}, {"ee": 0.5}]
const BLINK_TIME := 0.19
## What `_turn` moves -> its bone. Every turn is about the axes of the whole model, whatever way the bone points.
const BONES := {"Neck": "Head", "Fin_L": "FinEar_L_0", "Fin_R": "FinEar_R_0", "Hand_L": "UpperArm_L", "Hand_R": "UpperArm_R", "Elbow_L": "LowerArm_L", "Elbow_R": "LowerArm_R",
	"Foot_L": "UpperLeg_L", "Foot_R": "UpperLeg_R", "Knee_L": "LowerLeg_L", "Knee_R": "LowerLeg_R", "Tail": "Tail_01"}
const ARMS_DOWN := 0.85 ## The model comes with open arms: this is how far they come down, in radians.
## What hangs loose: each chain of bones and how much it gives. Those of the head turn with it.
const LOOSE := {"Hair_Back_C": [3, 2.6], "Hair_Back_L1": [3, 2.6], "Hair_Back_R1": [3, 2.6], "Hair_Back_L2": [3, 2.8], "Hair_Back_R2": [3, 2.8], "Hair_Outer_L": [2, 3.2], "Hair_Outer_R": [2, 3.2],
	"Hair_Side_L": [2, 1.1], "Hair_Side_R": [2, 1.1], "Ahoge": [3, 2.4], "Skirt_FC": [3, 1.6], "Skirt_FL": [3, 1.6], "Skirt_FR": [3, 1.6], "Skirt_L": [3, 1.8], "Skirt_R": [3, 1.8],
	"Skirt_BC": [3, 1.8], "Skirt_BL": [3, 1.8], "Skirt_BR": [3, 1.8]}
## How the skirt opens when she sits: over the thighs in front, and spread behind.
const LAP := {"Skirt_FC": Vector3(0.62, 0, 0), "Skirt_FL": Vector3(0.66, 0, -0.10), "Skirt_FR": Vector3(0.66, 0, 0.10), "Skirt_L": Vector3(0.25, 0, -0.35), "Skirt_R": Vector3(0.25, 0, 0.35),
	"Skirt_BC": Vector3(-0.55, 0, 0), "Skirt_BL": Vector3(-0.5, 0, -0.2), "Skirt_BR": Vector3(-0.5, 0, 0.2)}
const ACTS := {"around": 2.8, "tilt": 1.8, "stretch": 1.9, "wave": 1.8, "twitch": 0.7} ## Small acts and their seconds.
const SIZE := 0.95
const LIGHT := Vector3(0.8, 0.8, 0.8) ## What the lamps of the garage give on her lit side.
const OUTLINE := 0.0011
const LAYER := 1 << 10 ## Her own layer of visuals, which the lamp over the bench leaves out.
const BED := Garage.BLUBI_BED + Vector3(0.02, 0.045, 0) ## She sits in the middle of her bed, or lies in it.
const POST := Vector3(2.70, Garage.BENCH_TOP - 0.10, 0.33) ## Where she sits to watch the router.
const HIPS := 0.146 * SIZE ## The height about which she leans.
const SEAT := 0.12 ## Closer than this to a seat, she sits down.
const MOST_RAISED := 0.5 ## How far back her head goes to look up, in radians.
const LIE := 0.75 ## How far back she lies to sleep, in radians.
const OVER := 2.95 ## How high she passes over the partitions of the hall, which end at 2.6.
const WORK_ZONE := Rect2(-3.7, -3.2, 7.4, 6.3) ## What they enclose, seen from above.
const HOLD := Vector3(0.5, 0.1, -0.25) ## The turn of an arm whose hand is on the edge of the tablet in her lap.
const HOLD_ELBOW := 1.12
const GRIP := Vector3(0.172, 0.237, -0.012) ## Where her right hand holds the duster, with her arms open.
## What she dusts, one place after another: around the PC, the desk and the shelf.
const DUSTY: Array[Vector3] = [Vector3(-0.72, Garage.BENCH_TOP, -2.2), Vector3(0.5, Garage.BENCH_TOP + 0.05, -2.2), Vector3(3.0, Garage.BENCH_TOP + 0.35, -0.6), Vector3(Garage.SHELF_X, 1.2, -0.4)]
const ERRAND := 3.2 ## Seconds she stays where she has something to do.

signal asked ## The player wants advice.
signal called ## The player wants to give her an order.

var garage: Garage
var player: Player
var mood := "idle"
var talking := false
var spot: Hotspot
var _model: Node3D
var _bones: Skeleton3D
var _rest := {} ## Bone -> its number, its turn by itself and in the model, and where it points.
var _pose := {} ## Part -> how far it is turned.
var _lag := {} ## Loose chain -> the sway each of its bones feels, later towards the tip.
var _wear: Array[Node3D] = [] ## What she wears at each stage.
var _neck: Node3D
var _attention := Vector2.ZERO ## How far her head is raised and turned towards the player.
var _face: MeshInstance3D
var _shapes := {} ## Expression -> its number in the face.
var _shown := {} ## Expression -> how much of it is on her face.
var _eyes: ShaderMaterial
var _sway := Vector3.ZERO
var _sway_speed := Vector3.ZERO
var _time := 0.0
var _mood_left := 0.0
var _tablet: Node3D
var _duster: Node3D
var _seat := Vector3.INF ## Where her job has her sitting, or INF.
var _sits := 0.0 ## 0 floating, 1 sitting.
var _errand := Vector3.INF
var _errand_left := 0.0
var _work := Vector3.ZERO ## What she is cleaning.
var _work_left := 0.0
var _peek := 0.0 ## Seconds left of getting in the way.
var _next_peek := 25.0
var _velocity := Vector3.ZERO
var _swing := {} ## part -> speed of its turn
var _beat := {} ## Phases of what flaps and wags: they speed up without a jump.
var _blink := 2.0 ## Seconds to the next blink; below zero, she is blinking.
var _drawn := "idle" ## The mood on her face, which changes behind a blink.
var _drowsy := 0.0 ## 0 awake, 1 fast asleep.
var _gaze := Vector2.ZERO
var _glance := Vector2.ZERO ## Where the eyes wander to when nothing calls them.
var _next_glance := 1.5
var _syllable := 0
var _next_syllable := 0.0
var _act := "" ## A small thing she does while she waits.
var _act_time := 0.0
var _next_act := 6.0
var _twirl := 1.0 ## 0 to 1 while she spins around.
var _squash := 0.0
var _squash_speed := 0.0
var _last_yaw := 0.0


## A still face, as for a photo.
func show_mood(p_mood: String) -> void:
	_shown.clear()
	for table: Dictionary in [EYES, BROWS, MOUTHS]:
		_shown.merge(table.get(p_mood, {}))
	_paint_face(p_mood == "star")


func setup(p_garage: Garage, p_player: Player) -> void:
	garage = p_garage
	player = p_player
	_model = (load(MODEL) as PackedScene).instantiate()
	_model.scale = Vector3.ONE * SIZE
	add_child(_model)
	_bones = _model.find_children("*", "Skeleton3D", true, false)[0]
	for i in _bones.get_bone_count():
		var children := _bones.get_bone_children(i)
		var at := _bones.get_bone_global_rest(i)
		var to: Vector3 = _bones.get_bone_global_rest(children[0]).origin - at.origin if not children.is_empty() else (_rest[_bones.get_bone_name(_bones.get_bone_parent(i))].way if i > 0 else Vector3.DOWN)
		_rest[_bones.get_bone_name(i)] = {"id": i, "local": _bones.get_bone_rest(i).basis.get_rotation_quaternion(), "turn": at.basis.get_rotation_quaternion(), "way": to.normalized()}
	_neck = _on_bone("Head")
	var looks := {}
	for look: String in LOOKS:
		var how: Array = LOOKS[look]
		var paint := Toon.make(load(PICTURE % how[0]) if how[0] != "" else null, Color.WHITE, how[1], OUTLINE if how[2] else 0.0)
		for part: ShaderMaterial in [paint, paint.next_pass]:
			if part != null:
				part.set_shader_parameter("faithful", true)
				part.set_shader_parameter("usual_light", LIGHT)
		looks[look] = paint
	_eyes = looks.eye
	looks.hair.set_shader_parameter("rounded", 0.8)
	looks.hair.set_shader_parameter("core", Vector4(0.0, 0.0, 0.10, 0.39)) # From the skirt to the middle of the head.
	for mesh: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		mesh.layers = LAYER
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh.extra_cull_margin = 0.3 # Her poses leave the box of the open arms.
		for i in mesh.mesh.get_surface_count():
			mesh.set_surface_override_material(i, looks[mesh.mesh.surface_get_material(i).resource_name])
	_face = _model.find_child("Face", true, false)
	for i in _face.mesh.get_blend_shape_count():
		_shapes[String((_face.mesh as ArrayMesh).get_blend_shape_name(i))] = i
	for i in 4:
		_wear.append(_model.find_child("Stage%d" % i, true, false))
	_tablet = Build3D.model(_model, "res://assets/models/blubi_tablet.glb", Vector3(0, 0.212, -0.106))
	_tablet.rotation.x = -1.0
	Build3D.box(_tablet, Vector3(0.134, 0.086, 0.001), Vector3(0, 0, 0.0048), Color.BLACK).material_override = Build3D.material(Color("7fd4f0"), true)
	for i in 3:
		Build3D.box(_tablet, Vector3(0.1 - 0.025 * i, 0.009, 0.001), Vector3(-0.0125 * i, 0.022 - 0.02 * i, 0.0054), Color.BLACK).material_override = Build3D.material(Color("fdfcff"), true)
	_duster = Build3D.model(_on_bone("Hand_R"), "res://assets/models/blubi_duster.glb", Vector3.ZERO)
	_duster.transform = _bones.get_bone_global_rest(_rest["Hand_R"].id).affine_inverse() * Transform3D(Basis(Vector3.BACK, ARMS_DOWN) * Basis.from_euler(Vector3(-PI * 0.5, -0.5, 0)), GRIP)
	for thing in [_tablet, _duster]:
		for mesh: MeshInstance3D in thing.find_children("*", "MeshInstance3D", true, false):
			mesh.layers = LAYER
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spot = Hotspot.make(Vector3(0.36, 0.5, 0.34),
		func() -> String:
			if garage.sim.held != "" or _errand_left > 0.0:
				return ""
			return Lang.t("Talk to Blubi"),
		func() -> String:
			called.emit()
			return "")
	spot.position.y = 0.27 * SIZE
	add_child(spot)
	position = Vector3(0.7, 1.2, -1.2)
	refresh()


## Something that goes where one of her bones goes.
func _on_bone(bone: String) -> Node3D:
	var node := BoneAttachment3D.new()
	_bones.add_child(node)
	node.bone_name = bone
	return node


func refresh() -> void:
	for i in 4:
		_wear[i].visible = garage.sim.mascot.stage == i
	spot.refresh()


## Pulls a face for a while.
func feel(p_mood: String, seconds: float = 3.0) -> void:
	if p_mood != mood:
		_squash_speed += {"star": 1.5, "wow": 1.9, "sad": -0.8}.get(p_mood, 0.7)
		if p_mood == "star":
			_twirl = 0.0
	mood = p_mood
	_mood_left = seconds
	_act = ""


## Flies somewhere, stays a moment and comes back.
func go(to: Vector3) -> void:
	_errand = to
	_errand_left = ERRAND


func _physics_process(delta: float) -> void:
	_time += delta
	_mood_left -= delta
	if _mood_left <= 0.0:
		mood = "idle"
	var asleep := garage.sim.mascot.quiet and not garage.sim.moving.away("bed") # On moving day her bed goes too.
	_seat = BED if asleep or garage.sim.mascot.doing("tablet") else POST if garage.sim.mascot.doing("watch") else Vector3.INF
	if _seat == BED and garage.sim.moving.away("bed") or _seat == POST and garage.sim.moving.away("router"):
		_seat = Vector3.INF
	var landed := _errand_left <= 0.0 and _seat != Vector3.INF and global_position.distance_to(_seat) < SEAT
	_sits = move_toward(_sits, 1.0 if landed else 0.0, delta * 3.0)
	_tablet.visible = garage.sim.mascot.doing("tablet") and landed
	_duster.visible = garage.sim.mascot.doing("clean")
	_fly(delta, asleep)
	_look(delta, asleep)
	_express(delta, asleep)
	_trail(delta)


func _fly(delta: float, asleep: bool) -> void:
	var stage := garage.sim.mascot.stage
	var head := player.camera.global_position
	var ahead := -player.camera.global_basis.z
	ahead.y = 0.0
	ahead = ahead.normalized()
	var right := player.camera.global_basis.x
	var want := head + ahead * 1.15 + right * 0.78 + Vector3(0, -0.42, 0)
	_errand_left -= delta
	_peek -= delta
	_next_peek -= delta
	if stage == 0 and garage.sim.mascot.doing("follow") and _next_peek <= 0.0 and player.enabled:
		# A beginner cannot stay out of the way for long.
		_next_peek = randf_range(28.0, 50.0)
		_peek = 1.8
		feel(["smug", "star", "wow"].pick_random(), 2.2)
	var follows := false
	if garage.crew.holding and not asleep:
		want = Vector3(1.6, 1.1, 2.5) # Behind the player: an interview is between two.
	elif _errand_left > 0.0 and not asleep:
		want = _errand
	elif _seat != Vector3.INF:
		want = _seat
	elif garage.sim.mascot.doing("clean"):
		want = _round(delta)
	elif _peek > 0.0:
		want = _clear(head, head + ahead * 0.85 + right * 0.16 + Vector3(0, -0.24, 0))
		follows = true
	else:
		want = _clear(head, want)
		follows = true
	want.y = clampf(want.y, 0.05 if _errand_left > 0.0 or not garage.sim.mascot.doing("follow") else 0.75, 2.2)
	want = _within(want, _place_at(head if follows else want))
	if _seat == Vector3.INF or _errand_left > 0.0:
		want.y += sin(_time * 2.1) * 0.03
	_velocity = _velocity.lerp((want - global_position) * (3.4 if _errand_left > 0.0 else 2.6), 1.0 - exp(-5.0 * delta))
	global_position += _velocity.limit_length(5.0) * delta
	spot.collision_layer = Hotspot.LAYER if _errand_left <= 0.0 and garage.sim.held == "" and not _covers_something() else 0

	var gaze := head - global_position
	if _errand_left > 0.0 and _velocity.length() > 0.4:
		gaze = _velocity
	elif _sits > 0.5 and not talking:
		gaze = Vector3(-1, 0, 0.0 if _seat == BED else -0.35)
	elif garage.sim.mascot.doing("clean") and not talking:
		gaze = _work - global_position
	var yaw := atan2(-gaze.x, -gaze.z)
	rotation.y = lerp_angle(rotation.y, yaw, 1.0 - exp(-6.0 * delta))
	var level := Vector2(gaze.x, gaze.z).length()
	var tilt := clampf(atan2(gaze.y, maxf(level, 0.1)), -0.4, 0.5)
	# She leans into her flight, and her head does the rest of the looking.
	var ahead_speed := -_velocity.dot(global_basis.z)
	_model.rotation.x = lerpf(_model.rotation.x, LIE * _drowsy if asleep else 0.0 if _sits > 0.5 else tilt * 0.45 - clampf(ahead_speed * 0.22, -0.3, 0.45), 1.0 - exp(-6.0 * delta))
	var bank := -_velocity.dot(global_basis.x) * 0.12 + 0.05 * (1.0 - _sits) * sin(_time * 1.3) + (sin(_time * 7.0) * 0.13 if mood == "dizzy" else 0.0)
	_model.rotation.z = lerpf(_model.rotation.z, bank, 1.0 - exp(-9.0 * delta))


## Cleaning, she goes from one place to the next: whatever is on the floor first, then the PC.
func _round(delta: float) -> Vector3:
	_work_left -= delta
	var mess := garage.sim.upkeep.mess
	if not mess.is_empty():
		_work = Garage.MESS_AT[mess[0]]
		return _work + Vector3(0, 0.12, 0.24)
	if _work_left <= 0.0 or not _work in DUSTY:
		_work_left = randf_range(6.0, 11.0)
		_work = DUSTY[(DUSTY.find(_work) + randi_range(1, DUSTY.size() - 1)) % DUSTY.size()]
	return _work + Vector3(0.0 if _work.z < -1.5 else -0.42 * signf(_work.x), 0.02, 0.42 if _work.z < -1.5 else 0.0)


## In the hall there is plenty to run into: she stays on the player's side of it.
func _clear(head: Vector3, want: Vector3) -> Vector3:
	if not _place_at(head) in Places.LIST or not Places.hall(_place_at(head)):
		return want
	var query := PhysicsRayQueryParameters3D.create(head, want, 1, [player.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return want if hit.is_empty() else head + (want - head).normalized() * maxf(head.distance_to(hit.position) - 0.35, 0.0)


## Keeps her in the place where she has to be (`goal`, or "" for the street), and takes her there through the doors.
func _within(want: Vector3, goal: String) -> Vector3:
	var from := global_position
	var here := _place_at(from)
	if here == goal:
		return _inside(want, from, here)
	var by := here if here != "" else goal # The door to cross now.
	var door := Vector3(Places.x(by) - Places.x(garage.sim.home), want.y, Garage.DOORWAY)
	var side := -1.0 if here != "" else 1.0 # Which side of it she is on.
	if by == garage.sim.home and not garage.doorway_open(): # She waits on her side.
		return _inside(door + Vector3(0, 0, 0.6 * side), from, here)
	# Line up with the middle of the door first, then cross.
	if absf(from.x - door.x) < 0.9 and absf(from.z - door.z) < 0.8:
		return door - Vector3(0, 0, 0.8 * side)
	return _inside(door + Vector3(0, 0, 0.6 * side), from, here)


## The nearest point to `want` in the place where she is, or the next one on the way to it.
func _inside(want: Vector3, from: Vector3, id: String) -> Vector3:
	if id == "":
		var street := garage.sim.loose.areas()[0]
		return Vector3(clampf(want.x, street.position.x + 0.3, street.end.x - 0.3), want.y, clampf(want.z, street.position.z + 0.2, street.end.z - 0.3))
	var x := Places.x(id) - Places.x(garage.sim.home)
	if not Places.hall(id):
		return Vector3(clampf(want.x, x - 3.2, x + 3.2), want.y, clampf(want.z, -2.65, 2.7))
	want.x = clampf(want.x, x - 12.0, x + 3.2)
	want.z = clampf(want.z, -18.6, 2.7)
	var zone := Rect2(WORK_ZONE.position + Vector2(x, 0.0), WORK_ZONE.size)
	var at := Vector2(from.x, from.z)
	var to := _off_partition(Vector2(want.x, want.z), zone)
	var within := zone.has_point(at)
	if within and zone.has_point(to) or not within and not _crosses(at, to, zone.grow(0.15)):
		# Coming down only once she is past them.
		return Vector3(to.x, OVER if from.y > 2.6 and _off_partition(at, zone) != at else want.y, to.y)
	if from.y > OVER - 0.2:
		return Vector3(to.x, OVER, to.y)
	var hold := _off_partition(at, zone)
	return Vector3(hold.x, OVER + 0.1, hold.y)


## A point over a partition, or close to one, moved to the side of it that is nearer.
static func _off_partition(at: Vector2, zone: Rect2) -> Vector2:
	if zone.has_point(at):
		return Vector2(maxf(at.x, zone.position.x + 0.45), maxf(at.y, zone.position.y + 0.45))
	var wide := zone.grow(0.3)
	if not wide.has_point(at):
		return at
	return Vector2(wide.position.x, at.y) if zone.position.x - at.x > zone.position.y - at.y else Vector2(at.x, wide.position.y)


static func _crosses(from: Vector2, to: Vector2, zone: Rect2) -> bool:
	for i in 21:
		if zone.has_point(from.lerp(to, i / 20.0)):
			return true
	return false


## The place one owns where that point is, or "" for the street.
func _place_at(at: Vector3) -> String:
	if at.z > Garage.DOORWAY:
		return ""
	for id in garage.sim.owned_places:
		var x := at.x - Places.x(id) + Places.x(garage.sim.home)
		if x < 3.65 and x > (-12.6 if Places.hall(id) else -3.65):
			return id
	return ""


## She never blocks the player's hand: with something to use behind her, the aim goes through her.
func _covers_something() -> bool:
	var ray := player.ray
	var query := PhysicsRayQueryParameters3D.create(ray.global_position, ray.to_global(ray.target_position), ray.collision_mask, [spot.get_rid()])
	query.collide_with_areas = true
	return get_world_3d().direct_space_state.intersect_ray(query).get("collider") is Hotspot


func _look(delta: float, asleep: bool) -> void:
	var glad := mood in ["star", "wow"]
	var sad := mood == "sad"
	var pace := clampf(_velocity.length() / 1.5, 0.0, 1.0)
	_drowsy = move_toward(_drowsy, 1.0 if asleep and global_position.distance_to(BED) < SEAT else 0.0, delta / (2.4 if asleep else 0.5))
	var typing := _tablet.visible
	var dusting := _duster.visible and pace < 0.3
	_fidget(delta, asleep or typing or dusting or talking or mood != "idle" or pace > 0.35)
	var t := _act_time
	var bump := sin(PI * clampf(t / ACTS.get(_act, 1.0), 0.0, 1.0)) # Up and back down along a small act.

	# Ears: they beat with her mood, and one twitches now and then.
	var flap := sin(_phase("flap", 1.5 if asleep else 13.0 if glad else 3.2, delta)) * (0.04 if asleep else 0.2 if glad else 0.09) + pace * 0.25 - (0.35 if sad else 0.0) - 0.15 * _drowsy
	var twitch := 0.35 * sin(t * 26.0) * bump if _act == "twitch" else 0.0
	_turn(delta, "Fin_L", Vector3(0, 0, -flap - twitch), 260.0)
	_turn(delta, "Fin_R", Vector3(0, 0, flap), 260.0)
	var wag := _phase("wag", 1.0 if asleep else 7.0 if glad else 1.2 if sad else 2.2, delta)
	_turn(delta, "Tail", Vector3(0.05 * sin(_time * 1.7) + (0.15 if sad else 0.0) - 0.95 * _sits - 0.35 * pace, (0.05 if asleep else 0.3 if glad else 0.16) * sin(wag), 0.06 * sin(wag - 0.9)), 90.0)
	for i in range(2, 6): # The wave runs along it, and the fluke comes last.
		_bend("Tail_0%d" % i, Basis.from_euler(Vector3(0.07 * sin(_time * 1.7 - 0.6 * i) + 0.12 * _sits, (0.03 if asleep else 0.17 if glad else 0.09) * sin(wag - 0.6 * i), 0)))

	# Arms: x swings them ahead and z lifts them, each side by itself.
	var breath := sin(_time * 2.4)
	var bent := Vector2(0.35, 0.35) + Vector2.ONE * 0.2 * pace # Her elbows: right and left.
	var arm_r := Vector3(-0.55 * pace, 0, 0.14 + 0.07 * breath)
	var arm_l := Vector3(-0.55 * pace, 0, 0.14 + 0.07 * sin(_time * 2.4 - 0.5))
	if asleep:
		arm_r = Vector3(0.15, 0, -0.12)
		arm_l = arm_r
		bent = Vector2(0.45, 0.45)
	elif typing and not glad:
		# One hand holds the tablet and the other taps it, in bursts.
		var burst := smoothstep(-0.2, 0.3, sin(_time * 1.1))
		arm_l = HOLD
		arm_r = HOLD + Vector3(0.1 + 0.13 * sin(_time * 15.0), 0.1 * sin(_time * 3.1) + 0.12, 0) * burst
		bent = Vector2(HOLD_ELBOW, HOLD_ELBOW)
	elif dusting and not talking and not glad:
		arm_r = Vector3(1.0 + 0.2 * sin(_time * 5.0), -0.45 + 0.4 * sin(_time * 10.0), 0.1)
		bent.x = 0.5
	elif glad:
		var cheer := _phase("cheer", 11.0, delta)
		arm_r = Vector3(0.35, 0, 1.0 + 0.24 * sin(cheer))
		arm_l = Vector3(0.35, 0, 1.0 + 0.24 * sin(cheer + 0.8))
	elif mood == "dizzy":
		arm_r = Vector3(0.2 * sin(_time * 7.0), 0, 0.55 + 0.2 * sin(_time * 7.0))
		arm_l = Vector3(-0.2 * sin(_time * 7.0), 0, 0.55 - 0.2 * sin(_time * 7.0))
	elif sad:
		arm_r = Vector3(0.55, 0, -0.05)
		arm_l = arm_r
		bent = Vector2(1.3, 1.3)
	elif talking:
		# One hand explains and the other waits; they swap every few seconds.
		var lead := smoothstep(-0.3, 0.3, sin(_time * 1.3))
		var point := Vector3(0.75 + 0.16 * sin(_time * 5.3), 0, 0.35 + 0.18 * sin(_time * 3.7))
		var rest := Vector3(0.2, 0, 0.12 + 0.05 * breath)
		arm_r = rest.lerp(point, lead)
		arm_l = point.lerp(rest, lead)
		bent = Vector2(0.4, 0.9).lerp(Vector2(0.9, 0.4), lead)
	elif _act == "stretch":
		arm_r = arm_r.lerp(Vector3(0.1, 0, 1.35), bump)
		arm_l = arm_l.lerp(Vector3(0.1, 0, 1.35), bump)
	elif _act == "wave":
		arm_r = arm_r.lerp(Vector3(0.4, 0, 1.15 + 0.3 * sin(t * 12.0)), smoothstep(0.0, 0.3, bump))
	_turn(delta, "Hand_R", arm_r)
	_turn(delta, "Elbow_R", Vector3(0, bent.x, 0))
	_turn(delta, "Elbow_L", Vector3(0, -bent.y, 0))
	_curl("R", 1.15 if _duster.visible else 0.55 if typing else 0.25)
	_curl("L", 0.9 if typing else 0.25)
	_turn(delta, "Hand_L", Vector3(arm_l.x, -arm_l.y, -arm_l.z))

	# Sitting, her legs come out from under the skirt.
	var kick := lerpf(-0.75 * pace - 0.08, 1.35 - LIE * _drowsy, _sits)
	var step := sin(_phase("step", 1.2 if asleep else 9.0 if glad else 2.6, delta)) * (0.03 if asleep else 0.22 if glad else 0.14)
	_turn(delta, "Foot_L", Vector3(kick + step, 0, 0.06), 110.0)
	_turn(delta, "Foot_R", Vector3(kick - step, 0, -0.06), 110.0)
	# Knees only fold backwards; in the air one hangs a little more than the other.
	_turn(delta, "Knee_L", Vector3(minf(0.0, lerpf(-0.30 - 0.35 * pace, -0.22, _sits) - step), 0, 0), 110.0)
	_turn(delta, "Knee_R", Vector3(minf(0.0, lerpf(-0.12 - 0.35 * pace, -0.22, _sits) + step), 0, 0), 110.0)
	for side: String in ["L", "R"]: # Toes point down while nothing is under them.
		_bend("Foot_" + side, Basis(Vector3.RIGHT, -0.45 * (1.0 - _sits)))

	var nod := Vector3(0.04 * sin(_time * 1.1) + 0.12 * pace, 0.05 * sin(_time * 0.6), 0.05 * sin(_time * 0.8))
	if asleep:
		# The head falls little by little, and rises with each breath.
		nod = Vector3(-0.24 * _drowsy + 0.04 * sin(_time * 1.2), 0.0, 0.15 * _drowsy)
	elif typing and not talking:
		nod = Vector3(-0.2 + 0.03 * sin(_time * 1.1), 0.04 * sin(_time * 0.7), 0.05 * sin(_time * 0.5))
	elif mood == "dizzy":
		nod = Vector3(0.1 * cos(_time * 7.0), 0, 0.17 * sin(_time * 7.0))
	elif mood == "smug":
		nod = Vector3(0.12, 0.1, 0.16 + 0.03 * sin(_time * 2.0))
	elif sad:
		nod = Vector3(-0.22, 0.05 * sin(_time * 1.1), 0.05 * sin(_time * 1.5))
	elif talking:
		nod += Vector3(0.05 * sin(_time * 5.3), 0, 0.05 * sin(_time * 2.9))
	elif _act == "around":
		nod.y += 0.38 * sin(TAU * t / ACTS.around)
	elif _act == "tilt":
		nod.z += 0.24 * bump
	elif _act == "stretch":
		nod.x += 0.18 * bump
	# Everybody is taller than her: she raises her face to whoever is in front, or all they see is hair.
	var seen := _model.global_basis.orthonormalized().inverse() * (player.camera.global_position - _neck.global_position)
	var facing := atan2(-seen.x, -seen.z)
	var attention := Vector2.ZERO
	if not asleep and _errand_left <= 0.0 and seen.length() < 3.0 and absf(facing) < 1.6:
		attention = Vector2(clampf(atan2(seen.y, Vector2(seen.x, seen.z).length()), -0.3, MOST_RAISED), clampf(facing, -0.7, 0.7))
		if typing and not talking:
			nod.x = 0.03 * sin(_time * 1.1)
	_attention = _attention.lerp(attention, 1.0 - exp(-5.0 * delta))
	nod += Vector3(_attention.x, _attention.y, 0)
	_turn(delta, "Neck", nod, 90.0)

	# She stretches when she jumps, flattens when she stops, and breathes.
	_squash_speed += (-_squash * 170.0 - _squash_speed * 13.0) * delta
	_squash = clampf(_squash + _squash_speed * delta, -0.12, 0.12)
	var tall := _squash + (0.012 * sin(_time * 1.2) if asleep else 0.005 * breath) + (0.03 * bump if _act == "stretch" else 0.0)
	_model.scale = Vector3(1.0 - tall * 0.5, 1.0 + tall, 1.0 - tall * 0.5) * SIZE
	_twirl = minf(1.0, _twirl + delta / 0.75)
	_model.rotation.y = TAU * smoothstep(0.0, 1.0, _twirl)
	_model.position = Vector3(0, HIPS, 0) - _model.basis.orthonormalized() * Vector3(0, HIPS, 0)


## Now and then, with nothing else to do, she does something small.
func _fidget(delta: float, busy: bool) -> void:
	if busy:
		_act = ""
		_next_act = maxf(_next_act, 2.5)
		return
	if _act != "":
		_act_time += delta
		if _act_time >= ACTS[_act]:
			_act = ""
			_next_act = randf_range(4.0, 9.0)
		return
	_next_act -= delta
	if _next_act <= 0.0:
		_act = ACTS.keys().pick_random()
		_act_time = 0.0


## Brows, eyes and mouth, each with its own time.
func _express(delta: float, asleep: bool) -> void:
	_blink -= delta
	if _drawn != mood and _blink > 0.0:
		_blink = 0.0 # A new face comes out from behind a blink.
	var shut := Vector2.ZERO # How closed her left and right eyes are.
	if _blink <= 0.0:
		var along := -_blink / BLINK_TIME
		if along >= 0.5:
			_drawn = mood
		if along >= 1.0:
			_blink = 0.22 if randf() < 0.15 else randf_range(2.2, 5.5) # Some are double.
		elif _drawn != "dizzy":
			shut = Vector2.ONE * minf(1.0, 1.35 * sin(PI * along))
	var glad := _drawn == "star"
	if glad and mood == "star" and _mood_left > 0.0 and fmod(_mood_left, 2.4) < 0.9:
		shut = Vector2.ONE # Laughing.
	if _act == "wave":
		shut.x = maxf(shut.x, smoothstep(0.45, 0.55, _act_time) * smoothstep(1.25, 1.12, _act_time)) # A wink.
	elif _act == "stretch":
		shut = shut.max(Vector2.ONE * smoothstep(0.35, 0.5, _act_time) * smoothstep(1.5, 1.35, _act_time))
	shut = shut.max(Vector2.ONE * smoothstep(0.1, 0.8, _drowsy))

	var lips: Dictionary = MOUTHS.get(_drawn, {})
	if talking and not asleep:
		_next_syllable -= delta
		if _next_syllable <= 0.0:
			_syllable = (_syllable + randi_range(1, SYLLABLES.size() - 1)) % SYLLABLES.size()
			_next_syllable = randf_range(0.07, 0.13)
		lips = SYLLABLES[_syllable]
	elif _drowsy > 0.7:
		lips = {"ou": 0.25 + 0.2 * sin(_time * 1.2)}
	elif _act == "stretch" and shut.x > 0.5:
		lips = {"oh": 0.8}
	var want := {}
	want.merge(BROWS.get(_drawn, {}))
	want.merge(lips)
	for shape: String in _shapes:
		_shown[shape] = lerpf(_shown.get(shape, 0.0), want.get(shape, 0.0), 1.0 - exp(-22.0 * delta))
	# Lids and moods would add up and break the eye: what one closes, the other lets go.
	for table: Dictionary in EYES.values():
		for shape: String in table:
			_shown[shape] = 0.0
	for shape: String in EYES.get(_drawn, {}):
		_shown[shape] = float(EYES[_drawn][shape]) * (1.0 - maxf(shut.x, shut.y))
	var smiling := "blink_smile_" if glad or _act == "wave" else "blink_"
	var other := "blink_" if smiling == "blink_smile_" else "blink_smile_"
	for side in 2:
		_shown[smiling + "LR"[side]] = shut[side]
		_shown[other + "LR"[side]] = 0.0
	_paint_face(glad)

	# The eyes go first and the head follows: they aim at the player, or ahead when she has something to do.
	_next_glance -= delta
	if _next_glance <= 0.0:
		_next_glance = randf_range(0.8, 2.6)
		_glance = Vector2.ZERO if talking or randf() < 0.55 else Vector2(randf_range(-4.0, 4.0), randf_range(-1.5, 2.0))
	var target := player.camera.global_position
	if _errand_left > 0.0 and _velocity.length() > 0.4:
		target = global_position + _velocity * 3.0
	var seen := (_model.global_basis.orthonormalized() * _basis_of("Neck")).inverse() * (target - _neck.global_position)
	var aim := Vector2(seen.x, -seen.y).normalized() if seen.z > 0.0 else Vector2(seen.x, -seen.y) / maxf(seen.length(), 0.01)
	var look := aim * 9.0 + _glance
	if _act == "around":
		look = Vector2(6.0 * sin(TAU * clampf(_act_time + 0.18, 0.0, ACTS.around) / ACTS.around), 0)
	if _tablet.visible and not talking:
		look = Vector2(3.0 * sin(_time * 1.9), 2.4) # Reading.
	if mood == "sad":
		look += Vector2(0, 2.0)
	_gaze = _gaze.lerp(look.clamp(Vector2(-5.5, -2.5), Vector2(5.5, 2.5)), 1.0 - exp(-26.0 * delta))
	for eye: String in ["Eye_L", "Eye_R"]:
		_bend(eye, Basis.from_euler(Vector3(-_gaze.y, -_gaze.x, 0) * 0.024))


func _paint_face(stars: bool) -> void:
	for shape: String in _shapes:
		_face.set_blend_shape_value(_shapes[shape], _shown.get(shape, 0.0))
	_eyes.set_shader_parameter("cell", Vector2(0.5 if stars else 0.0, 0.0))


## An angle that advances at this speed, whatever its speed was before.
func _phase(what: String, speed: float, delta: float) -> float:
	_beat[what] = fmod(float(_beat.get(what, 0.0)) + speed * delta, TAU)
	return _beat[what]


## Springs a part towards a pose: it gets there, passes a little and settles.
func _turn(delta: float, part: String, pose: Vector3, stiff: float = 150.0) -> void:
	var now: Vector3 = _pose.get(part, Vector3.ZERO)
	var speed: Vector3 = _swing.get(part, Vector3.ZERO)
	speed += ((pose - now) * stiff - speed * 1.25 * sqrt(stiff)) * delta
	_swing[part] = speed
	_pose[part] = now + speed * delta
	var turn := _basis_of(part)
	if part.begins_with("Hand"):
		turn = turn * Basis(Vector3.BACK, -ARMS_DOWN if part == "Hand_R" else ARMS_DOWN)
	_bend(BONES[part], turn)


func _basis_of(part: String) -> Basis:
	return Basis.from_euler(_pose.get(part, Vector3.ZERO))


## Turns a bone about the axes of the model.
func _bend(bone: String, turn: Basis) -> void:
	var rest: Dictionary = _rest[bone]
	var own: Quaternion = rest.turn
	_bones.set_bone_pose_rotation(rest.id, (rest.local as Quaternion) * own.inverse() * turn.get_rotation_quaternion() * own)


## Closes the fingers of a hand, whose palm looks down when her arms are open.
func _curl(side: String, much: float) -> void:
	var turn := Basis(Vector3.BACK, -much if side == "R" else much)
	for finger: String in ["Index", "Middle", "Ring", "Little"]:
		for joint: String in ["Proximal", "Intermediate"]:
			_bend(finger + joint + "_" + side, turn)


## Hair, skirt and ahoge stay behind when she moves or turns, swing past when she stops, and hang when she leans.
func _trail(delta: float) -> void:
	var yaw := rotation.y + _model.rotation.y
	var spin := clampf(wrapf(yaw - _last_yaw, -PI, PI) / delta, -9.0, 9.0)
	_last_yaw = yaw
	var pull := -_velocity * 0.045 - _model.global_basis.x.normalized() * spin * 0.0065
	pull.y -= minf(pull.length() * 0.25, 0.01) + _squash * 0.25
	_sway_speed += ((pull.limit_length(0.07) - _sway) * 90.0 - _sway_speed * 9.0) * delta
	_sway += _sway_speed * delta
	var to_model := _model.global_basis.orthonormalized().inverse()
	var head := _basis_of("Neck")
	var pace := clampf(_velocity.length() / 1.5, 0.0, 1.0)
	for chain: String in LOOSE:
		var skirt := chain.begins_with("Skirt")
		var frame := to_model if skirt else head.inverse() * to_model
		var hang := Vector3.ZERO if skirt or chain == "Ahoge" else (frame * Vector3.DOWN - Vector3.DOWN) * 0.10
		var feels := frame * _sway + hang
		var lap: Vector3 = LAP.get(chain, Vector3.ZERO) * _sits
		if chain.begins_with("Skirt_F"):
			lap *= 1.0 - _drowsy # Lying back, her thighs open less from her body.
		elif chain.begins_with("Skirt_B"):
			lap.x -= 0.30 * pace * (1.0 - _sits) # Her legs trail and push it.
		var lags: Array = _lag.get_or_add(chain, [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])
		for i: int in LOOSE[chain][0]:
			var wave := Vector3(sin(_time * 2.3 + i * 0.9 + chain.hash() % 7), 0, cos(_time * 1.9 + i * 0.8 + chain.hash() % 5)) * 0.007
			lags[i] = (lags[i] as Vector3).lerp(feels if i == 0 else lags[i - 1], 1.0 - exp(-16.0 * delta))
			var bone := "%s_%d" % [chain, i]
			var lean := (_rest[bone].way as Vector3).cross(lags[i] + wave) * float(LOOSE[chain][1])
			var turn := Basis(lean.normalized(), minf(lean.length(), 0.45)) if lean.length() > 0.0001 else Basis.IDENTITY
			_bend(bone, turn * Basis.from_euler(lap) if i == 0 else turn)
