class_name TrainingView
extends VBoxContainer
## Training as something to watch: the sentence being studied, the odds it gives each next word, how long
## is left and how hot the PC runs.

const CHALK := Color("e6e2d3")
const DIM := Color("9aa394")
const GREEN := Color("7fd36b")
const RED := Color("f06a5a")
const ORANGE := Color("e0a458")

var sim: GameSim
var _tiles := WordTiles.new()
var _bars := WordBars.new()
var _streak := Control.new()
var _left := Label.new()
var _speed := Label.new()
var _heat := ProgressBar.new()
var _heat_note := Label.new()
var _results: Array[bool] = []
var _samples: Array[Vector2] = [] ## (seconds, learned) since training was last started.
var _sample_of: TextModel
var _wait := 0.0


func setup(p_sim: GameSim) -> void:
	sim = p_sim
	add_theme_constant_override("separation", 8)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_tiles)
	add_child(_bars)
	_streak.custom_minimum_size.y = 18
	_streak.draw.connect(_draw_streak)
	add_child(_streak)
	var space := Control.new()
	space.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(space)
	_left = _line(self, CHALK, 30)
	_speed = _line(self, DIM, 20)
	_line(self, DIM, 20).text = "PC temperature"
	_heat.min_value = GameSim.AMBIENT
	_heat.max_value = GameSim.SHUTDOWN_AT
	_heat.show_percentage = false
	_heat.custom_minimum_size.y = 22
	add_child(_heat)
	_heat_note = _line(self, CHALK, 22)


func _line(parent: Node, color: Color, size_px: int) -> Label:
	var label := Label.new()
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", size_px)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label


## `learned` is 0..1, measured by the caller.
func update(delta: float, model: TextModel, learned: float) -> void:
	_show_heat()
	if model == null:
		return
	if model != _sample_of or not sim.training:
		_sample_of = model
		_samples.clear()
		_results.clear()
		_streak.queue_redraw()
	if not sim.training:
		_tiles.show_words([], [], false)
		_bars.show_odds([])
		_left.text = Lang.t("Learned %d%%", [roundi(learned * 100.0)])
		_speed.text = ""
		return
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = 1.0
	var card := model.studying()
	if not card.is_empty():
		var words := Array((card.before as String).split(" ", false))
		_tiles.show_words(words, words.map(func(_word: String) -> Color: return WordTiles.PLAYER), true)
		# The right word lights green; a different favourite shows red.
		var odds := model.next_words(card.before)
		if not odds.any(func(item: Array) -> bool: return item[0] == card.answer):
			var sure := model.next_words(card.before, 1000).filter(func(item: Array) -> bool: return item[0] == card.answer)
			odds = odds.slice(0, 2) + sure.slice(0, 1)
		_bars.show_odds(odds, card.answer, card.guess if card.guess != card.answer else "")
		_results.append(card.guess == card.answer)
		if _results.size() > 24:
			_results.pop_front()
		_streak.queue_redraw()
	var now := Time.get_ticks_msec() / 1000.0
	_samples.append(Vector2(now, learned))
	while _samples.size() > 60:
		_samples.pop_front()
	_left.text = _estimate(learned)
	var words := sim.speed() * model.pace
	_speed.text = Lang.t("%.1f words per second  -  pass %d over your sentences", [words, int(model.epochs()) + 1])


## Time left, from how fast the learned share has been rising.
func _estimate(learned: float) -> String:
	if learned >= 0.995:
		return Lang.t("Learned it all. You can stop.")
	var first := _samples[0]
	var last := _samples[_samples.size() - 1]
	var seconds := last.x - first.x
	var gained := last.y - first.y
	if seconds < 8.0 or gained <= 0.01:
		return Lang.t("Learned %d%%  -  working out how long...", [roundi(learned * 100.0)])
	var left := (1.0 - learned) * seconds / gained
	var time := Lang.t("less than a minute") if left < 60.0 else Lang.t("about %d min", [ceili(left / 60.0)])
	return Lang.t("Learned %d%%  -  %s left", [roundi(learned * 100.0), time])


func _show_heat() -> void:
	_heat.value = sim.temperature
	var color := RED if sim.temperature >= GameSim.THROTTLE_AT else ORANGE if sim.temperature >= GameSim.THROTTLE_AT - 12.0 else GREEN
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	_heat.add_theme_stylebox_override("fill", fill)
	_heat_note.text = "%d C" % int(sim.temperature)
	if sim.temperature >= GameSim.THROTTLE_AT:
		_heat_note.text += Lang.t("  -  TOO HOT, running at %d%%", [roundi(sim.throttle() * 100.0)])
	_heat_note.add_theme_color_override("font_color", color)


func _draw_streak() -> void:
	for i in 24:
		var color := Color("0f1211") if i >= _results.size() else GREEN if _results[i] else RED
		_streak.draw_rect(Rect2(i * _streak.size.x / 24.0, 0, _streak.size.x / 24.0 - 3.0, 16), color)
