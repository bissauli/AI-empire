class_name BuildCommand
extends RefCounted

var label: String = "Build Action"


func execute() -> CompatibilityResult:
	return CompatibilityResult.fail("BuildCommand.execute() not implemented.")


func undo() -> bool:
	return false
