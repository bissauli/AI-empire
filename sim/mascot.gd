class_name Mascot
extends RefCounted
## Blubi, the tiny whale girl who follows the player around. She is exactly as clever as the best AI the player
## has trained: first a nuisance, in the end a real assistant. Her advice always comes from the state of the game.

const STAGES: Array[float] = [0.0, 3.0, 8.0, 13.0] ## Best score that takes her to each stage.
const TITLES: Array[String] = ["Pest", "Apprentice", "Helper", "Genius"]
const PRANK_WAIT: Array[Array] = [[80.0, 130.0], [210.0, 320.0]] ## Seconds between pranks. She stops at stage 3.
const HELP_WAIT := 25.0 ## Seconds she takes to fix something herself, from stage 3.
const LOYALTY: Array[float] = [1.0, 1.0, 0.9, 0.8] ## She answers the users' mail: they leave slower.
const NONSENSE := 0.34 ## Share of her advice that is pure nonsense at stage 1.
const MAX_LITTER := 4

const LINES := { ## key -> what she says at stage 1, at stage 2, and from stage 3 with numbers
	"build": ["Can I chew on that one? ...Fine: %s", "%s", "%s"],
	"breaker": ["Who turned the lights off? It was not me. Hug the grey box!", "The breaker tripped. Reset it on the wall.", "The breaker tripped at %d W. Use less, then reset it."],
	"offline": ["The box with the lights is sleeping. I licked it. Nothing.", "The internet is down. Restart the router.", "The line is down and %d users are not paying. Restart the router."],
	"broke": ["The piggy bank sounds empty. I shook it a lot.", "We are out of money. Rent the PC out for a while.", "No money: the crew stopped and the PC runs at half speed. Renting it out pays $%.1f/min."],
	"hot": ["It smells like toast! Are we having toast?", "It is too hot in here. Open the garage door or cool the PC.", "%.0f °C: we only run at %d%% speed. Open the door, wipe the dust or use Eco."],
	"dust": ["The PC is growing fur! Can we keep it?", "The PC is full of dust. Wipe it.", "Dust takes away %d%% of the cooling. Three wipes and it is gone."],
	"wear": ["Something goes clonk. I like clonk.", "The PC needs a service: turn it off and use the paste.", "Wear costs us %d%% speed. Turn it off and service it."],
	"mess": ["That was there before I came. I think.", "Sorry about the floor. Pick it up, it makes dust.", "%d things on the floor are making dust."],
	"first_ai": ["Let's make a baby robot! Do we need an egg?", "Go to the computer and create your AI.", "Create an AI at the computer: the drive has room for %d."],
	"few_data": ["Write 'fish' a hundred times. Trust me.", "It needs more sentences. Change one or two words each time.", "It has %d different sentences and needs 5 to score. Change one or two words each time."],
	"no_pattern": ["Every sentence is so special! ...Is that bad?", "Your sentences have nothing in common. Repeat a pattern.", "No sentence helps guess another one. Share words and structure between them."],
	"train": ["Plug the thing into the thing. The other thing.", "It has things to learn. Start the training.", "It knows %d%% of its data. Start the training."],
	"training": ["Is it done? Is it done now? And now?", "It is learning. Leave it running.", "%d%% learned. Bold is twice as quick, but Careful keeps the users for longer."],
	"publish": ["Throw it out of the window! The internet window.", "It is ready. Publish it.", "Publish it: a score of %.1f brings about %d users."],
	"hire": ["Someone nice is at the door. Do they have snacks?", "%s wants to work here. Talk to her.", "%s: $%d now and $%d/min. %s"],
	"memory": ["Its head is full. Can we use my head?", "The memory is full. Buy more RAM.", "Memory full: %d of %d sentences. More RAM means more data and a better score."],
	"eco": ["The meter spins so fast! Wheee!", "Nothing is training. Eco mode is cheaper.", "Nothing is training: Eco would save $%.1f/min and your users will not notice."],
	"upgrade": ["Buy the biggest one! No, the shiniest!", "You can afford a better graphics card.", "Best buy right now: %s, %.1f TF for $%d. It fits your power supply."],
	"psu": ["More power! From where? From the wall, silly.", "You need a bigger power supply for a better card.", "A better card needs a bigger power supply: we have %d W and use %d W."],
	"save": ["If we stop eating we will be rich.", "Keep earning: the next upgrade is close.", "We make $%.1f/min. Saving for the %s: $%d to go."],
	"more_data": ["Teach it to say blub.", "Users leave with time. Teach it something new.", "%d users left. New sentences on the same topic bring more: they must be yours to count in full."],
}
const SILLY: Array[String] = [
	"I pressed a button. I will not say which one.",
	"If we put it in the fridge, is it a cool computer?",
	"I counted the fans. There are many. I stopped at two.",
	"Blub.",
	"I taught the mouse to swim. It does not click any more.",
	"The cable looked like spaghetti. It is not spaghetti.",
]

