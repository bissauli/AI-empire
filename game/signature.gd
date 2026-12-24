class_name Signature
extends RefCounted
## How each one signs her contract. Drawn by hand, stroke by stroke, in the order she would write it.
## Units are the height of a small letter, from the line upwards; "scale" turns them into pixels.

const WIDTH := 220.0

## Small letters: [how far to the next one, strokes]. A stroke goes smoothly through its points; one that starts with
## Vector2.INF goes straight from one to the next.
const LETTERS := {
	"s": [0.95, [[Vector2(0.75, 0.85), Vector2(0.4, 1), Vector2(0.1, 0.8), Vector2(0.4, 0.52), Vector2(0.75, 0.25), Vector2(0.4, 0), Vector2(0.02, 0.15)]]],
	"o": [1.05, [[Vector2(0.45, 1), Vector2(0.08, 0.75), Vector2(0.08, 0.25), Vector2(0.45, 0), Vector2(0.82, 0.25), Vector2(0.82, 0.75), Vector2(0.45, 1), Vector2(0.3, 0.93)]]],
	"r": [0.8, [[Vector2(0.1, 1), Vector2(0.1, 0.5), Vector2(0.1, 0)], [Vector2(0.1, 0.6), Vector2(0.3, 0.92), Vector2(0.62, 0.95)]]],
	"a": [1.1, [[Vector2(0.75, 0.85), Vector2(0.4, 1), Vector2(0.05, 0.6), Vector2(0.12, 0.12), Vector2(0.45, 0), Vector2(0.75, 0.4)], [Vector2(0.78, 1), Vector2(0.76, 0.4), Vector2(0.85, 0.02), Vector2(1, 0.1)]]],
	"h": [1.0, [[Vector2(0.1, 1.9), Vector2(0.1, 1), Vector2(0.1, 0)], [Vector2(0.1, 0.6), Vector2(0.4, 1), Vector2(0.7, 0.75), Vector2(0.72, 0)]]],
	"p": [1.05, [[Vector2(0.1, 1), Vector2(0.1, 0), Vector2(0.1, -0.8)], [Vector2(0.1, 0.7), Vector2(0.45, 1), Vector2(0.85, 0.65), Vector2(0.72, 0.12), Vector2(0.4, 0), Vector2(0.1, 0.25)]]],
	"e": [1.0, [[Vector2(0.08, 0.52), Vector2(0.5, 0.55), Vector2(0.8, 0.65), Vector2(0.6, 0.98), Vector2(0.25, 0.92), Vector2(0.05, 0.5), Vector2(0.25, 0.05), Vector2(0.6, 0), Vector2(0.88, 0.2)]]],
	"l": [0.6, [[Vector2(0.15, 1.9), Vector2(0.15, 0.8), Vector2(0.2, 0.1), Vector2(0.45, 0), Vector2(0.52, 0.1)]]],
	"i": [0.55, [[Vector2(0.12, 1), Vector2(0.1, 0.4), Vector2(0.18, 0.02), Vector2(0.36, 0.06)]]],
	"n": [1.0, [[Vector2(0.1, 1), Vector2(0.1, 0.5), Vector2(0.1, 0)], [Vector2(0.1, 0.6), Vector2(0.4, 1), Vector2(0.72, 0.75), Vector2(0.74, 0)]]],
	"m": [1.55, [[Vector2(0.1, 1), Vector2(0.1, 0.5), Vector2(0.1, 0)], [Vector2(0.1, 0.6), Vector2(0.38, 1), Vector2(0.66, 0.75), Vector2(0.68, 0)], [Vector2(0.68, 0.6), Vector2(0.96, 1), Vector2(1.24, 0.75), Vector2(1.28, 0)]]],
	"k": [0.95, [[Vector2(0.1, 1.9), Vector2(0.12, 1), Vector2(0.1, 0)], [Vector2.INF, Vector2(0.72, 1), Vector2(0.14, 0.42), Vector2(0.8, 0)]]],
	"A": [1.35, [[Vector2(0, 0), Vector2(0.35, 1.1), Vector2(0.65, 1.95), Vector2(0.9, 1.1), Vector2(1.2, 0)], [Vector2(0.18, 0.62), Vector2(0.6, 0.72), Vector2(1.1, 0.62)]]],
	"S": [1.35, [[Vector2(1.1, 1.65), Vector2(0.6, 1.95), Vector2(0.12, 1.55), Vector2(0.55, 1.02), Vector2(1.12, 0.5), Vector2(0.6, 0), Vector2(0.02, 0.3)]]],
}
## Letters made of straight bars at right angles, for Shiki and, thicker, for Hikari's warnings.
const BLOCKS := {
	"S": [[Vector2(1, 2), Vector2(0, 2), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]],
	"H": [[Vector2(0, 2), Vector2(0, 0)], [Vector2(1, 2), Vector2(1, 0)], [Vector2(0, 1), Vector2(1, 1)]],
	"I": [[Vector2(0.5, 2), Vector2(0.5, 0)], [Vector2(0.1, 2), Vector2(0.9, 2)], [Vector2(0.1, 0), Vector2(0.9, 0)]],
	"K": [[Vector2(0, 2), Vector2(0, 0)], [Vector2(1, 2), Vector2(0, 1), Vector2(1, 0)]],
	"A": [[Vector2(0, 0), Vector2(0, 2), Vector2(1, 2), Vector2(1, 0)], [Vector2(0, 1), Vector2(1, 1)]],
	"R": [[Vector2(0, 0), Vector2(0, 2), Vector2(1, 2), Vector2(1, 1), Vector2(0, 1)], [Vector2(0.4, 1), Vector2(1, 0)]],
}

