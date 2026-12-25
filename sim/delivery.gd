class_name Delivery
extends RefCounted
## Parts that are paid for and on their way. The courier brings them; they reach the shelf when the player signs.

const SECONDS := 10.0 ## From the order to the courier at the door.
const COURIER := "Hiyori"

var enabled := false ## The game turns it on. Off, a purchase reaches the shelf at once.
var orders: Array[String] = []
var wait := 0.0
var boxed := false ## The game turns it on. Off, a signed order goes straight to the shelf.


## What is bought before the signature comes on the same trip.
func order(id: String) -> void:
	if orders.is_empty():
		wait = SECONDS
	orders.append(id)


func arrived() -> bool:
	return not orders.is_empty() and wait <= 0.0


func expects(category: String) -> bool:
	return orders.any(func(id: String) -> bool: return PartDB.category(id) == category)


func tick(sim: GameSim, delta: float) -> void:
	if wait > 0.0 and not sim.moving.busy(): # On moving day she has the truck.
		wait -= delta
		if wait <= 0.0:
			sim.happened.emit("delivery", {})
			sim.changed.emit()


## Leaves the boxes at the door. Unboxed, or with the assembler to unpack them, the parts go to the shelf.
func sign_for(sim: GameSim) -> String:
	if orders.is_empty():
		return Lang.t("There is nothing to sign for.")
	if not arrived():
		return Lang.t("Your order is on the way.")
	if boxed and not "assembler" in sim.crew.hired:
		sim.loose.deliver(orders)
	else:
		sim.inventory.append_array(orders)
	sim.tasks.note("sign", sim)
	if orders.size() >= 3:
		sim.tasks.note("bulk", sim)
	orders.clear()
	sim.changed.emit()
	return ""
