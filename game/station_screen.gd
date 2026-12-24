class_name StationScreen
extends SubViewport
## What the computer on the desk shows: how the AI, the PC and the money are doing, without sitting down.

const SIZE := Vector2i(1180, 480) ## Same shape as the model's screen.
const EVERY := 0.5 ## Seconds between two pictures.
const POINTS := 90
const BACK := Color("10202b")
const CARD := Color("1a3242")
const INK := Color("eaf4f7")
const DIM := Color("8fb0be")
const TEAL := Color("59c7bb")
const ORANGE := Color("f0a24a")
const CORAL := Color("e8765a")

var sim: GameSim
var _page := Control.new()
var _wait := 0.0
var _past := PackedFloat32Array() ## The quality of the AI over the last minutes.
var _of: TextModel
var _sample := 0.0


func setup(p_sim: GameSim) -> void:
	sim = p_sim
	size = SIZE
	disable_3d = true
	render_target_update_mode = SubViewport.UPDATE_ONCE
	_page.size = SIZE
	_page.draw.connect(_draw)
	add_child(_page)


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = EVERY
	_sample -= EVERY
	if sim.model() != _of:
		_of = sim.model()
		_past.clear()
	if _of != null and _sample <= 0.0:
		_sample = 2.0
		_past.append(float(sim.rated().get("score", 0.0)))
		if _past.size() > POINTS:
			_past.remove_at(0)
	_page.queue_redraw()
	render_target_update_mode = SubViewport.UPDATE_ONCE


