extends RefCounted
## Shared by the suites that play the real scene: aims the player's ray at a hotspot and
## uses it only if the ray really hits it.

const BENCH := Vector3(0.05, 0.0, -1.6)
const SHELF := Vector3(-2.35, 0.0, -0.9)
const DESK := Vector3(1.9, 0.0, -0.6)

var failures := 0
var tree: SceneTree
var main: Node
var save_path := "user://test_%s.json" % get_script().resource_path.get_file().get_basename()


func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		print("FAIL: ", label)


func _frames(count: int = 2) -> void:
	for _i in count:
		await tree.physics_frame
		await tree.process_frame


func _spawn() -> void:
	main = (load("res://game/main.tscn") as PackedScene).instantiate()
	main.save_path = save_path
	tree.root.add_child(main)
	await _frames(3)
	main.sim.delivery.enabled = false # Parts at once; the courier has her own test.
	main.sim.moving.enabled = false # And so are the moves.


## The game turns the moving day on again in every new game. The courier stays, as in the game.
func _new_game() -> void:
	main._new_game()
	main.sim.moving.enabled = false
	await _frames()


func _clear_saves() -> void:
	for suffix: String in ["", ".tmp", ".bad"]:
		if FileAccess.file_exists(save_path + suffix):
			DirAccess.remove_absolute(save_path + suffix)


## Stands at `from`, looks at the hotspot and uses it, as a click would.
## `centered`: aims at the middle of the box, for stacked ones that cover each other's top.
func _use(spot: Hotspot, from: Vector3, label: String, centered: bool = false) -> void:
	if spot == null:
		check(false, label + " has a hotspot")
		return
	# The boxes are fitted to the held part on the frame after it changes.
	await _frames(2)
	main.player.position = from
	main.player.velocity = Vector3.ZERO
	main.player.look_toward((spot.get_child(0) as Node3D).global_position if centered else spot.target())
	await _frames(2)
	var hit: Hotspot = main.player.aimed()
	var seen: String = hit.describe.call() if hit != null else "nothing"
	check(hit == spot, "%s is reachable (hit: %s)" % [label, seen])
	if hit == spot:
		check(seen != "" and not seen.begins_with("!"), "%s can be used: %s" % [label, seen])
		var reason: String = spot.use.call()
		check(reason == "", "%s: %s" % [label, reason])
	await _frames(1)
