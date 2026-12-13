class_name HeldItemController
extends RefCounted

signal held_state_changed()

var carried_actor: VSPartActor = null
var cable_origin := Transform3D.IDENTITY
var carried_cable: CLCableActor = null
var moving_actor: VSPartActor = null
var hovered_actor: VSPartActor = null
var hovered_cable: CLCableActor = null
var _lift: Tween
var _rotation: Tween


func stop_hand_motion() -> void:
	if _lift != null and _lift.is_valid(): _lift.kill()
	if _rotation != null and _rotation.is_valid(): _rotation.kill()


func update_hover(next_actor: VSPartActor, next_cable: CLCableActor, emit_sfx: bool = true) -> void:
	var holding := carried_actor != null or carried_cable != null or moving_actor != null
	if hovered_actor != next_actor:
		if hovered_actor != null and is_instance_valid(hovered_actor):
			hovered_actor.set_hovered(false)
		hovered_actor = next_actor
		if hovered_actor != null and not holding:
			hovered_actor.set_hovered(true)
			if emit_sfx:
				GameEvents.sfx_requested.emit(&"hover_tick", hovered_actor.global_position, false, 1.0)
	if hovered_cable != next_cable:
		if hovered_cable != null and is_instance_valid(hovered_cable):
			hovered_cable.set_hovered(false)
		hovered_cable = next_cable
		if hovered_cable != null and not holding:
			hovered_cable.set_hovered(true)
			if emit_sfx:
				GameEvents.sfx_requested.emit(&"hover_tick", hovered_cable.global_position, false, 1.0)


func pick_up_actor(
	actor: VSPartActor,
	hold_point: Marker3D,
	feel: FeelConfig,
	host: Node3D,
	ism: InteractionStateMachine
) -> float:
	if actor == null or not actor.is_loose:
		return 0.0
	stop_hand_motion()
	carried_actor = actor
	var yaw := actor.rotation_degrees.y
	actor.set_hovered(false)
	actor.set_colliders_enabled(false)
	if hold_point != null:
		actor.reparent(hold_point)
	actor.rotation = Vector3.ZERO
	actor.visible = not actor.part_data.is_container
	if host != null and host.is_inside_tree() and actor.visible:
		actor.position = Vector3(0.0, -0.10, 0.08)
		var lift_dur := feel.pickup_lift_duration_s if feel != null else 0.10
		var tw := host.create_tween()
		_lift = tw
		tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(actor, "position", Vector3.ZERO, lift_dur)
	else:
		actor.position = Vector3.ZERO
	ism.transition_to(InteractionStateMachine.State.CARRYING, {"actor": actor})
	GameEvents.part_picked_up.emit(actor.model.part_id, actor.model.instance_id)
	var snd := actor.part_data.sound_profile.pickup_event if actor.part_data.sound_profile != null else &"pickup_medium"
	var sfx_pos := host.global_position if host != null else Vector3.ZERO
	GameEvents.sfx_requested.emit(snd, sfx_pos, false, 1.0)
	held_state_changed.emit()
	return yaw


func place_actor_immediate(actor: VSPartActor, world: Node3D, world_pos: Vector3, rot_deg: Vector3) -> void:
	if actor == null:
		return
	stop_hand_motion()
	if actor.get_parent() != world and world != null:
		actor.reparent(world)
	actor.global_position = world_pos
	actor.rotation_degrees = rot_deg
	actor.visible = true
	actor.is_loose = true
	actor.set_colliders_enabled(true)
	actor.model.world_position = world_pos
	actor.model.world_rotation_deg = rot_deg
	actor.play_place_settle()
	GameEvents.vfx_requested.emit(&"place_dust", world_pos, Vector3.UP)


func pick_up_cable(
	cable: CLCableActor,
	hold_point: Marker3D,
	feel: FeelConfig,
	host: Node3D,
	ism: InteractionStateMachine,
	play_sfx: bool = true
) -> float:
	if cable == null or not cable.is_loose:
		return 0.0
	stop_hand_motion()
	cable_origin = cable.global_transform
	carried_cable = cable
	var yaw := cable.rotation_degrees.y
	cable.set_hovered(false)
	cable.set_collider_enabled(false)
	if hold_point != null:
		cable.reparent(hold_point)
	cable.rotation = Vector3.ZERO
	cable.visible = true
	if host != null and host.is_inside_tree():
		cable.position = Vector3(0.0, -0.08, 0.06)
		var lift_dur := feel.pickup_lift_duration_s if feel != null else 0.10
		var tw := host.create_tween()
		_lift = tw
		tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(cable, "position", Vector3.ZERO, lift_dur)
	else:
		cable.position = Vector3.ZERO
	ism.transition_to(InteractionStateMachine.State.CARRYING, {"cable": cable})
	if play_sfx:
		var sfx_pos := host.global_position if host != null else Vector3.ZERO
		GameEvents.sfx_requested.emit(&"pickup_small", sfx_pos, false, 1.0)
	held_state_changed.emit()
	return yaw


