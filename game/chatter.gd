class_name Chatter
extends Node
## Decides who speaks and when. Blubi's advice comes from GameSim.mascot; the lines here only answer events.

const WAIT: Array[float] = [55.0, 65.0, 75.0, 90.0] ## Seconds between Blubi's comments, by stage.
const BUSY := 2.0 ## Times longer while she has a job of her own.
const SAME := 150.0 ## Seconds before she repeats a subject by herself.
const POINT := 14.0 ## Seconds the marker stays on what she pointed at.
const LINES := {
	"prank_mess": ["Oops, I dropped something. Sorry!", "I wanted to tidy up and it went the other way."],
	"prank_dust": ["I shook the rug next to the PC. That was a bad idea."],
	"prank_router": ["I touched the router and the internet went down. Can you restart it?"],
	"prank_turbo": ["I put the PC in Turbo to see what it did. It is very loud!"],
	"prank_door": ["I opened the garage door to get some fresh air."],
	"outage": ["The internet went down. The router is on the desk."],
	"overheated": ["The PC got too hot and turned itself off. Let it cool down first."],
	"broke": ["We are out of money. Renting the PC out would help."],
	"helped": ["I fixed it! Did you see?", "Done. You can keep working."],
	"stage1": ["I understand a lot more now. Your AI is teaching me!"],
	"stage2": ["I can already tell what is about to fail. Count on me."],
	"stage3": ["I have learned so much with you. Leave half of the garage to me."],
	"quiet": ["I am going to bed for a while. Call me if you need me."],
	"awake": ["I am up! What shall we do?"],
	"follow": ["I am coming with you."],
	"tablet": ["I will do some small jobs on the tablet. You will see the money come in."],
	"clean": ["I will take care of the dust and the floor."],
	"watch": ["I will keep an eye on the router and the breaker."],
	"move_start": ["Are we moving? Careful with my bed!"],
	"move_end": ["Our new home! It smells of cardboard and adventure."],
	"hello": ["Hi, I am Blubi! I will help you with the garage. Press E whenever you need me."],
}
## Moving day. Blubi speaks at the start and at the end, and each girl once while there is something to carry.
const MOVING := {
	"loading": "Moving day! I brought the big truck. The heavy things are mine!",
	"ready": "That is everything, all in rows. Get in, I drive!",
	"settled": "All in its place, and not one scratch. Call me when you grow again!",
}
const MOVING_CREW := {
	"engineer": "If a screw falls out of this box, nobody saw it.",
	"electrician": "Everything is unplugged. I checked twice. Go on, lift.",
	"cleaner": "I dusted each box. The truck too!",
	"curator": "I numbered the boxes. In order. Please keep it.",
	"network": "Moving a router by hand. The slowest packet of my life.",
	"cooler": "No hurry. Bend your knees and breathe.",
	"support": "I put a sticker on every box! So they feel at home!",
	"assembler": "The labels are straight. Leave them straight.",
}
const MOVING_WAIT := 9.0 ## Seconds from one girl's line to the next.
const CREW := { ## role -> what she says when her résumé arrives, has fixed something, and when spoken to
	"engineer": {"unlocked": "I heard fans! I am Akane, 22, hardware engineer. My résumé is on your computer, in Team. Mind the stain.",
		"scolded": "I-it was only one screw. I will find it, I promise...",
		"talk": "The PC is %d%% worn. I undo it while it runs.", "ears": "The ears are warm, that is all. Do not ask."},
	"electrician": {"unlocked": "Hikari, 24, licensed electrician. That panel of yours is asking for help. I sent my résumé to your computer: Team.",
		"fixed": "Breaker reset. Watch the load.", "scolded": "Fair. That one is on me. Please do not tell the inspector.",
		"talk": "We draw %d W of %d. I save you $%.1f a minute."},
	"cleaner": {"unlocked": "I am Sora, 19. I saw the dust from the street... I left you my résumé in Team, on the computer. If you want to read it!",
		"fixed": "Picked up. Blubi, this is the third time.", "scolded": "I am sorry! I will mop it twice!",
		"talk": "Dust is at %d%%. I keep it down while you work."},
	"curator": {"unlocked": "Yuki, 23. I read your data. We should talk about your data. My résumé is in Team, without typing errors.",
		"curated": "Removed a repeated one: \"%s\"", "scolded": "...You are right. I will write it down so it does not happen again.",
		"talk": "%d sentences, %d of them count. Change the words, keep the pattern."},
	"network": {"unlocked": "Rin, 21, networks. Your router is from another century. Résumé sent. Team. Port 1.",
		"fixed": "We are back online.", "scolded": "My ears are down, look. I will be faster next time.",
		"talk": "%d users online. They leave slower with me here."},
	"cooler": {"unlocked": "Ameko, 24, cooling technician. I felt the heat from the street, and I have a lot of fur. My résumé is in Team. No hurry.",
		"fixed": "Ten degrees less. Breathe.", "scolded": "Awoo... sorry. I let it get warm, did I not?", "talk": "The room is at %d degrees. From %d the PC slows down."},
	"support": {"unlocked": "Hi! Shapell, 20, user support! Your users keep asking things and nobody answers! My résumé is in Team, it has STICKERS!",
		"scolded": "S-sorry! I put them on hold too long...", "talk": "I am looking after %d users. Happy people pay more."},
	"assembler": {"unlocked": "Shiki, 22. I build computers. You have parts sleeping on that shelf. My résumé is in Team. It is to scale.",
		"fixed": "%s is in.", "scolded": "...I did check that it clicked. I will check it twice.", "talk": "Parts on the shelf: %d. I touch nothing while the PC is on, nor the slots you emptied."},
}

