class_name CommandHistory
extends RefCounted

signal history_changed(can_undo: bool, can_redo: bool, undo_label: String, redo_label: String)

var max_depth: int = 50
var _undo_stack: Array[BuildCommand] = []
var _redo_stack: Array[BuildCommand] = []


func configure(feel: FeelConfig) -> void:
	if feel != null:
		max_depth = maxi(1, feel.undo_stack_depth)


func execute_command(cmd: BuildCommand) -> CompatibilityResult:
	if cmd == null:
		return CompatibilityResult.fail("No command to execute.")
	var res := cmd.execute()
	if res == null or not res.ok:
		return res if res != null else CompatibilityResult.fail("Command failed.")

	_undo_stack.append(cmd)
	_redo_stack.clear()
	while _undo_stack.size() > max_depth:
		_undo_stack.remove_at(0)
	_emit_changed()
	return res


func undo() -> bool:
	if _undo_stack.is_empty():
		return false
	var cmd: BuildCommand = _undo_stack.pop_back()
	var ok := cmd.undo()
	if ok:
		_redo_stack.append(cmd)
		_emit_changed()
		return true
	_undo_stack.append(cmd)
	return false


func redo() -> bool:
	if _redo_stack.is_empty():
		return false
	var cmd: BuildCommand = _redo_stack.pop_back()
	var res := cmd.execute()
	if res != null and res.ok:
		_undo_stack.append(cmd)
		_emit_changed()
		return true
	_redo_stack.append(cmd)
	return false


func peek_undo() -> BuildCommand:
	return _undo_stack.back() if not _undo_stack.is_empty() else null


func can_undo() -> bool:
	return not _undo_stack.is_empty()


func can_redo() -> bool:
	return not _redo_stack.is_empty()


func get_undo_count() -> int:
	return _undo_stack.size()


func get_redo_count() -> int:
	return _redo_stack.size()


func get_undo_label() -> String:
	return _undo_stack[_undo_stack.size() - 1].label if not _undo_stack.is_empty() else ""


func get_redo_label() -> String:
	return _redo_stack[_redo_stack.size() - 1].label if not _redo_stack.is_empty() else ""


func clear() -> void:
	_undo_stack.clear()
	_redo_stack.clear()
	_emit_changed()


func _emit_changed() -> void:
	var u_ok := can_undo()
	var r_ok := can_redo()
	var u_lbl := get_undo_label()
	var r_lbl := get_redo_label()
	history_changed.emit(u_ok, r_ok, u_lbl, r_lbl)
	if GameEvents != null:
		GameEvents.command_history_changed.emit(u_ok, r_ok, u_lbl, r_lbl)