static var _made := {} ## role -> {strokes, ink, wide, long}


## Draws the part of the signature that is written at `t`, from 0 to 1. The line starts at `at`.
static func draw(on: CanvasItem, role: String, at: Vector2, t: float) -> void:
	var made := of(role)
	var left: float = float(made.long) * clampf(t, 0.0, 1.0)
	for entry: Array in made.strokes:
		var stroke: PackedVector2Array = entry[0]
		var wide: float = entry[1]
		if left <= 0.0:
			return
		on.draw_circle(at + stroke[0], wide * 0.5, made.ink)
		for i in stroke.size() - 1:
			var step := stroke[i + 1] - stroke[i]
			var long := step.length()
			var end := stroke[i] + step * minf(1.0, left / maxf(long, 0.001))
			# A fine nib: thick going down, thin going up or sideways.
			var thick := wide * (lerpf(0.42, 1.35, clampf(step.y / maxf(long, 0.001), 0.0, 1.0)) if role == "curator" else 1.0)
			on.draw_line(at + stroke[i], at + end, made.ink, thick, true)
			on.draw_circle(at + end, thick * 0.5, made.ink)
			left -= long
			if left <= 0.0:
				return
	for spot: Array in made.spots:
		on.draw_circle(at + spot[0], spot[1], spot[2])
	for shape: PackedVector2Array in made.fills:
		on.draw_colored_polygon(Transform2D(0.0, at) * shape, Color(made.ink, 0.35))


static func of(role: String) -> Dictionary:
	if not _made.has(role):
		var made := {"strokes": [], "spots": [], "fills": [], "ink": Paper.PEN, "long": 0.0}
		_write(role, made)
		for entry: Array in made.strokes:
			for i in (entry[0] as PackedVector2Array).size() - 1:
				made.long += entry[0][i].distance_to(entry[0][i + 1])
		_made[role] = made
	return _made[role]


