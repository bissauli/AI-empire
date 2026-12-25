class_name Homes
extends PanelContainer
## The places for sale on the computer: what each gives next to where one lives, and the button to move.

signal chosen(reason: String) ## After a purchase or a move; "" if it went through.

const PHOTO := "res://assets/models/garage/photo_%s.webp" ## Taken by tools/place_photos.gd.

var sim: GameSim
var buttons := {} ## place id -> its button
var _row := HBoxContainer.new()


func setup(p_sim: GameSim) -> void:
	sim = p_sim
	var casing := Paper.folder(Paper.FOLDER, 0.0)
	casing.pad(16)
	add_theme_stylebox_override("panel", casing)
	_row.add_theme_constant_override("separation", 14)
	add_child(_row)
	rebuild()


## The cards are written again after a move or a change of language.
func rebuild() -> void:
	for child in _row.get_children():
		_row.remove_child(child)
		child.queue_free()
	buttons.clear()
	for id: String in Places.LIST:
		_add_card(id)
	refresh()


func refresh() -> void:
	for id: String in buttons:
		var button: Button = buttons[id]
		var price := float(Places.LIST[id].price)
		var mine: bool = id in sim.owned_places
		button.disabled = sim.moving.busy() or id == sim.home or (not mine and sim.money < price)
		button.text = Lang.t("MOVING DAY") if sim.moving.busy() else Lang.t("YOU LIVE HERE") if id == sim.home else Lang.t("MOVE THERE") if mine \
			else Lang.t("BUY AND MOVE IN") if sim.money >= price else Lang.t("need $%d more", [ceili(price - sim.money)])


func _add_card(id: String) -> void:
	var place: Dictionary = Places.LIST[id]
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", Shop._card_style(false))
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_FILL
	_row.add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 5)
	card.add_child(column)
	var photo := TextureRect.new()
	photo.texture = load(PHOTO % id)
	photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	photo.custom_minimum_size.y = 172
	column.add_child(photo)
	var title := _line(str(place.name), 28, Paper.INK, column)
	Paper.write(title, Paper.title(), 28, Paper.INK)
	_line("$%d" % int(place.price) if float(place.price) > 0.0 else "Where it all began", 28, Paper.MAROON, column)
	_line((Lang.t("Breaker: %d W", [_watts(id)]) if id in sim.wired else Lang.t("Breaker: %d W (%d W rewired)", [_watts(id), int(place.circuit[1])])) + _than(_watts(id), _watts(sim.home), id), 20, Paper.INK, column)
	_line((Lang.t("Room for %d racks", [int(place.racks)]) if int(place.racks) > 1 else Lang.t("Room for 1 rack")) + _than(float(place.racks), float(Places.racks(sim.home)), id), 20, Paper.INK, column)
	_line(Lang.t("The room cools by itself: x%.1f", [float(place.air)]) + _than(float(place.air), float(Places.LIST[sim.home].air), id), 20, Paper.INK, column)
	if Places.hall(id):
		_line("Room for air conditioners, batteries and a generator", 20, Paper.GREEN, column)
	_line("Hiyori brings the truck: everything is moved and put in its place.", 18, Paper.FADED, column)
	if Places.hall(id):
		_line("The movers are included in the price.", 18, Paper.FADED, column)
	var button := Button.new()
	Terminal.juice(button)
	Terminal._paint(button, Paper.GREEN, Paper.CREAM)
	button.pressed.connect(func() -> void:
		var reason: String = sim.move_to(id) if id in sim.owned_places else sim.buy_place(id)
		if reason == "":
			Sfx.play("success")
		chosen.emit(reason))
	button.size_flags_vertical = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END
	column.add_child(button)
	buttons[id] = button


## The breaker's watts there, as its wiring is now.
func _watts(id: String) -> int:
	return int(Places.LIST[id].circuit[1 if id in sim.wired else 0])


## Whether that is more or less than where one lives.
func _than(there: float, here: float, id: String) -> String:
	if id == sim.home or is_equal_approx(there, here):
		return ""
	return "  " + (Lang.t("(more than here)") if there > here else Lang.t("(less than here)"))


func _line(text: String, size_px: int, color: Color, parent: Node) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label
