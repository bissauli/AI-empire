class_name BuildSlot
extends Node3D

signal part_attached(slot: BuildSlot, part_instance: ContainerModel)
signal part_detached(slot: BuildSlot, part_instance: ContainerModel)
signal attach_rejected(slot: BuildSlot, part_data: PartData, reason: String)

@export var slot_id: String = ""
@export var display_name: String = ""
@export var accepted_tags: Array[String] = []
@export_range(1, 48, 1) var size_u: int = 1
@export_range(0, 60, 1) var unit_index: int = 0
@export var snap_transform: Transform3D = Transform3D.IDENTITY
@export_range(0.05, 0.80, 0.01) var magnetic_radius_m: float = 0.18
@export var requires_panel_open: bool = true

var container_model: ContainerModel = null
var occupied_instance: ContainerModel = null


func configure_from_def(def: SlotDef, p_container: ContainerModel, feel: FeelConfig = null) -> void:
	container_model = p_container
	if def == null:
		return
	slot_id = def.slot_id
	display_name = def.display_name
	accepted_tags = def.accepted_tags.duplicate()
	size_u = def.size_u
	unit_index = def.unit_index
	requires_panel_open = def.requires_panel_open
	position = def.local_position
	rotation_degrees = def.local_rotation_deg
	snap_transform = Transform3D.IDENTITY
	if feel != null:
		magnetic_radius_m = feel.snap_pull_radius_rack_m if unit_index > 0 else feel.snap_pull_radius_small_m
	if container_model != null:
		occupied_instance = container_model.get_installed_part(slot_id)


func is_occupied() -> bool:
	if container_model != null:
		return container_model.is_slot_occupied(slot_id)
	return occupied_instance != null


func get_snap_global_transform() -> Transform3D:
	if is_inside_tree():
		return global_transform * snap_transform
	return transform * snap_transform


func distance_to_point(world_point: Vector3) -> float:
	return get_snap_global_transform().origin.distance_to(world_point)


func is_within_magnetic_range(world_point: Vector3) -> bool:
	return distance_to_point(world_point) <= magnetic_radius_m


func can_accept(part_data: PartData) -> CompatibilityResult:
	if container_model != null:
		return CompatibilityEngine.can_install_in_slot(container_model, slot_id, part_data)
	if part_data == null:
		return CompatibilityResult.fail("Unknown part data.")
	if occupied_instance != null:
		return CompatibilityResult.fail("%s is already occupied." % _label())
	if accepted_tags.is_empty() or not part_data.has_any_tag(accepted_tags):
		return CompatibilityResult.fail("%s does not fit %s." % [part_data.display_name, _label()])
	if part_data.size_u > size_u:
		return CompatibilityResult.fail("%s is too large for %s." % [part_data.display_name, _label()])
	return CompatibilityResult.success()


func try_attach(part_instance: ContainerModel) -> CompatibilityResult:
	var pd: PartData = part_instance.get_part_data() if part_instance != null else null
	var cid: String = container_model.instance_id if container_model != null else name
	var res: CompatibilityResult
	if container_model != null:
		res = container_model.install_part(slot_id, part_instance)
	else:
		res = can_accept(pd)
		if res.ok:
			occupied_instance = part_instance

	if res.ok:
		occupied_instance = part_instance
		part_attached.emit(self, part_instance)
		if GameEvents != null and pd != null:
			GameEvents.slot_part_attached.emit(cid, slot_id, pd.id)
	else:
		attach_rejected.emit(self, pd, res.reason)
		if GameEvents != null:
			GameEvents.slot_attach_rejected.emit(cid, slot_id, pd.id if pd != null else "", res.reason)
	return res


func try_detach() -> Dictionary:
	var cid: String = container_model.instance_id if container_model != null else name
	if container_model != null:
		var out := container_model.remove_part(slot_id)
		var res := out.get("result") as CompatibilityResult
		var removed := out.get("removed") as ContainerModel
		if res != null and res.ok:
			occupied_instance = null
			part_detached.emit(self, removed)
			if GameEvents != null and removed != null:
				GameEvents.slot_part_detached.emit(cid, slot_id, removed.part_id)
		return out

	if occupied_instance == null:
		return {"result": CompatibilityResult.fail("%s is already empty." % _label()), "removed": null}
	var detached := occupied_instance
	occupied_instance = null
	part_detached.emit(self, detached)
	if GameEvents != null:
		GameEvents.slot_part_detached.emit(cid, slot_id, detached.part_id)
	return {"result": CompatibilityResult.success(), "removed": detached}


func _label() -> String:
	return display_name if not display_name.is_empty() else slot_id