static func _write(role: String, made: Dictionary) -> void:
	match role:
		"engineer": # In a hurry: an A that does not close, a scrawl that crosses itself, blots and a greasy finger.
			made.ink = Color("2a2320")
			_add(made, [Vector2(6, 4), Vector2(18, -34), Vector2(34, -78), Vector2(44, -30), Vector2(58, 9)], 4.6)
			_add(made, [Vector2(2, -20), Vector2(40, -31), Vector2(80, -22)], 4.0)
			var rng := RandomNumberGenerator.new()
			rng.seed = 26
			var scrawl: Array[Vector2] = [Vector2(64, -30)]
			for i in 15:
				scrawl.append(Vector2(70 + i * 7.6 + rng.randf_range(-9, 9), (-46 if i % 2 == 0 else 2) + rng.randf_range(-20, 16)))
			_add(made, scrawl, 3.6)
			_add(made, [Vector2(188, -14), Vector2(96, 8), Vector2(20, -2), Vector2(110, -4), Vector2(208, 12), Vector2(120, 14)], 3.8)
			made.spots = [[Vector2(196, -48), 5.5, made.ink], [Vector2(205, -41), 2.4, made.ink], [Vector2(189, -58), 1.8, made.ink], [Vector2(58, 12), 4.2, made.ink]]
			for i in 5: # The finger that was not dry.
				made.spots.append([Vector2(168 + i * 5, -64 + i * 2.5), 10.0 - absf(i - 2) * 1.5, Color(0.12, 0.10, 0.09, 0.11)])
		"electrician": # Capitals, leaning forward, with a bolt under them.
			made.ink = Color("a8540c")
			_blocks(made, "HIKARI", Vector2(8, -22), Vector2(19, 21), 33.0, 4.6, 0.16)
			_add(made, [Vector2.INF, Vector2(4, -6), Vector2(108, -13), Vector2(96, 1), Vector2(196, -9)], 4.0)
			_add(made, [Vector2.INF, Vector2(186, -18), Vector2(197, -9), Vector2(183, -2)], 4.0)
		"cleaner": # Small, round and all to one side, so as not to be in the way. The flower is bigger than the name.
			made.ink = Color("3f7fa6")
			_letters(made, "sora", Vector2(38, -8), 19.0, 2.4, 0.0)
			var petals: Array[Vector2] = []
			for i in 61:
				petals.append(Vector2(154, -34) + Vector2.from_angle(TAU * i / 60.0 - PI * 0.5) * (12.5 + 7.5 * absf(sin(i * PI / 24.0))))
			_add(made, petals, 2.2)
			_add(made, _ring(Vector2(154, -34), 5.0), 2.2)
			_add(made, [Vector2(153, -14), Vector2(149, -4), Vector2(154, 6)], 2.2)
			_add(made, [Vector2(151, -3), Vector2(163, -11), Vector2(168, -7), Vector2(152, -1)], 2.0)
		"curator": # One line from the first letter to the last, with its loops and a long flourish back under the name.
			made.ink = Color("2c2350")
			var pen: Array[Vector2] = []
			for p: Vector2 in [Vector2(0, 1.5), Vector2(0.22, 1.95), Vector2(0.5, 1.35), Vector2(0.72, 0.92), Vector2(1.0, 1.2), Vector2(1.22, 1.95), Vector2(1.12, 1), Vector2(0.92, -0.2), Vector2(0.5, -1.05), Vector2(0.12, -0.85), Vector2(0.55, -0.15), Vector2(1.2, 0.4),
					Vector2(1.5, 1), Vector2(1.44, 0.3), Vector2(1.68, 0), Vector2(2.0, 0.4), Vector2(2.1, 1), Vector2(2.05, 0.3), Vector2(2.25, 0), Vector2(2.55, 0.45),
					Vector2(2.95, 1.5), Vector2(3.0, 2.05), Vector2(2.8, 1.95), Vector2(2.7, 1), Vector2(2.66, 0.02), Vector2(2.78, 0.6), Vector2(3.12, 1), Vector2(3.26, 0.75), Vector2(2.95, 0.5), Vector2(3.18, 0.2), Vector2(3.45, 0), Vector2(3.7, 0.4),
					Vector2(3.86, 1), Vector2(3.8, 0.3), Vector2(4.0, 0), Vector2(4.5, 0.35), Vector2(5.2, 1.15), Vector2(5.6, 1.1), Vector2(5.3, 0.3), Vector2(4.2, -0.42), Vector2(2.6, -0.62), Vector2(1.5, -0.45), Vector2(1.9, -0.3), Vector2(3.6, -0.5), Vector2(6.0, -0.2)]:
				pen.append(Vector2(6 + (p.x + p.y * 0.22) * 31.0, -14 - p.y * 29.0))
			_add(made, pen, 2.9)
			_add(made, [Vector2(142, -53), Vector2(144, -56)], 3.2)
		"network": # The dot of the i is a signal, and she ends with a cursor.
			made.ink = Color("0d6f6a")
			_letters(made, "rin", Vector2(36, -6), 33.0, 3.2, 0.0)
			for i in 3:
				var wave: Array[Vector2] = []
				for k in 9:
					wave.append(Vector2(67, -45) + Vector2.from_angle(lerpf(-PI * 0.78, -PI * 0.22, k / 8.0)) * (7.0 + i * 8.0))
				_add(made, wave, 2.8)
			_add(made, [Vector2.INF, Vector2(132, -5), Vector2(156, -5)], 5.0)
		"cooler": # Wide and slow, with room between the letters and a snowflake over the end.
			made.ink = Color("2b5c8a")
			_letters(made, "Ameko", Vector2(6, -8), 25.0, 3.0, 9.0)
			for i in 3:
				var way := Vector2.from_angle(PI * i / 3.0 + 0.2) * 13.0
				_add(made, [Vector2.INF, Vector2(197, -62) - way, Vector2(197, -62) + way], 1.9)
			for i in 6:
				var way := Vector2.from_angle(PI * i / 3.0 + 0.2)
				_add(made, [Vector2.INF, Vector2(197, -62) + way * 7.0 + way.rotated(0.9) * 5.0, Vector2(197, -62) + way * 7.0, Vector2(197, -62) + way * 7.0 + way.rotated(-0.9) * 5.0], 1.6)
		"support": # Round letters that go up, a big heart and a smile underneath.
			made.ink = Color("c4357e")
			_letters(made, "Shapell", Vector2(4, -10), 22.0, 3.3, 1.5, -0.09)
			var heart: Array[Vector2] = []
			for i in 41:
				var a := TAU * i / 40.0
				heart.append(Vector2(187, -42) + Vector2(16.0 * pow(sin(a), 3.0), -(13.0 * cos(a) - 5.0 * cos(2.0 * a) - 2.0 * cos(3.0 * a) - cos(4.0 * a))) * 1.15)
			_add(made, heart, 3.2)
			made.fills = [PackedVector2Array(heart.slice(0, 40))]
			_add(made, [Vector2(60, 3), Vector2(96, 13), Vector2(136, 1)], 2.8)
			made.spots = [[Vector2(84, -2), 2.6, made.ink], [Vector2(110, -4), 2.6, made.ink]]
		"assembler": # Drawn with a ruler, between its dimension lines.
			made.ink = Color("3b2f63")
			_blocks(made, "SHIKI", Vector2(16, -20), Vector2(24, 22), 38.0, 3.0, 0.0)
			for line: Array in [[Vector2(16, -8), Vector2(192, -8)], [Vector2(16, -13), Vector2(16, -3)], [Vector2(192, -13), Vector2(192, -3)], [Vector2(204, -64), Vector2(204, -20)], [Vector2(199, -64), Vector2(209, -64)], [Vector2(199, -20), Vector2(209, -20)]]:
				_add(made, [Vector2.INF, line[0], line[1]], 1.4)
			made.spots = [[Vector2(104, -8), 2.6, made.ink]]


