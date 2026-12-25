class_name Tasks
extends RefCounted
## A notebook of small jobs that takes the player through every part of the game, each with a prize to collect.
## A task is done by what the player did (`note`) or by how the garage is; done once, it stays done.

const EVERY := 0.5 ## Seconds between looks at the garage.
const PAGES: Array[String] = ["The PC", "Orders and power", "Upkeep", "Your AI", "The girls", "Growing"]
const LIST: Array[Dictionary] = [
	{"id": "boot", "page": 0, "prize": 20, "text": "Build your PC and turn it on", "how": "Take the parts from the shelf, fit them on the bench, plug it in and press the button."},
	{"id": "case", "page": 0, "prize": 20, "text": "Put your PC in a case", "how": "Buy a case at the computer. It keeps two thirds of the dust out."},
	{"id": "swap", "page": 0, "prize": 15, "text": "Take a part out and put it back", "how": "With the PC off, click a part on the bench. Click its slot to fit it again."},
	{"id": "mode", "page": 0, "prize": 15, "text": "Change how hard the PC works", "how": "Computer, Training rig, power and money: Eco, Normal or Turbo."},
	{"id": "sign", "page": 1, "prize": 25, "text": "Buy something online and sign for it", "how": "Order at the computer. Hiyori knocks ten seconds later: go to the door and sign."},
	{"id": "bulk", "page": 1, "prize": 30, "text": "Get three things in one delivery", "how": "What you order before you sign comes in the same van."},
	{"id": "unpack", "page": 1, "prize": 10, "text": "Unpack a delivery", "how": "Open a box, take the part out and put it wherever you like."},
	{"id": "breaker", "page": 1, "prize": 25, "text": "Reset the breaker", "how": "Ask for more watts than the garage gives and it trips. The panel is on the wall."},
	{"id": "door", "page": 1, "prize": 10, "text": "Air the garage", "how": "Open the big door: it cools the room, but it lets dust in."},
	{"id": "fan", "page": 1, "prize": 20, "text": "Set up a box fan", "how": "It is in the shop, under the room's upgrades."},
	{"id": "wipe", "page": 2, "prize": 15, "text": "Blow the dust off the PC", "how": "Use the can of air on the bench. Dust takes up to 60% of the cooling."},
	{"id": "pick", "page": 2, "prize": 15, "text": "Pick up something Blubi dropped", "how": "She leaves things on the floor from time to time. Click them."},
	{"id": "recycle", "page": 2, "prize": 10, "text": "Throw a box away", "how": "Empty it, flatten it, pick it up and take it to the bin by the door."},
	{"id": "service", "page": 2, "prize": 20, "text": "Service the PC", "how": "Turn it off and use the thermal paste on the bench."},
	{"id": "router", "page": 2, "prize": 20, "text": "Bring the internet back", "how": "With users online, the line drops every few minutes. Restart the router."},
	{"id": "create", "page": 3, "prize": 15, "text": "Create an AI", "how": "At the computer, give it a name. It lives in the PC's drive."},
	{"id": "teach", "page": 3, "prize": 20, "text": "Teach it 10 sentences", "how": "Open Memory and write one per line. Change one or two words each time."},
	{"id": "train", "page": 3, "prize": 15, "text": "Train it", "how": "Plug the cable from Memory into the Training rig."},
	{"id": "talk_ai", "page": 3, "prize": 10, "text": "Talk to your AI", "how": "Open Your AI and write it a word it knows."},
	{"id": "publish", "page": 3, "prize": 30, "text": "Publish it", "how": "Plug the cable into the Internet. Its users pay every minute."},
	{"id": "pack", "page": 3, "prize": 20, "text": "Buy a data pack", "how": "In Memory. The cheap one brings junk."},
	{"id": "rent", "page": 3, "prize": 15, "text": "Rent your PC out", "how": "Training rig, power and money. It cannot train meanwhile."},
	{"id": "interview", "page": 4, "prize": 15, "text": "Interview someone", "how": "They write to you when you know their job. Computer, Team, Résumés: read one, invite her and sit down with her."},
	{"id": "hire", "page": 4, "prize": 30, "text": "Sign a contract with someone", "how": "After the questions. If something is not right, ask her to come back another day."},
	{"id": "talk", "page": 4, "prize": 10, "text": "Talk to one of the girls", "how": "Click her. She tells you about her job."},
	{"id": "scold", "page": 4, "prize": 5, "text": "Scold one of the girls", "how": "Look at her and press R. Watch her tail."},
	{"id": "order", "page": 4, "prize": 15, "text": "Give Blubi a job", "how": "Press E: the tablet, cleaning or keeping watch."},
	{"id": "bounty", "page": 5, "prize": 30, "text": "Finish a job for a client", "how": "Computer, Mail. It uses part of the PC for a while; collect the money when it is done."},
	{"id": "rack", "page": 5, "prize": 100, "text": "Buy a server rack", "how": "It is in the shop and has its own power line."},
	{"id": "server", "page": 5, "prize": 200, "text": "Put a server online", "how": "Mount a switch and a server, connect it, slide it in and turn it on."},
	{"id": "review", "page": 3, "prize": 15, "text": "Read what your users write", "how": "Computer, More, Inbox: keep the good sentences and throw out the rubbish."},
	{"id": "first", "page": 5, "prize": 60, "text": "Be first in the ranking", "how": "Computer, More, Ranking. Publish an AI better than every rival's."},
	{"id": "used", "page": 1, "prize": 15, "text": "Buy a used part", "how": "Computer, More, Used parts. Fit it and turn the PC on to see if it works."},
	{"id": "odd", "page": 2, "prize": 5, "text": "Earn money labelling data", "how": "Computer, More, Odd job. Only when money is short."},
	{"id": "shady", "page": 5, "prize": 10, "text": "Take a job you should not", "how": "Computer, Mail. It pays well and costs you your good name."},
	{"id": "vision", "page": 3, "prize": 40, "text": "Teach an AI to see your drawings", "how": "Computer, More, Vision. Draw two things or more, a few times each. It needs 8 GB of RAM."},
	{"id": "maze", "page": 3, "prize": 60, "text": "Teach an AI your maze", "how": "Computer, More, Maze. Build it and let it practise. It needs 16 GB of RAM."},
	{"id": "home", "page": 5, "prize": 150, "text": "Move into a bigger place", "how": "Computer, Homes. Your machines go with you; plug them back in."},
	{"id": "move", "page": 5, "prize": 40, "text": "Help on moving day", "how": "When you move, carry boxes to the truck and put them in their place. Hiyori does the heavy ones."},
	{"id": "warehouse", "page": 5, "prize": 500, "text": "Move into the warehouse", "how": "Computer, Homes. It has room for 16 racks and the power for them."},
	{"id": "fitting", "page": 5, "prize": 100, "text": "Install an air conditioner in the warehouse", "how": "It is in the shop when you live there. Many servers make a lot of heat."},
	{"id": "line", "page": 5, "prize": 60, "text": "Give the cooling a circuit of its own", "how": "At the breaker panel. When the PC trips its breaker, the fans go on. In the warehouse, make that circuit bigger."},
	{"id": "filter", "page": 5, "prize": 30, "text": "Clean the filter of a cooler", "how": "In the warehouse. A dirty filter takes up to 45% of what the machine cools."},
	{"id": "dark", "page": 5, "prize": 200, "text": "Get through a blackout without a server going off", "how": "Batteries keep 8 racks on each for a while, and a generator takes 8 seconds to start."},
	{"id": "racks", "page": 5, "prize": 400, "text": "Have 4 racks in the warehouse", "how": "Buy them one by one. Each brings its own power line."},
	{"id": "goal", "page": 5, "prize": 250, "text": "Publish an AI with a score of 8", "how": "More memory, more sentences that look alike, and patience."},
]