func place_cable_immediate(cable: CLCableActor, world: Node3D, world_pos: Vector3, rot_deg: Vector3) -> void:
	if cable == null:
		return
	stop_hand_motion()
	if cable.get_parent() != world and world != null:
		cable.reparent(world)
	cable.global_position = world_pos
	cable.rotation_degrees = rot_deg
	cable.visible = true
	cable.is_loose = true
	cable.set_collider_enabled(true)
	cable.play_settle_bounce()
	GameEvents.vfx_requested.emit(&"place_dust", world_pos, Vector3.UP)


func start_moving_actor(actor: VSPartActor, ism: InteractionStateMachine) -> float:
	if actor == null:
		return 0.0
	moving_actor = actor
	var yaw := actor.rotation_degrees.y
	actor.visible = false
	actor.set_colliders_enabled(false)
	ism.transition_to(InteractionStateMachine.State.CARRYING, {"moving": actor})
	GameEvents.sfx_requested.emit(&"pickup_heavy", actor.global_position, true, 1.0)
	held_state_changed.emit()
	return yaw


func cancel_moving_actor(ism: InteractionStateMachine) -> void:
	if moving_actor == null:
		return
	moving_actor.visible = true
	moving_actor.set_colliders_enabled(true)
	moving_actor = null
	ism.transition_to(InteractionStateMachine.State.IDLE)
	held_state_changed.emit()


func apply_rotate_tween(step_deg: float, feel: FeelConfig, host: Node) -> void:
	if _rotation != null and _rotation.is_valid(): _rotation.kill()
	var dur := feel.rotate_ease_duration_s if feel != null else 0.08
	if carried_actor != null and is_instance_valid(carried_actor) and host != null:
		var tw := host.create_tween()
		_rotation = tw
		tw.tween_property(carried_actor, "rotation_degrees:y", carried_actor.rotation_degrees.y + step_deg, dur)
	elif carried_cable != null and is_instance_valid(carried_cable) and host != null:
		var tw_c := host.create_tween()
		_rotation = tw_c
		tw_c.tween_property(carried_cable, "rotation_degrees:y", carried_cable.rotation_degrees.y + step_deg, dur)


func is_holding_visible() -> bool:
	return (carried_actor != null and carried_actor.visible) or (carried_cable != null and carried_cable.visible)


func is_carrying_anything() -> bool:
	return carried_actor != null or carried_cable != null or moving_actor != null


func sync_actors_from_models(actor_registry: Dictionary, world_node: Node3D) -> void:
	for act_v in actor_registry.values():
		var act := act_v as VSPartActor
		if act == null or not is_instance_valid(act) or act.model == null:
			continue
		act.sync_panel_visual(false)
		act.sync_power_visual()
		if act.is_loose and act != carried_actor and act != moving_actor:
			act.global_position = act.model.world_position
			act.rotation_degrees = act.model.world_rotation_deg
		for sid_v in act.slots.keys():
			var sid := str(sid_v)
			var expected_child := act.model.get_installed_part(sid)
			var current_child := act.child_actors.get(sid) as VSPartActor
			if expected_child == null and current_child != null:
				act.detach_child_actor(sid, world_node, act.global_position + Vector3(0.4, 0.85, 0.2))
			elif expected_child != null and (current_child == null or current_child.model != expected_child):
				var child_act := actor_registry.get(expected_child.instance_id) as VSPartActor
				if child_act != null:
					if carried_actor == child_act:
						stop_hand_motion()
						carried_actor = null
					act.attach_child_actor(sid, child_act, false)


func clear() -> void:
	stop_hand_motion()
	carried_actor = null
	carried_cable = null
	moving_actor = null
	hovered_actor = null
	hovered_cable = null
