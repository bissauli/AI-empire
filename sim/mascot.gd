class_name Mascot
extends RefCounted
## Blubi, the tiny whale girl who lives in the garage. She is exactly as clever as the best AI the player has
## trained: first a clumsy beginner, in the end a real assistant. Her advice always comes from the state of the game.
## She does one job at a time, and while she has one she is too busy for pranks.

const STAGES: Array[float] = [0.0, 3.0, 8.0, 13.0] ## Best score that takes her to each stage.
const TITLES: Array[String] = ["Beginner", "Apprentice", "Helper", "Genius"]
const PRANK_WAIT: Array[Array] = [[80.0, 130.0], [210.0, 320.0]] ## Seconds between pranks. She stops at stage 3.
const HELP_WAIT := 25.0 ## Seconds she takes to fix something herself, from stage 3.
const LOYALTY: Array[float] = [1.0, 1.0, 0.9, 0.8] ## She answers the users' mail: they leave slower.
const DAYDREAM := 0.15 ## Share of her advice at stage 1 that is only a thought of hers.
const MAX_LITTER := 4
const TASKS: Array[String] = ["follow", "tablet", "clean", "watch"]
const TASK_NAMES := {"follow": "Come with me", "tablet": "Work on the tablet", "clean": "Clean the garage", "watch": "Watch the internet and the power"}
const TASK_STAGE := {"watch": 1} ## The stage a job asks for. The rest are for anyone.
const GIGS: Array[float] = [2.0, 3.0, 5.0, 8.0] ## Dollars per minute of small jobs on her tablet, by stage.
const SWEEP: Array[float] = [0.04, 0.05, 0.07, 0.09] ## Dust removed per minute while she cleans. The cleaner does more.
const PICK_WAIT: Array[float] = [40.0, 30.0, 22.0, 15.0] ## Seconds to pick each thing up while she cleans.
const WATCH_WAIT: Array[float] = [30.0, 22.0, 15.0, 9.0] ## Seconds to bring the line or the power back while she watches.

const LINES := { ## key -> what she says at stage 1, at stage 2, and from stage 3 with numbers
	"build": ["I think this comes next: %s", "%s", "%s"],
	"breaker": ["The lights went out. The switch is in the grey box on the wall.", "The breaker tripped. You can reset it on the wall.", "The breaker tripped at %d W. Use less, then reset it."],
	"circuit": ["Some of the lights went out: %s. The switch is in the grey box on the wall.", "The %s circuit is out. You can reset it at the panel.", "The %s circuit tripped at %d W. Switch something off or make it bigger, then reset it."],
	"offline": ["The router light is red. Could you restart it?", "The internet is down. Restart the router and the users come back.", "The line is down and %d users are not paying. Restart the router."],
	"broke": ["We ran out of money. The PC could work for someone else for a while.", "We are out of money. Rent the PC out until we recover.", "No money: the crew stopped and the PC runs at half speed. Renting it out pays $%.1f/min."],
	"hot": ["It is getting hot in here. Shall we open the garage door?", "The PC is too hot. Open the garage door or cool it down.", "%.0f °C: we only run at %d%% speed. Open the door, wipe the dust or use Eco."],
	"dust": ["The PC is covered in dust. The air duster is next to it.", "There is a lot of dust on the PC. Give it a wipe.", "Dust takes away %d%% of the cooling. Three wipes and it is gone."],
	"wear": ["The PC sounds tired. The thermal paste might help.", "The PC needs a service: turn it off and use the thermal paste.", "Wear costs us %d%% speed. Turn it off and service it."],
	"mess": ["I left some things on the floor. Sorry! Will you help me?", "There are things on the floor, and they make dust. Let's pick them up.", "%d things on the floor are making dust."],
	"first_ai": ["Shall we make your first AI? It is done at the computer.", "Go to the computer and create your AI.", "Create an AI at the computer: the drive has room for %d."],
	"few_data": ["It has very little to read. Write it a few more sentences.", "It needs more sentences. Change one or two words each time.", "It has %d different sentences and needs 5 to score. Change one or two words each time."],
	"no_pattern": ["All the sentences are different, so it cannot learn from them. Make them look alike.", "Your sentences have nothing in common. Repeat a pattern.", "No sentence helps guess another one. Share words and structure between them."],
	"train": ["It has new things to learn. Shall we start the training?", "It has things to learn. Start the training.", "It knows %d%% of its data. Start the training."],
	"training": ["It is studying. I like watching it learn.", "It is learning. Leave it running.", "%d%% learned. Bold is twice as quick, but Careful keeps the users for longer."],
	"publish": ["I think it is ready for people to try. Shall we publish it?", "It is ready. Publish it.", "Publish it: a score of %.1f brings about %d users."],
	"mail": ["Somebody wrote to us! Shall we read it?", "%s is ready. Collect the money in Mail.", "%s is finished: $%d are waiting in Mail."],
	"hire": ["Someone sent us her résumé. Shall we read it?", "%s wants to work here. Read her résumé in Team.", "%s: $%d now and $%d/min. %s"],
	"memory": ["Nothing else fits in its memory. More RAM would help.", "The memory is full. Buy more RAM.", "Memory full: %d of %d sentences. More RAM means more data and a better score."],
	"eco": ["The PC is on, but it is not training. Eco mode spends less.", "Nothing is training. Eco mode is cheaper.", "Nothing is training: Eco would save $%.1f/min and your users will not notice."],
	"upgrade": ["We have enough for a better graphics card. Shall we look at the shop?", "You can afford a better graphics card.", "Best buy right now: %s, %.1f TF for $%d. It fits your power supply."],
	"psu": ["The better cards need more power than we have. The power supply comes first.", "You need a bigger power supply for a better card.", "A better card needs a bigger power supply: we have %d W and use %d W."],
	"save": ["We are doing well. A little more and we can buy something new.", "Keep earning: the next upgrade is close.", "We make $%.1f/min. Saving for the %s: $%d to go."],
	"more_data": ["People get bored if it always says the same. Shall we teach it something new?", "Users leave with time. Teach it something new.", "%d users left. New sentences on the same topic bring more: they must be yours to count in full."],
}
const THOUGHTS: Array[String] = [
	"I like the sound the fans make at night.",
	"If the AI learns from us, we should be nice to it.",
	"I am learning the names of the parts. I already know five.",
	"This garage is much nicer since you turned the PC on.",
	"One day I want to be able to do this by myself.",
]

