class_name Rig
extends RefCounted
## The PC, on the open bench or inside a case: which part sits in which slot, and the assembly rules.
## Methods that can fail return "" on success or a plain-language reason.

const SLOTS: Array[String] = ["mobo", "cpu", "cooler", "ram0", "ram1", "ssd", "gpu0", "gpu1", "psu", "fan", "case",
	"fan1", "fan2", "fan3", "fan4", "fan5", "fan6"]
const CASE_FANS: Array[String] = ["fan1", "fan2", "fan3", "fan4", "fan5", "fan6"] ## Mounts that only a case has.
const SLOT_NAMES := {
	"mobo": "motherboard tray", "cpu": "CPU socket", "cooler": "cooler mount", "ram0": "RAM slot A",
	"ram1": "RAM slot B", "ssd": "drive bay", "gpu0": "PCIe slot 1", "gpu1": "PCIe slot 2",
	"psu": "PSU bay", "fan": "fan bracket", "case": "bench",
	"fan1": "front fan mount", "fan2": "front fan mount", "fan3": "front fan mount",
	"fan4": "top fan mount", "fan5": "top fan mount", "fan6": "top fan mount",
}
const ON_BOARD: Array[String] = ["cpu", "ram0", "ram1", "ssd", "gpu0", "gpu1"]

var slots: Dictionary = {}


func _init() -> void:
	for slot in SLOTS:
		slots[slot] = ""


## What to call a slot when `id` goes in it: some drives plug straight into the board.
static func slot_title(slot: String, id: String) -> String:
	return Lang.t("M.2 slot" if PartDB.text(id, "seat") == "m2" else SLOT_NAMES[slot])


static func slot_category(slot: String) -> String:
	return slot.rstrip("0123456789")


func part_in(slot: String) -> String:
	return str(slots.get(slot, ""))


func can_install(slot: String, id: String) -> String:
	if not slots.has(slot) or not PartDB.has(id):
		return Lang.t("Unknown part or slot.")
	if PartDB.category(id) != slot_category(slot):
		return Lang.t("%s does not fit the %s.", [PartDB.display_name(id), Lang.t(SLOT_NAMES[slot])])
	if part_in(slot) != "":
		return Lang.t("The %s is already occupied.", [Lang.t(SLOT_NAMES[slot])])
	if slot in ON_BOARD and part_in("mobo") == "":
		return Lang.t("Install a motherboard first.")
	if slot == "cooler" and part_in("cpu") == "":
		return Lang.t("Install the CPU before its cooler.")
	if slot == "cpu" and PartDB.text(id, "socket") != PartDB.text(part_in("mobo"), "socket"):
		return Lang.t("Wrong socket: this CPU needs %s, the board has %s.", [PartDB.text(id, "socket"), PartDB.text(part_in("mobo"), "socket")])
	if slot == "gpu1" and PartDB.stat(part_in("mobo"), "gpu_slots") < 2.0:
		return Lang.t("This motherboard has a single PCIe slot.")
	if slot == "gpu1" and in_case() and PartDB.stat(id, "thick") > 0.0:
		return Lang.t("The case has no room for a card this thick in the second slot. The open bench does.")
	if slot == "case" and PartDB.stat(part_in("gpu1"), "thick") > 0.0:
		return Lang.t("Your second graphics card is too thick for a case.")
	if slot in CASE_FANS and not in_case():
		return Lang.t("Only a case has more fan mounts.")
	return ""


func can_remove(slot: String) -> String:
	if part_in(slot) == "":
		return Lang.t("Nothing to remove there.")
	if slot == "mobo":
		for other in ON_BOARD:
			if part_in(other) != "":
				return Lang.t("Remove the %s first.", [PartDB.display_name(part_in(other))])
	if slot == "cpu" and part_in("cooler") != "":
		return Lang.t("Remove the cooler first.")
	if slot == "case":
		for other in CASE_FANS:
			if part_in(other) != "":
				return Lang.t("Take the extra fans out of the case first.")
	return ""


func in_case() -> bool:
	return part_in("case") != ""


## How well the air moves over the parts. The open bench is neutral; a case needs fans to beat it.
func airflow() -> float:
	return 0.75 + 0.09 * fans() if in_case() else 1.0


func fans() -> int:
	var count := 1 if part_in("fan") != "" else 0
	for slot in CASE_FANS:
		count += 1 if part_in(slot) != "" else 0
	return count


func total(stat_name: String) -> float:
	var sum := 0.0
	for slot in SLOTS:
		if part_in(slot) != "":
			sum += PartDB.stat(part_in(slot), stat_name)
	return sum


## `load_factor`: how hard the parts are driven, 1.0 being their rated watts.
func missing_for_boot(load_factor: float = 1.0) -> String:
	for slot: String in ["mobo", "cpu", "cooler", "psu", "ssd"]:
		if part_in(slot) == "":
			return Lang.t({"mobo": "No motherboard installed.", "cpu": "No CPU installed.", "cooler": "No CPU cooler installed.",
				"psu": "No power supply installed.", "ssd": "No SSD installed."}[slot])
	if total("ram") <= 0.0:
		return Lang.t("No RAM installed.")
	var draw := total("watts") * load_factor
	var capacity := total("capacity")
	if draw > capacity:
		return Lang.t("PSU overloaded: %d W needed, %d W available.", [int(draw), int(capacity)])
	return ""
