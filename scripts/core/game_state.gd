extends Node

## Session balance shared by the cable dispenser and catalog.
var money: float = 180.0:
	set(value):
		if not is_finite(value) or value < 0.0 or value == money:
			return
		money = value
		GameEvents.money_changed.emit(money)


func _ready() -> void:
	Loc.ensure_loaded()
	BuildInput.ensure_default_actions()


func spend_money(amount: float) -> bool:
	if not is_finite(amount) or amount < 0.0 or amount > money:
		return false
	money -= amount
	return true


func add_money(amount: float) -> void:
	if amount > 0.0:
		money += amount
