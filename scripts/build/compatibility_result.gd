class_name CompatibilityResult
extends RefCounted

var ok: bool = false
var reason: String = ""
var blocking_ids: Array[String] = []


static func success() -> CompatibilityResult:
	var r := CompatibilityResult.new()
	r.ok = true
	return r


static func fail(p_reason: String, p_blocking_ids: Array[String] = []) -> CompatibilityResult:
	var r := CompatibilityResult.new()
	r.ok = false
	r.reason = p_reason
	r.blocking_ids = p_blocking_ids
	return r
