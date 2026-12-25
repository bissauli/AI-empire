class_name Courier
extends Worker
## Hiyori on moving day: she walks and works like the rest of the crew, and can be asked to hurry.


func spare() -> bool:
	return true


func _describe() -> String:
	var sim := _garage.sim
	if not visible or sim.hands_full() or not sim.moving.stage in ["loading", "unloading"]:
		return ""
	return Lang.t("Ask them to finish now")


func _use() -> String:
	cheer(2.5)
	return _garage.sim.moving.hurry(_garage.sim)


func _scold() -> String:
	return ""