static func _ring(centre: Vector2, reach: float) -> Array[Vector2]:
	var ring: Array[Vector2] = []
	for i in 17:
		ring.append(centre + Vector2.from_angle(TAU * i / 16.0) * reach)
	return ring


static func _letters(made: Dictionary, word: String, at: Vector2, scale: float, wide: float, gap: float, climb: float = 0.0) -> void:
	var x := at.x
	for sign in word:
		var letter: Array = LETTERS[sign]
		for stroke: Array in letter[1]:
			var points: Array[Vector2] = []
			for p: Vector2 in stroke:
				points.append(p if p == Vector2.INF else Vector2(x + p.x * scale, at.y - p.y * scale + (x - at.x) * climb))
			_add(made, points, wide)
		x += float(letter[0]) * scale + gap


static func _blocks(made: Dictionary, word: String, at: Vector2, size: Vector2, every: float, wide: float, slant: float) -> void:
	for i in word.length():
		for stroke: Array in BLOCKS[word[i]]:
			var points: Array[Vector2] = [Vector2.INF]
			for p: Vector2 in stroke:
				points.append(at + Vector2(i * every + p.x * size.x + p.y * size.y * slant, -p.y * size.y))
			_add(made, points, wide)


## A stroke through these points: smooth, or straight if the first is Vector2.INF.
static func _add(made: Dictionary, points: Array, wide: float) -> void:
	var line := PackedVector2Array()
	if points[0] == Vector2.INF:
		line = PackedVector2Array(points.slice(1))
	else:
		for i in points.size() - 1:
			var before: Vector2 = points[maxi(i - 1, 0)]
			var after: Vector2 = points[mini(i + 2, points.size() - 1)]
			for k in 8:
				line.append((points[i] as Vector2).cubic_interpolate(points[i + 1], before, after, k / 8.0))
		line.append(points[-1])
	made.strokes.append([line, wide])