var stage := 0 ## 0 to 3.
var quiet := false ## She naps: no talking, no pranks, no help.
var _age := 0.0
var _next_prank := 100.0
var _help := 0.0


## She never gets sillier again, even if the AI that taught her is deleted.
func learn(score: float) -> bool:
	var reached := stage
	for i in STAGES.size():
		if score >= STAGES[i]:
			reached = maxi(reached, i)
	var grew := reached > stage
	stage = reached
	return grew


func tick(sim: GameSim, delta: float, rng: RandomNumberGenerator) -> void:
	_age += delta
	if quiet:
		return
	if stage < PRANK_WAIT.size():
		_next_prank -= delta
		if _next_prank <= 0.0:
			_next_prank = rng.randf_range(PRANK_WAIT[stage][0], PRANK_WAIT[stage][1])
			prank(sim, rng)
		return
	var job := help_target(sim)
	_help = _help + delta if job != "" else 0.0
	if _help >= HELP_WAIT:
		_help = 0.0
		_fix(sim, job)


## Something annoying that one click undoes. Never touches the AIs, the parts or the money.
func prank(sim: GameSim, rng: RandomNumberGenerator) -> String:
	var ideas: Array[String] = []
	if sim.upkeep.mess.size() < MAX_LITTER:
		ideas.append_array(["mess", "mess", "mess"])
	if stage == 0 and sim.powered:
		ideas.append("dust")
		if sim.upkeep.online and sim.users() >= 1.0:
			ideas.append("router")
		if sim.mode != "turbo" and sim.fits_mode("turbo"):
			ideas.append("turbo")
	if not sim.door_open:
		ideas.append("door")
	if ideas.is_empty():
		return ""
	var idea := ideas[rng.randi_range(0, ideas.size() - 1)]
	var data := {"idea": idea}
	match idea:
		"mess": data.spot = sim.upkeep.litter(rng)
		"dust": sim.upkeep.dust = minf(1.0, sim.upkeep.dust + 0.12)
		"router": sim.upkeep.online = false
		"turbo": sim.mode = "turbo"
		"door": sim.door_open = true
	sim.happened.emit("prank", data)
	sim.changed.emit()
	return idea


## What she is about to fix herself: "mess:<spot>", "router", "breaker" or "".
func help_target(sim: GameSim) -> String:
	if quiet or stage < 2:
		return ""
	if stage >= 3 and not sim.upkeep.online:
		return "router"
	if stage >= 3 and sim.tripped and sim.circuit_load() <= sim.circuit_limit():
		return "breaker"
	return "mess:%d" % sim.upkeep.mess[0] if not sim.upkeep.mess.is_empty() else ""


func _fix(sim: GameSim, job: String) -> void:
	match job.get_slice(":", 0):
		"mess": sim.upkeep.mess.pop_front()
		"router": sim.upkeep.online = true
		"breaker": sim.tripped = false
	sim.happened.emit("helped", {"job": job})
	sim.changed.emit()


## What to do next, in her words: {"key", "text", "target"}. Targets are those of GameSim.guide().
## `roll` from 0 to 1 decides whether she talks nonsense while she is still a pest.
func advice(sim: GameSim, roll: float = 1.0) -> Dictionary:
	if stage == 0 and roll < NONSENSE and not sim.models.is_empty():
		return {"key": "silly", "text": Lang.t(SILLY[int(roll / NONSENSE * SILLY.size()) % SILLY.size()]), "target": ""}
	var idea := _diagnose(sim)
	var line: String = Lang.t(LINES[idea[0]][mini(stage, 2)])
	var holes := line.count("%") - 2 * line.count("%%")
	return {"key": idea[0], "text": line % (idea[1] as Array).slice(0, holes) if holes > 0 else line.replace("%%", "%"), "target": idea[2]}


