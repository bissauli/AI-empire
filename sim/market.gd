class_name Market
extends RefCounted
## Rival AIs that keep getting better, and what people think of you. Behind the best rival your users leave
## faster; a good name brings more of them and better clients.

const START_REPUTATION := 50.0
const BEHIND := 20.0 ## Points behind the leader that make users leave half again as fast.
const RIVALS: Array[Dictionary] = [ ## [name, first score, points per minute, ceiling]
	{"name": "PolliWog", "score": 1.5, "rate": 0.12, "top": 25.0},
	{"name": "Grandmaster-2", "score": 3.0, "rate": 0.2, "top": 45.0},
	{"name": "Nebula Mini", "score": 5.0, "rate": 0.08, "top": 60.0},
]

var enabled := false ## The game turns it on; the rules tests stay still without it.
var reputation := START_REPUTATION
var minutes := 0.0 ## Time the rivals have had to work, since your first AI went online.


func score(index: int) -> float:
	var rival := RIVALS[index]
	return snappedf(minf(float(rival.score) + float(rival.rate) * minutes, float(rival.top)), 0.1)


func leader() -> float:
	var best := 0.0
	for i in RIVALS.size():
		best = maxf(best, score(i))
	return best


## [{name, score, you}] from best to worst.
func ranking(sim: GameSim) -> Array[Dictionary]:
	var table: Array[Dictionary] = []
	for i in RIVALS.size():
		table.append({"name": str(RIVALS[i].name), "score": score(i), "you": false})
	for item in sim.models:
		if item.published_score > 0.0:
			table.append({"name": item.title, "score": item.published_score, "you": true})
	table.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.score) > float(b.score) or (float(a.score) == float(b.score) and bool(a.you) and not bool(b.you)))
	return table


## How much faster users leave: 1 while you lead, up to 1.5 when far behind.
func leaving(sim: GameSim) -> float:
	if not enabled or sim.published.is_empty():
		return 1.0
	var gap := leader() - Bounties.best_score(sim)
	return 1.0 + 0.5 * clampf(gap / BEHIND, 0.0, 1.0)


## Share of the usual users a new release draws: 0.8 with a bad name, 1.2 with a perfect one.
func pull() -> float:
	return 0.8 + reputation / 250.0


func praise(points: float) -> void:
	reputation = clampf(reputation + points, 0.0, 100.0)


func tick(sim: GameSim, delta: float) -> void:
	if not enabled or sim.published.is_empty():
		return
	minutes += delta / 60.0
	var table := ranking(sim)
	if not table.is_empty() and bool(table[0].you):
		sim.tasks.note("first", sim)


func to_dict() -> Dictionary:
	return {"reputation": reputation, "minutes": minutes}


func load_dict(data: Dictionary) -> void:
	reputation = clampf(float(data.get("reputation", START_REPUTATION)), 0.0, 100.0)
	minutes = maxf(0.0, float(data.get("minutes", 0.0)))
