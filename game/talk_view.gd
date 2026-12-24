class_name TalkView
extends VBoxContainer
## Talking to it shows how it thinks: your words and its words as tiles, the roads out of the last one, and
## the sentences it read the road in. Click a word to take that road, or press Enter and let it choose.

const STEP := 0.75 ## Seconds it takes over each word.

var sim: GameSim
var prompt := LineEdit.new()
var reply := "" ## The last thing it added.
var _face := AIFace.new()
var _tiles := WordTiles.new()
var _map := WordMap.new()
var _source := RichTextLabel.new()
var _words: Array = []
var _colors: Array = []
var _queue: Array = [] ## Words it still has to say.
var _recalled := false
var _busy := false
var _wait := 0.0


func setup(p_sim: GameSim) -> void:
	sim = p_sim
	add_theme_constant_override("separation", 10)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_face.custom_minimum_size.y = 74
	add_child(_face)
	add_child(_tiles)
	_map.picked.connect(_pick)
	_map.pointed.connect(_point)
	add_child(_map)
	_source.bbcode_enabled = true
	_source.fit_content = true
	_source.add_theme_font_size_override("normal_font_size", 21)
	_source.add_theme_color_override("default_color", Color("9aa394"))
	_source.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_source)
	prompt.placeholder_text = "..."
	prompt.text_changed.connect(func(_text: String) -> void: _preview())
	prompt.text_submitted.connect(func(_text: String) -> void: send())
	add_child(prompt)


## A different AI, or nothing said yet.
func reset() -> void:
	prompt.text = ""
	reply = ""
	_queue.clear()
	_busy = false
	_preview()


func set_look(level: int, mood: String) -> void:
	_face.level = level
	_face.mood = mood


## Lets the AI finish what is written.
func send() -> void:
	var model := sim.model()
	var text := TextModel.clean(prompt.text)
	if model == null or text == "" or _busy or model.vocabulary() == 0:
		return
	_recalled = model.has_memory and model.recall(text) != ""
	reply = sim.chat(text)
	_take_words(text)
	_queue = Array(reply.split(" ", false))
	_busy = true
	_wait = STEP
	_face.say((_queue.size() + 1) * STEP, "happy" if reply != "" and (_recalled or model.knows(text)) else "confused")
	_think()


func _process(delta: float) -> void:
	if not _busy or not is_visible_in_tree():
		return
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = STEP
	if _queue.is_empty():
		_busy = false
		# The sentence stays: Enter goes on from it, typing replaces it.
		prompt.text = " ".join(_words)
		prompt.select_all()
		return
	_words.append(_queue.pop_front())
	_colors.append(WordTiles.MACHINE)
	Sfx.play("click", -8.0)
	_think()


func _take_words(text: String) -> void:
	var model := sim.model()
	_words = Array(TextModel.clean(text).split(" ", false))
	_colors = _words.map(func(word: String) -> Color:
		return WordTiles.PLAYER if model != null and model.knows(word) else WordTiles.UNKNOWN)


## While writing: what it would say next.
func _preview() -> void:
	if _busy:
		return
	_recalled = false
	_take_words(prompt.text)
	_think()


## The words on the table and the roads that leave the last one.
func _think() -> void:
	var model := sim.model()
	_tiles.show_words(_words, _colors, true)
	_map.show_from(model if model != null and model.vocabulary() > 0 else null, _words, _queue.slice(0, 2) if _busy else [])
	_point([])


## Where it read the road under the mouse, or the word it is about to take.
func _point(road: Array) -> void:
	var model := sim.model()
	if model == null:
		_source.text = ""
		return
	if road.is_empty():
		road = _queue.slice(0, 1) if _busy else model.next_words(" ".join(_words), 1).map(func(item: Array) -> String: return item[0])
	_source.text = "" if road.is_empty() else _where(model.heard if _recalled else model.sentences, road)


## Up to three sentences it read where `next` came after these words, with that part lit.
func _where(lines: Array[String], road: Array) -> String:
	var next := " ".join(road.filter(func(word: String) -> bool: return word != "."))
	if next == "":
		return ""
	# The two words before it if it ever saw them together, otherwise just the last one.
	for length: int in [2, 1, 0]:
		if length > _words.size():
			continue
		var part := " ".join(_words.slice(_words.size() - length) + Array(next.split(" ")))
		var found: Array[String] = []
		for line in lines:
			var padded := " %s " % line
			var at := padded.find(" %s " % part)
			if at >= 0 and (length > 0 or at == 0) and found.size() < 3:
				found.append("%s[bgcolor=#5a5020][color=#f2d65c]%s[/color][/bgcolor]%s" % [padded.left(at + 1), part, padded.substr(at + 1 + part.length())])
		if not found.is_empty():
			return "\n".join(found.map(func(line: String) -> String: return "» " + line.strip_edges()))
	return ""


func _pick(road: Array) -> void:
	if _busy:
		return
	prompt.text = ("%s %s" % [prompt.text.strip_edges(), " ".join(road)]).strip_edges()
	Sfx.play("click", -6.0)
	_preview()