## The most pressing problem: [key, numbers, target].
func _diagnose(sim: GameSim) -> Array:
	var item := sim.model()
	var up := sim.upkeep
	if sim.tripped:
		return ["breaker", [int(sim.circuit_limit())], "breaker"]
	if sim.published.is_empty() and (not sim.powered or sim.held != ""):
		var step := sim.guide()
		return ["build", [step.text], step.target]
	if not up.online and sim.users() >= 1.0:
		return ["offline", [int(sim.users())], "router"]
	if sim.broke and not sim.renting:
		return ["broke", [sim.rent_offer()], "computer"]
	if sim.powered and sim.throttle() < 0.95:
		return ["hot", [sim.temperature, int(sim.throttle() * 100)], "door" if not sim.door_open else "dust" if up.dust > 0.3 else "computer"]
	if up.dust > 0.4:
		return ["dust", [int(up.dust * Upkeep.DUST_LOSS * 100)], "dust"]
	if up.wear > 0.4:
		return ["wear", [int(up.wear * Upkeep.WEAR_LOSS * 100)], "service"]
	if up.mess.size() >= 3:
		return ["mess", [up.mess.size()], "mess:%d" % up.mess[0]]
	if not sim.powered:
		var step := sim.guide()
		return ["build", [step.text], step.target]
	if item == null:
		return ["first_ai", [sim.model_slots()], "computer"]
	var rating := sim.rated()
	if int(rating.counted) < Rating.MIN_SENTENCES:
		return ["few_data", [int(rating.counted)], "computer"]
	if float(rating.potential) <= 0.0:
		return ["no_pattern", [], "computer"]
	for role in Crew.ORDER:
		if role in sim.crew.known and not role in sim.crew.hired and sim.money >= float(Crew.ROLES[role].fee) * 1.3:
			var who: Dictionary = Crew.ROLES[role]
			return ["hire", [who.name, int(who.fee), int(who.wage), Lang.t(who.effect)], "crew:" + role]
	if float(rating.learned) < 0.85:
		return ["training" if sim.training else "train", [int(float(rating.learned) * 100)], "computer"]
	if float(rating.score) > item.published_score + 0.5:
		return ["publish", [float(rating.score), int(float(rating.score) * GameSim.USERS_PER_POINT)], "computer"]
	if not sim.training and not sim.renting and sim.mode != "eco":
		var saving := sim.bill() - sim.bill("eco")
		if saving >= 0.5:
			return ["eco", [saving], "computer"]
	var limit := sim.memory_limit()
	if item.sentences.size() >= int(limit.sentences) * 0.95 and sim.compute("ram") < 24.0:
		return ["memory", [item.sentences.size(), int(limit.sentences)], "computer"]
	var pick := best_card(sim)
	if pick.id != "":
		return ["upgrade", [PartDB.display_name(pick.id), PartDB.stat(pick.id, "tf"), int(PartDB.price(pick.id))], "computer"]
	if pick.short_of_power:
		return ["psu", [int(sim.rig.total("capacity")), int(sim.rig_watts())], "computer"]
	if pick.next != "" and sim.net() > 0.0:
		return ["save", [sim.net(), PartDB.display_name(pick.next), int(PartDB.price(pick.next) - sim.money)], ""]
	return ["more_data", [int(sim.users())], "computer"]


## The affordable graphics card with the most speed per dollar that the power supply can feed.
## {"id", "short_of_power", "next": the cheapest better card that is still too expensive}
static func best_card(sim: GameSim) -> Dictionary:
	var result := {"id": "", "short_of_power": false, "next": ""}
	var now := PartDB.stat(sim.rig.part_in("gpu0"), "tf")
	var spare := sim.rig.total("capacity") - sim.rig.total("watts") + PartDB.stat(sim.rig.part_in("gpu0"), "watts")
	var best := 0.0
	for id: String in PartDB.all():
		if PartDB.category(id) != "gpu" or PartDB.stat(id, "tf") < now * 1.4 or id in sim.inventory:
			continue
		if PartDB.price(id) > sim.money:
			if result.next == "" or PartDB.price(id) < PartDB.price(result.next):
				result.next = id
		elif PartDB.stat(id, "watts") > spare:
			result.short_of_power = true
		elif (PartDB.stat(id, "tf") - now) / PartDB.price(id) > best:
			best = (PartDB.stat(id, "tf") - now) / PartDB.price(id)
			result.id = id
	return result


func to_dict() -> Dictionary:
	return {"stage": stage, "quiet": quiet}


func load_dict(data: Dictionary) -> void:
	stage = clampi(int(data.get("stage", 0)), 0, STAGES.size() - 1)
	quiet = bool(data.get("quiet", false))
