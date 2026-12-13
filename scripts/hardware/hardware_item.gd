class_name HardwareItem
extends RigidBody3D

@export var part_id: String = ""
@export var start_frozen_on_table: bool = false

var spec: Dictionary = {}
var is_installed: bool = false
var is_hovered: bool = false
var visual_root: Node3D

var _collision_shape: CollisionShape3D
var _hover_overlay: StandardMaterial3D
var _hover_label: Label3D
var _pickup_notified: bool = false

signal picked_up_from_pad(item: HardwareItem)

func _ready() -> void:
	add_to_group("hardware_items")
	collision_layer = 2
	collision_mask = 3
	mass = 1.5
	if start_frozen_on_table:
		freeze = true

	spec = PartCatalog.get_part(part_id)
	visual_root = HardwareMeshFactory.build_mesh(part_id)
	add_child(visual_root)

	_hover_overlay = StandardMaterial3D.new()
	_hover_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_hover_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hover_overlay.albedo_color = Color(0.35, 0.90, 1.0, 0.24)
	_hover_overlay.emission_enabled = true
	_hover_overlay.emission = Color(0.25, 0.85, 1.0)
	_hover_overlay.emission_energy_multiplier = 1.1

	_collision_shape = CollisionShape3D.new()
	var box := BoxShape3D.new()
	var slot_type: int = int(spec.get("slot_type", PartCatalog.SlotType.UPGRADE))
	match slot_type:
		PartCatalog.SlotType.CASE:
			box.size = Vector3(0.26, 0.50, 0.48)
			_collision_shape.position = Vector3(0.0, 0.25, 0.0)
		PartCatalog.SlotType.MOTHERBOARD:
			box.size = Vector3(0.14, 0.28, 0.26)
		PartCatalog.SlotType.CPU:
			box.size = Vector3(0.13, 0.11, 0.13)
		PartCatalog.SlotType.CPU_COOLER:
			box.size = Vector3(0.14, 0.12, 0.14)
		PartCatalog.SlotType.RAM:
			box.size = Vector3(0.12, 0.10, 0.16)
		PartCatalog.SlotType.STORAGE:
			box.size = Vector3(0.13, 0.10, 0.14)
		PartCatalog.SlotType.GPU:
			var tier: int = clampi(int(spec.get("tier", 1)), 1, 3)
			box.size = Vector3(0.15, 0.11, 0.18 + float(tier - 1) * 0.055)
		PartCatalog.SlotType.PSU:
			box.size = Vector3(0.17, 0.11, 0.16)
		PartCatalog.SlotType.CASE_FAN:
			box.size = Vector3(0.14, 0.10, 0.14)
		PartCatalog.SlotType.CABLE:
			box.size = Vector3(0.20, 0.10, 0.20)
		PartCatalog.SlotType.COOLING_PROP:
			box.size = Vector3(0.48, 0.50, 0.18)
			_collision_shape.position = Vector3(0.0, 0.25, 0.0)
		_:
			box.size = Vector3(0.18, 0.14, 0.18)

	_collision_shape.shape = box
	add_child(_collision_shape)

	_hover_label = Label3D.new()
	_hover_label.text = str(spec.get("name", part_id))
	_hover_label.position = Vector3(0.0, box.size.y * 0.5 + 0.09, 0.0)
	_hover_label.font_size = 28
	_hover_label.pixel_size = 0.0022
	_hover_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_hover_label.modulate = Color(0.35, 0.95, 1.0)
	_hover_label.outline_size = 6
	_hover_label.visible = false
	add_child(_hover_label)

func get_interaction_prompt(_player: Node = null) -> String:
	return "[E] Pick up " + str(spec.get("name", part_id))

func set_hovered(hovered: bool) -> void:
	if is_hovered == hovered:
		return
	is_hovered = hovered
	if _hover_label != null:
		_hover_label.visible = hovered
	if visual_root != null:
		_apply_overlay_recursive(visual_root, _hover_overlay if hovered else null)

func _apply_overlay_recursive(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_overlay = mat
	for child in node.get_children():
		_apply_overlay_recursive(child, mat)

func set_held(held: bool) -> void:
	set_hovered(false)
	freeze = held
	if held:
		if not _pickup_notified:
			_pickup_notified = true
			picked_up_from_pad.emit(self)
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO
		collision_layer = 0
		collision_mask = 0
		if _collision_shape != null:
			_collision_shape.disabled = true
	else:
		collision_layer = 2
		collision_mask = 3
		if _collision_shape != null:
			_collision_shape.disabled = false
