class_name Hotspot
extends Area3D
## A box the player can aim at. `describe` returns the prompt: "" disables the hotspot and a
## leading "!" means it cannot be used yet, with the reason. `use` acts and returns "" or a reason.

const LAYER := 2

var describe: Callable
var use: Callable
var title: Callable ## Optional: returns the name shown under the crosshair.
var other: Callable ## Optional: what the right button or R does, answering like `use`.
var visual: Callable ## Optional: returns the Node3D to highlight while aimed at.
var hovered := false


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


## Resizes the box, `center` being relative to this node.
func fit(size: Vector3, center: Vector3) -> void:
	var shape := get_child(0) as CollisionShape3D
	(shape.shape as BoxShape3D).size = size
	shape.position = center


## Where to aim: near the top of the box, the part that shows above whatever stands in front.
func target() -> Vector3:
	var shape := get_child(0) as CollisionShape3D
	return shape.to_global(Vector3(0, (shape.shape as BoxShape3D).size.y * 0.4, 0))


## Just above the box, for the guide marker.
func top() -> Vector3:
	var shape := get_child(0) as CollisionShape3D
	return shape.to_global(Vector3(0, (shape.shape as BoxShape3D).size.y * 0.5, 0))


func refresh() -> void:
	collision_layer = LAYER if describe.call() != "" else 0
