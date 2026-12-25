extends SceneTree
## godot --headless --path . --script res://tests/run.gd [-- suite ...]
## Suites share nothing, so run.ps1 starts one process for each.

const SUITES: Array[String] = ["sim", "parts", "game", "rack", "controls", "crew", "hall", "move", "panel"]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var names := OS.get_cmdline_user_args()
	var total := 0
	for asked in names:
		if not asked in SUITES:
			print("Unknown suite: ", asked)
			total += 1
	for suite_name: String in SUITES:
		if not names.is_empty() and not suite_name in names:
			continue
		var suite: RefCounted = load("res://tests/test_%s.gd" % suite_name).new()
		var failures: int = await suite.run_in_tree(self) if suite.has_method("run_in_tree") else suite.run()
		print("SUITE %s FAILURES: %d" % [suite_name, failures])
		total += failures
	print("TOTAL FAILURES: ", total)
	quit(1 if total > 0 else 0)
