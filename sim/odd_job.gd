class_name OddJob
extends RefCounted
## Work for when the money runs out: say whether each sentence is real or rubbish.

const UNDER := 100.0 ## Money from which nobody gives you this work.
const PAY := 3.0
const FINE := 2.0

var line := ""
var is_junk := false
var right := 0
var wrong := 0


func open_for(sim: GameSim) -> bool:
	return sim.money < UNDER


func next(rng: RandomNumberGenerator) -> void:
	var packs: Array = DataPacks.all().keys()
	var id: String = packs[rng.randi_range(0, packs.size() - 1)]
	line = DataPacks.sentences(id, true, rng)[0]
	is_junk = rng.randf() < 0.5
	if is_junk:
		line = Inbox.junk(line, rng)


## The answer to the sentence on the desk. Returns "" or why not.
func answer(junk: bool, sim: GameSim) -> String:
	if not open_for(sim):
		return Lang.t("You are not that short of money any more.")
	if line == "":
		return Lang.t("That line is gone.")
	if junk == is_junk:
		right += 1
		sim.money += PAY
		sim.tasks.note("odd", sim)
	else:
		wrong += 1
		sim.money = maxf(0.0, sim.money - FINE)
	next(sim._rng)
	return ""