func _text(at: Vector2, text: String, height: int, color: Color = INK, width: float = -1.0, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	_page.draw_string(ThemeDB.fallback_font, at, text, align, width, height, color)


func _card(rect: Rect2, title: String) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = CARD
	style.set_corner_radius_all(16)
	_page.draw_style_box(style, rect)
	if title != "":
		_text(rect.position + Vector2(20, 34), title, 20, DIM, rect.size.x - 40)


func _bar(at: Vector2, width: float, share: float, color: Color) -> void:
	_page.draw_rect(Rect2(at, Vector2(width, 12)), BACK)
	_page.draw_rect(Rect2(at, Vector2(width * clampf(share, 0.0, 1.0), 12)), color)


func _draw() -> void:
	_page.draw_rect(Rect2(Vector2.ZERO, SIZE), BACK)
	_page.draw_rect(Rect2(0, 0, SIZE.x, 52), Color("17394a"))
	_paw(Vector2(34, 28), 15.0, ORANGE)
	_text(Vector2(62, 36), "AI LAB", 26)
	_text(Vector2(700, 36), "$%s" % String.num(floorf(sim.money), 0), 26, Color("9be28a") if not sim.broke else CORAL, 452, HORIZONTAL_ALIGNMENT_RIGHT)
	_draw_ai(Rect2(20, 70, 330, 340))
	_draw_past(Rect2(368, 70, 478, 340))
	_draw_state(Rect2(864, 70, 296, 340))
	_text(Vector2(24, 452), Lang.t("Click to use the computer"), 22, TEAL)
	var news := ""
	if sim.delivery.arrived():
		news = Lang.t("The courier is at the door.")
	elif not sim.delivery.orders.is_empty():
		news = Lang.t("Your order arrives in %d s", [ceili(sim.delivery.wait)])
	elif sim.hiring.arrived():
		news = Lang.t("%s is waiting for her interview", [Crew.ROLES[sim.hiring.visitor].name])
	elif sim.bounties.unread() > 0:
		news = Lang.t("Letters to read: %d", [sim.bounties.unread()])
	elif not sim.hiring.fresh.is_empty():
		news = Lang.t("New résumés: %d", [sim.hiring.fresh.size()])
	_text(Vector2(560, 452), news, 22, ORANGE, 596, HORIZONTAL_ALIGNMENT_RIGHT)


func _draw_ai(rect: Rect2) -> void:
	var item := sim.model()
	_card(rect, Lang.t("Your AI"))
	if item == null:
		_text(rect.position + Vector2(20, 180), Lang.t("No AI yet"), 30, INK, rect.size.x - 40, HORIZONTAL_ALIGNMENT_CENTER)
		return
	var score := float(sim.rated().get("score", 0.0))
	_text(rect.position + Vector2(20, 72), item.title, 30, INK, rect.size.x - 40)
	var middle := rect.position + Vector2(rect.size.x * 0.5, 182)
	_page.draw_arc(middle, 74.0, PI * 0.75, PI * 2.25, 48, BACK, 16.0, true)
	if score > 0.05:
		_page.draw_arc(middle, 74.0, PI * 0.75, PI * (0.75 + 1.5 * clampf(score / 10.0, 0.0, 1.0)), 48, TEAL if score >= 5.0 else ORANGE, 16.0, true)
	_text(middle + Vector2(-70, 18), "%.1f" % score, 48, INK, 140, HORIZONTAL_ALIGNMENT_CENTER)
	var state := Lang.t("Learning") if sim.training and sim.training_blocker() == "" else Lang.t("Resting")
	_text(rect.position + Vector2(20, 288), state, 22, TEAL if sim.training else DIM, rect.size.x - 40, HORIZONTAL_ALIGNMENT_CENTER)
	_text(rect.position + Vector2(20, 318), Lang.t("%d sentences", [item.sentences.size()]), 20, DIM, rect.size.x - 40, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_past(rect: Rect2) -> void:
	_card(rect, Lang.t("Quality"))
	var field := Rect2(rect.position + Vector2(48, 56), rect.size - Vector2(72, 88))
	for i in 6:
		var y := field.end.y - field.size.y * i / 5.0
		_page.draw_line(Vector2(field.position.x, y), Vector2(field.end.x, y), Color(DIM, 0.22), 1.5)
		_text(Vector2(rect.position.x + 14, y + 6), str(i * 2), 16, DIM)
	if _past.size() < 2:
		return
	var line := PackedVector2Array()
	for i in _past.size():
		line.append(Vector2(field.position.x + field.size.x * i / float(POINTS - 1), field.end.y - field.size.y * clampf(_past[i] / 10.0, 0.0, 1.0)))
	for i in line.size() - 1:
		_page.draw_rect(Rect2(line[i].x, line[i].y, line[i + 1].x - line[i].x + 0.5, field.end.y - line[i].y), Color(TEAL, 0.18))
	_page.draw_polyline(line, TEAL, 4.0, true)
	_page.draw_circle(line[-1], 7.0, INK)


func _draw_state(rect: Rect2) -> void:
	_card(rect, Lang.t("The PC"))
	var hot := sim.temperature > GameSim.THROTTLE_AT
	var rows := [
		[Lang.t("Power"), Lang.t("On") if sim.powered else Lang.t("Off"), 1.0 if sim.powered else 0.0, TEAL],
		[Lang.t("Heat"), "%d °C" % roundi(sim.temperature), sim.temperature / 100.0, CORAL if hot else ORANGE],
		[Lang.t("Circuit"), "%d W" % roundi(sim.circuit_load()), sim.circuit_load() / sim.circuit_limit(), CORAL if sim.circuit_load() > sim.circuit_limit() * 0.9 else TEAL],
		[Lang.t("Users"), str(floori(sim.users())), sim.users() / 100.0, ORANGE],
	]
	for i in rows.size():
		var at := rect.position + Vector2(20, 76 + i * 66)
		_text(at, rows[i][0], 21, DIM)
		_text(at, rows[i][1], 23, INK, rect.size.x - 40, HORIZONTAL_ALIGNMENT_RIGHT)
		_bar(at + Vector2(0, 12), rect.size.x - 40, rows[i][2], rows[i][3])


func _paw(at: Vector2, size_px: float, color: Color) -> void:
	_page.draw_circle(at + Vector2(0, size_px * 0.35), size_px * 0.52, color)
	for toe: Vector2 in [Vector2(-0.72, -0.15), Vector2(-0.27, -0.6), Vector2(0.27, -0.6), Vector2(0.72, -0.15)]:
		_page.draw_circle(at + toe * size_px, size_px * 0.24, color)
