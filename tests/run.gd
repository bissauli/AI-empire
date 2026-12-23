extends SceneTree
## godot --headless --path . --script res://tests/run.gd


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var total := 0
	for path: String in ["res://tests/test_sim.gd", "res://tests/test_game.gd"]:
		if not FileAccess.file_exists(path):
			continue
		var suite: RefCounted = load(path).new()
		if suite.has_method("run_in_tree"):
			total += await suite.run_in_tree(self)
		else:
			total += suite.run()
	print("TOTAL FAILURES: ", total)
	quit(1 if total > 0 else 0)
