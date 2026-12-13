class_name DeliveryBox
extends RigidBody3D

@export var part_id: String = ""

func _ready() -> void:
	add_to_group("delivery_boxes")
	collision_layer = 2
	collision_mask = 3
	mass = 2.0

	var spec: Dictionary = PartCatalog.get_part(part_id)
	var part_name: String = str(spec.get("name", part_id))
	var visual: Node3D = HardwareMeshFactory.build_delivery_box(part_name)
	add_child(visual)

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.28, 0.22, 0.28)
	col.shape = box
	add_child(col)

func get_interaction_prompt(_player: Node = null) -> String:
	return "[E] Unbox " + str(PartCatalog.get_part(part_id).get("name", part_id))

func unbox() -> HardwareItem:
	var item := HardwareItem.new()
	item.part_id = part_id
	item.global_position = global_position + Vector3(0.0, 0.14, 0.0)

	var parent_node := get_parent()
	if parent_node != null:
		parent_node.add_child(item)
		item.apply_central_impulse(Vector3(0.0, 2.2, 0.0))

	queue_free()
	return item