var sim: GameSim
var garage: Garage
var blubi: Blubi
var speech := Speech.new()
var _wait := 6.0
var _greeted := false
var _said := {} ## subject -> when it was last talked about, in seconds of play.
var _clock := 0.0
var _queue: Array[Array] = []
var _speaker := ""
var _banter: Array[String] = [] ## Who still has something to say on moving day.
var _banter_wait := 0.0


func _ready() -> void:
	add_child(speech)


func setup(p_sim: GameSim, p_garage: Garage, p_blubi: Blubi) -> void:
	sim = p_sim
	garage = p_garage
	blubi = p_blubi
	_queue.clear()
	speech.hush()
	_said.clear()
	_clock = 0.0
	_wait = 6.0
	_greeted = sim.powered or not sim.published.is_empty() or not sim.models.is_empty()
	if not sim.happened.is_connected(_on_happened): # Set up again after a move.
		sim.happened.connect(_on_happened)
	blubi.asked.connect(ask)
	garage.crew.talked.connect(_on_talked)
	garage.crew.talked.connect(func(_role: String) -> void: sim.tasks.note("talk", sim))
	garage.crew.scolded.connect(func(role: String) -> void:
		_queue.clear()
		speech.hush()
		_crew(role, "scolded")
		sim.tasks.note("scold", sim))


func update(delta: float, playing: bool, at_computer: bool) -> void:
	speech.set_strip(at_computer)
	blubi.talking = _speaker == "Blubi" and speech.speaking()
	for role: String in garage.crew.workers:
		if _speaker == Crew.ROLES[role].name and speech.speaking():
			(garage.crew.workers[role] as Worker).speaking = 0.15
	if not playing:
		return
	_clock += delta
	if not _queue.is_empty() and not speech.speaking() and (speech._left < 1.2):
		var next: Array = _queue.pop_front()
		_speaker = next[0]
		speech.say(next[0], next[1], next[2])
	if garage.crew.holding:
		return # Nobody interrupts an interview.
	if sim.moving.stage in ["loading", "unloading"] and not _banter.is_empty():
		_banter_wait -= delta
		if _banter_wait <= 0.0 and not speech.busy():
			_banter_wait = MOVING_WAIT
			var role: String = _banter.pop_front()
			if role in sim.crew.hired:
				_add(Crew.ROLES[role].name, Lang.t(MOVING_CREW[role]))
	_wait -= delta
	if _wait > 0.0 or sim.moving.busy() or sim.mascot.quiet or speech.busy():
		return
	_wait = WAIT[sim.mascot.stage] * randf_range(0.8, 1.2) * (1.0 if sim.mascot.doing("follow") else BUSY)
	if not _greeted:
		_greeted = true
		_blubi("hello")
		blubi.feel("star", 5.0)
		_wait = 14.0
		return
	var idea := sim.mascot.advice(sim, randf())
	if _clock - float(_said.get(idea.key, -SAME)) < SAME:
		return
	_tell(idea)


## The player asked her: she answers at once and points at it, if she is clever enough to know where it is.
func ask() -> void:
	if sim.mascot.quiet:
		sim.set_quiet(false)
		return
	_queue.clear()
	speech.hush()
	var idea := sim.mascot.advice(sim, randf())
	_tell(idea)
	_wait = WAIT[sim.mascot.stage]


func _tell(idea: Dictionary) -> void:
	_said[idea.key] = _clock
	_add("Blubi", idea.text)
	blubi.feel("star" if idea.key == "thought" else "wow" if idea.key in ["breaker", "offline", "broke", "hot"] else "idle", 3.0)
	if sim.mascot.stage >= 1 and idea.target != "":
		garage.hint(idea.target, POINT)


## She goes to bed, gets up or changes jobs.
func orders_changed(woke: bool) -> void:
	_queue.clear()
	speech.hush()
	_blubi("quiet" if sim.mascot.quiet else "awake" if woke and sim.mascot.task == "follow" else sim.mascot.task)
	if not sim.mascot.quiet:
		blubi.feel("star", 1.8)


func _blubi(key: String) -> void:
	var lines: Array = LINES[key]
	# With two lines, the first is from before she knew better.
	var index := 0 if sim.mascot.stage == 0 or lines.size() == 1 else 1
	if key.begins_with("prank"):
		index = randi() % lines.size()
	_add("Blubi", Lang.t(lines[index]),
		"sad" if key.begins_with("prank") or key in ["outage", "overheated", "broke"] else "happy" if key.begins_with("stage") or key in ["hello", "helped", "awake"] else "calm")


