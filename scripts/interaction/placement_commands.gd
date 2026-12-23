extends RefCounted

# Placement history belongs to the live scene. The build model never owns these nodes.
class Placement extends BuildCommand:
	var held: HeldItemController
	var world_node: Node3D
	var target_pos: Vector3
	var target_rot_deg: Vector3
	var _prev_pos := Vector3.ZERO
	var _prev_rot_deg := Vector3.ZERO

	func _init(p_held: HeldItemController, p_world: Node3D, p_pos: Vector3, p_rot: Vector3) -> void:
		held = p_held
		world_node = p_world
		target_pos = p_pos
		target_rot_deg = p_rot

	func _world_available() -> bool:
		return (
			is_instance_valid(held)
			and is_instance_valid(world_node)
			and not world_node.is_queued_for_deletion()
			and world_node.is_inside_tree()
		)


class PlaceLooseActorCommand extends Placement:
	var actor: VSPartActor

	func _init(p_held: HeldItemController, p_world: Node3D, p_actor: VSPartActor, p_pos: Vector3, p_rot: Vector3) -> void:
		super(p_held, p_world, p_pos, p_rot)
		actor = p_actor
		if is_instance_valid(actor) and actor.part_data != null:
			label = Loc.t("CMD_PLACE", [actor.part_data.display_name])

	func _can_place() -> bool:
		return (
			_world_available()
			and is_instance_valid(actor)
			and not actor.is_queued_for_deletion()
			and actor.model != null
			and actor.is_loose
			and world_node.is_ancestor_of(actor)
		)

	func execute() -> CompatibilityResult:
		if not _can_place():
			return CompatibilityResult.fail(Loc.t("CMD_PLACE_UNAVAILABLE"))
		_prev_pos = actor.model.world_position
		_prev_rot_deg = actor.model.world_rotation_deg
		held.place_actor_immediate(actor, world_node, target_pos, target_rot_deg)
		return CompatibilityResult.success()

	func undo() -> bool:
		if not _can_place():
			return false
		held.place_actor_immediate(actor, world_node, _prev_pos, _prev_rot_deg)
		return true


class PlaceLooseCableCommand extends Placement:
	var cable_actor: CLCableActor
	var _instance_id: String

	func _init(p_held: HeldItemController, p_world: Node3D, p_cable: CLCableActor, p_pos: Vector3, p_rot: Vector3) -> void:
		super(p_held, p_world, p_pos, p_rot)
		cable_actor = p_cable
		if not is_instance_valid(cable_actor) or not cable_actor.is_inside_tree():
			return
		_instance_id = cable_actor.instance_id
		var origin := cable_actor.global_transform
		if is_instance_valid(held) and held.carried_cable == cable_actor:
			origin = held.cable_origin
		_prev_pos = origin.origin
		_prev_rot_deg = origin.basis.get_euler() * (180.0 / PI)
		if cable_actor.cable_data != null:
			label = Loc.t("CMD_PLACE", [cable_actor.cable_data.display_name])

	func execute() -> CompatibilityResult:
		if not _resolve_coil():
			return CompatibilityResult.fail(Loc.t("CMD_PLACE_UNAVAILABLE"))
		held.place_cable_immediate(cable_actor, world_node, target_pos, target_rot_deg)
		return CompatibilityResult.success()

	func undo() -> bool:
		if not _resolve_coil():
			return false
		held.place_cable_immediate(cable_actor, world_node, _prev_pos, _prev_rot_deg)
		return true

	func _matches(coil: CLCableActor) -> bool:
		return (
			not coil.is_queued_for_deletion()
			and coil.is_loose
			and coil.instance_id == _instance_id
			and world_node.is_ancestor_of(coil)
		)

	# Undoing a connection restores a new coil node with the same physical ID.
	func _resolve_coil() -> bool:
		if not _world_available() or _instance_id.is_empty():
			return false
		if is_instance_valid(cable_actor) and _matches(cable_actor):
			return true
		for node in world_node.get_tree().get_nodes_in_group("cl_cable_actors"):
			if node is CLCableActor and _matches(node):
				cable_actor = node
				return true
		return false