var done: Array[String] = []
var claimed: Array[String] = [] ## Done, and its prize collected.
var _wait := 0.0


static func find(id: String) -> Dictionary:
	for task in LIST:
		if task.id == id:
			return task
	return {}


func note(id: String, sim: GameSim) -> void:
	if id in done or find(id).is_empty():
		return
	done.append(id)
	sim.happened.emit("task", {"id": id})
	sim.changed.emit()


func tick(sim: GameSim, delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = EVERY
	for task in LIST:
		if not task.id in done and _is_so(task.id, sim):
			note(task.id, sim)


## What can be read from the garage, so that older saves get their credit too.
func _is_so(id: String, sim: GameSim) -> bool:
	match id:
		"boot": return sim.powered
		"case": return sim.rig.in_case()
		"breaker": return sim.breaker_resets > 0
		"fan": return sim.box_fans > 0
		"service": return sim.upkeep.serviced > 0
		"router": return sim.upkeep.reconnected > 0
		"create": return not sim.models.is_empty()
		"teach": return sim.models.any(func(item: TextModel) -> bool: return item.sentences.size() >= 10)
		"publish": return not sim.published.is_empty()
		"interview", "hire": return not sim.crew.hired.is_empty()
		"rack": return sim.rack.owned
		"home": return sim.owned_places.size() > 1
		"warehouse": return Places.hall(sim.home)
		"fitting": return sim.fittings.counts.values().any(func(here: Dictionary) -> bool: return int(here.get("wall_ac", 0)) + int(here.get("crac", 0)) > 0)
		"line": return sim.power.levels.values().any(func(here: Dictionary) -> bool: return int(here.get("cooling", 0)) > 0)
		"racks": return Places.hall(sim.home) and sim.rack.live >= 4
		"server": return sim.rack.online() > 0
		"goal": return sim.garage_done
	return false


## Collects the prize. Returns "" or why not.
func claim(id: String, sim: GameSim) -> String:
	if not id in done:
		return Lang.t("That is not done yet.")
	if id in claimed:
		return Lang.t("You already collected that one.")
	claimed.append(id)
	sim.money += float(find(id).prize)
	sim.changed.emit()
	return ""


## Done, with the prize waiting.
func waiting() -> Array[String]:
	return done.filter(func(id: String) -> bool: return not id in claimed)


## The next `count` things to try, in the order of the notebook.
func next(count: int) -> Array[Dictionary]:
	return LIST.filter(func(task: Dictionary) -> bool: return not task.id in done).slice(0, count)


func to_dict() -> Dictionary:
	return {"done": done.duplicate(), "claimed": claimed.duplicate()}


## Older saves have no notebook and start it empty.
func load_dict(data: Dictionary) -> void:
	for entry: Array in [[done, data.get("done", [])], [claimed, data.get("claimed", [])]]:
		entry[0].clear()
		if entry[1] is Array:
			for id: Variant in entry[1]:
				if not find(str(id)).is_empty() and not str(id) in entry[0]:
					entry[0].append(str(id))
	for id in claimed:
		if not id in done:
			done.append(id)
