class_name Hotspot
extends Area3D
## A box the player can aim at. `describe` returns the prompt ("" disables the hotspot);
## `use` performs the action and returns "" or a reason to show.

const LAYER := 2

var describe: Callable
var use: Callable


static func make(size: Vector3, p_describe: Callable, p_use: Callable) -> Hotspot:
	var spot := Hotspot.new()
	spot.describe = p_describe
	spot.use = p_use
	spot.collision_layer = LAYER
	spot.collision_mask = 0
	spot.monitoring = false
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	spot.add_child(shape)
	return spot


func refresh() -> void:
	collision_layer = LAYER if describe.call() != "" else 0