func _crew(role: String, key: String, args: Array = []) -> void:
	_add(Crew.ROLES[role].name, Lang.t(CREW[role][key], args),
		"sad" if key == "scolded" else "happy" if key in ["hired", "fixed", "unlocked", "ears"] else "calm")


## One of the lines of her résumé, or what she answers in the interview.
func say(role: String, text: String, mood: String = "calm") -> void:
	_queue.clear()
	speech.hush()
	_add(Crew.ROLES[role].name, text, mood)


func _resume(role: String, key: String, mood: String) -> void:
	say(role, Lang.t(Hiring.resume(role)[key]), mood)


func _add(who: String, text: String, mood: String = "calm") -> void:
	if _queue.size() < 3:
		_queue.append([who, text, mood])


func _on_happened(kind: String, data: Dictionary) -> void:
	match kind:
		"moving", "settled": _moving(str(data.get("stage", kind)))
		"courier": _add("Hiyori", data.line, "happy")
		"unlocked":
			_crew(data.role, "unlocked")
			garage.hint("computer", POINT)
		"back": _resume(data.role, "back", "happy")
		"goodbye": _resume(data.role, data.how, "sad" if data.how == "no" else "happy")
		"hired": _resume(data.role, "sign", "happy")
		"fixed":
			var job := str(data.get("job", ""))
			# Those lines are about the fan and the breaker, not about filters and plugs.
			var fits: bool = job == "fan" if data.role == "cooler" else not job.begins_with("plug:")
			if fits and CREW[data.role].has("fixed"):
				_crew(data.role, "fixed", [PartDB.display_name(data.part)] if data.has("part") else [])
		"curated":
			if _clock - float(_said.get("curated", -60.0)) > 60.0:
				_said["curated"] = _clock
				_crew("curator", "curated", [data.line])
		"prank":
			_blubi("prank_" + data.idea)
			blubi.feel("sad", 3.5)
			blubi.go(_place("mess:%d" % data.spot if data.idea == "mess" else {"dust": "bench", "turbo": "bench"}.get(data.idea, data.idea)))
		"helped":
			# Picking things up is her job when she cleans: she does not announce each one.
			if sim.mascot.task != "clean" or _clock - float(_said.get("helped", -SAME)) >= SAME:
				_said["helped"] = _clock
				_blubi("helped")
				blubi.feel("star", 3.5)
			blubi.go(_place(data.job))
		"stage":
			_queue.clear()
			_blubi("stage%d" % data.stage)
			blubi.feel("star", 6.0)
			blubi.refresh()
		"outage", "overheated", "broke":
			if not sim.mascot.quiet:
				_blubi(kind)
				blubi.feel("wow", 3.0)


func _moving(what: String) -> void:
	if not sim.moving.enabled:
		return
	if MOVING.has(what):
		_add("Hiyori", Lang.t(MOVING[what]), "happy")
	match what:
		"loading":
			if not sim.mascot.quiet:
				_blubi("move_start")
			_banter.assign(sim.crew.hired.filter(func(role: String) -> bool: return sim.crew.working(role, sim)))
			_banter.shuffle()
			_banter_wait = MOVING_WAIT
		"settled":
			if not sim.mascot.quiet:
				_blubi("move_end")
				blubi.feel("star", 5.0)


## Where she hovers to touch something.
func _place(target: String) -> Vector3:
	match target.get_slice(":", 0):
		"mess": return Garage.MESS_AT[int(target.get_slice(":", 1))] + Vector3(0, 0.25, 0)
		"router": return Garage.ROUTER_AT + Vector3(-0.3, 0.15, 0)
		"door": return Vector3(1.75, 1.2, 2.6)
		"breaker": return Vector3(1.75, 1.2, -2.5)
	return Vector3(0.1, Garage.BENCH_TOP + 0.45, -1.95)


func _on_talked(role: String) -> void:
	_queue.clear()
	speech.hush()
	if role == "engineer" and randf() < 0.2:
		_crew(role, "ears")
	else:
		_crew(role, "talk", _numbers(role))


func _numbers(role: String) -> Array:
	match role:
		"engineer": return [int(sim.upkeep.wear * 100.0)]
		"electrician": return [int(sim.circuit_load()), int(sim.circuit_limit()), sim.bill() / sim.crew.gain("electrician", Crew.BILL, sim) - sim.bill() if sim.crew.working(role, sim) else 0.0]
		"cleaner": return [int(sim.upkeep.dust * 100.0)]
		"curator": return [sim.model().sentences.size(), int(sim.rated().counted)] if sim.model() != null else [0, 0]
		"cooler": return [int(sim.temperature), int(GameSim.THROTTLE_AT)]
		"assembler": return [sim.inventory.size()]
	return [int(sim.users())]