var stage := 0 ## 0 to 3.
var quiet := false ## She naps: no talking, no pranks, no help.
var task := "follow" ## One of TASKS. It waits for her while she naps.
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
	if quiet or sim.moving.busy():
		return
	if doing("clean"):
		sim.upkeep.dust = maxf(0.0, sim.upkeep.dust - SWEEP[stage] / 60.0 * delta)
	if doing("follow") and stage < PRANK_WAIT.size():
		_next_prank -= delta
		if _next_prank <= 0.0:
			_next_prank = rng.randf_range(PRANK_WAIT[stage][0], PRANK_WAIT[stage][1])
			prank(sim, rng)
		return
	var job := help_target(sim)
	_help = _help + delta if job != "" else 0.0
	if _help >= (PICK_WAIT[stage] if task == "clean" else WATCH_WAIT[stage] if task == "watch" else HELP_WAIT):
		_help = 0.0
		_fix(sim, job)


## Awake and doing `p_task`.
func doing(p_task: String) -> bool:
	return task == p_task and not quiet


func assign(p_task: String) -> String:
	if not p_task in TASKS:
		return Lang.t("Blubi does not know that job.")
	var needs := int(TASK_STAGE.get(p_task, 0))
	if stage < needs:
		return Lang.t("She is not ready for that yet. She needs an AI with a score of %d.", [int(STAGES[needs])])
	task = p_task
	quiet = false
	_help = 0.0
	return ""


## Dollars per minute from her tablet. Its jobs come through the internet, but not from the PC.
func earning(online: bool) -> float:
	return GIGS[stage] if doing("tablet") and online else 0.0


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


## What she is about to fix herself: "mess:<spot>", "router", "breaker" or "". Her job decides what she looks after;
## following the player, she does a bit of everything once she is clever enough.
func help_target(sim: GameSim) -> String:
	if quiet or task == "tablet":
		return ""
	if task == "watch" or (task == "follow" and stage >= 3):
		if not sim.upkeep.online:
			return "router"
		if sim.power.to_reset(sim) != "":
			return "breaker"
	if task == "clean" or (task == "follow" and stage >= 2):
		return "mess:%d" % sim.upkeep.mess[0] if not sim.upkeep.mess.is_empty() else ""
	return ""


func _fix(sim: GameSim, job: String) -> void:
	match job.get_slice(":", 0):
		"mess": sim.upkeep.mess.pop_front()
		"router": sim.upkeep.online = true
		"breaker": sim.power.mend(sim)
	sim.happened.emit("helped", {"job": job})
	sim.changed.emit()


## What to do next, in her words: {"key", "text", "target"}. Targets are those of GameSim.guide().
## `roll` from 0 to 1 decides whether she thinks aloud instead, while she is a beginner.
func advice(sim: GameSim, roll: float = 1.0) -> Dictionary:
	if stage == 0 and roll < DAYDREAM and not sim.models.is_empty():
		return {"key": "thought", "text": Lang.t(THOUGHTS[int(roll / DAYDREAM * THOUGHTS.size()) % THOUGHTS.size()]), "target": ""}
	var idea := _diagnose(sim)
	var line: String = Lang.t(LINES[idea[0]][mini(stage, 2)])
	var holes := line.count("%") - 2 * line.count("%%")
	return {"key": idea[0], "text": line % (idea[1] as Array).slice(0, holes) if holes > 0 else line.replace("%%", "%"), "target": idea[2]}


## The most pressing problem: [key, numbers, target].
func _diagnose(sim: GameSim) -> Array:
	var item := sim.model()
	var up := sim.upkeep
	if sim.tripped:
		return ["breaker", [int(sim.mains())], "breaker"]
	if not sim.power.out.is_empty():
		var id: String = sim.power.out[0]
		return ["circuit", [Lang.t(Power.NAMES[id]), int(sim.power.limit(id, sim))], "breaker"]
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
	for job in sim.bounties.jobs:
		if float(job.left) <= 0.0:
			return ["mail", [Lang.t(Bounties.clients()[job.id].contract), int(job.pay)], "computer"]
	for role in Crew.ORDER:
		if sim.hiring.visitor == "" and sim.hiring.status(role, sim) == "applied" and sim.money >= float(Crew.ROLES[role].fee) * 1.3:
			var who: Dictionary = Crew.ROLES[role]
			return ["hire", [who.name, int(who.fee), int(sim.crew.wage(role)), Lang.t(who.effect)], "computer"]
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
	return {"stage": stage, "quiet": quiet, "task": task}


func load_dict(data: Dictionary) -> void:
	stage = clampi(int(data.get("stage", 0)), 0, STAGES.size() - 1)
	quiet = bool(data.get("quiet", false))
	# Saves from before she had jobs: she follows the player.
	task = str(data.get("task", "follow"))
	if not task in TASKS or stage < int(TASK_STAGE.get(task, 0)):
		task = "follow"
