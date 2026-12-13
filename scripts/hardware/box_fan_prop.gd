class_name BoxFanProp
extends StaticBody3D

var is_on: bool = true
var watts: float = 45.0
var cooling_power: float = 70.0

var _visual: Node3D

func _ready() -> void:
	add_to_group("cooling_props")
	collision_layer = 3
	collision_mask = 1

	_visual = HardwareMeshFactory.build_mesh("prop_box_fan")
	add_child(_visual)

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.46, 0.48, 0.16)
	col.shape = box
	col.position = Vector3(0.0, 0.24, 0.0)
	add_child(col)

func _process(delta: float) -> void:
	if is_on and not GameState.breaker_tripped and _visual != null:
		_spin_fans_recursive(_visual, delta)

func _spin_fans_recursive(node: Node, delta: float) -> void:
	if node is Node3D and node.has_meta("spin_fan"):
		(node as Node3D).rotate_y(delta * 18.0)
	for child in node.get_children():
		_spin_fans_recursive(child, delta)

func toggle() -> void:
	is_on = not is_on
	GameEvents.notification_pushed.emit("Box Fan turned " + ("ON" if is_on else "OFF"), "info")

func interact(_player: Node = null) -> void:
	toggle()

func get_interaction_prompt(_player: Node = null) -> String:
	return "[E] Turn Box Fan " + ("OFF" if is_on else "ON")
