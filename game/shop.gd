class_name Shop
extends PanelContainer
## The parts catalogue: one tab per kind of part, and a card for each with its photo, numbers and price tag.
## The photos are taken of the same models the player later holds.

signal chosen(reason: String) ## After a purchase attempt; "" if it went through.

const TABS := [ ## [tab, categories]
	["Cases", ["case"]], ["Boards", ["mobo"]], ["Processors", ["cpu"]], ["Coolers", ["cooler"]], ["Memory", ["ram"]], ["Drives", ["ssd"]],
	["Graphics", ["gpu"]], ["Power", ["psu"]], ["Fans", ["fan"]], ["Room", []], ["Server rack", ["switch", "node", "accel"]],
]
const STATS := [ ## [key, label]
	["tf", "speed TF"], ["ram", "memory GB"], ["cooling", "cools W"], ["capacity", "supplies W"],
	["gpu_slots", "GPU slots"], ["bays", "card slots"], ["ai_slots", "AIs held"], ["rent", "earns $/min"],
]
const INK := Paper.INK
const CHALK := Paper.INK
const FADED := Paper.FADED
const RED := Paper.RED

var sim: GameSim
var _tab := 0
var _grid := GridContainer.new()
var _heat := Label.new() ## Over the cards of the room: the heat it gets and what it can take.
var _scroll := ScrollContainer.new()
var _tabs: Array[Button] = []
var _cards: Array[Dictionary] = [] ## {price, buy, owned, warning, spec}
var _photos := {} ## model id -> Texture2D


func setup(p_sim: GameSim) -> void:
	sim = p_sim
	var casing := Paper.folder(Paper.FOLDER, 0.0)
	casing.pad(16)
	add_theme_stylebox_override("panel", casing)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	add_child(row)
	var rail := VBoxContainer.new()
	rail.add_theme_constant_override("separation", 7)
	rail.custom_minimum_size.x = 180
	row.add_child(rail)
	for i in TABS.size():
		var button := Button.new()
		button.text = TABS[i][0]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.size_flags_vertical = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_open.bind(i))
		Terminal.juice(button)
		rail.add_child(button)
		_tabs.append(button)
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	row.add_child(_scroll)
	_grid.columns = 3
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 14)
	_grid.add_theme_constant_override("v_separation", 14)
	var sheet := VBoxContainer.new()
	sheet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sheet.add_theme_constant_override("separation", 10)
	_scroll.add_child(sheet)
	_heat.add_theme_font_size_override("font_size", 23)
	sheet.add_child(_heat)
	sheet.add_child(_grid)


func refresh() -> void:
	if _cards.is_empty():
		_open(_tab)
	_heat.visible = (TABS[_tab][1] as Array).is_empty()
	_heat.text = Lang.t("Heat: %s W of the %s W this room can take", [Hud._thousands(sim.heat_load()), Hud._thousands(sim.heat_limit())])
	_heat.add_theme_color_override("font_color", RED if sim.heat_load() > sim.heat_limit() else INK)
	for card in _cards:
		var spec: Dictionary = card.spec
		var owned: int = spec.owned.call()
		var done: bool = spec.done.call()
		var buy: Button = card.buy
		buy.disabled = done or sim.money < float(spec.price)
		buy.text = Lang.t("INSTALLED") if done else Lang.t("BUY") if sim.money >= float(spec.price) else Lang.t("need $%d more", [ceili(float(spec.price) - sim.money)])
		var coming := sim.delivery.orders.count(spec.photo)
		var lines: Array[String] = []
		if owned > 0:
			lines.append(Lang.t("you have %d of %d", [owned, spec.most]) if spec.has("most") else Lang.t("you have %d", [owned]))
		if coming > 0:
			lines.append(Lang.t("%d on the way", [coming]))
		(card.owned as Label).text = "\n".join(lines)
		(card.warning as Label).text = spec.warning.call()


func _open(tab: int) -> void:
	_tab = tab
	_scroll.scroll_vertical = 0
	for i in _tabs.size():
		Terminal._paint(_tabs[i], Paper.ORANGE if i == tab else Paper.CREAM, Paper.WHITE if i == tab else INK)
	for child in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	_cards.clear()
	var specs := _room() if (TABS[tab][1] as Array).is_empty() else _parts(TABS[tab][1])
	if TABS[tab][0] == "Server rack":
		var rack := _spec("42U server rack", GameSim.RACK_PRICE, "", [["server bays", 4.0, 1.0]], Lang.t("its own %d W line", [int(Rack.FEED_WATTS)]),
			sim.buy_rack, func() -> bool: return sim.rack.frames >= Places.racks(sim.home), func() -> int: return sim.rack.live)
		rack.most = Places.racks(sim.home)
		specs.push_front(rack)
	for spec in specs:
		_add_card(spec)
	refresh()


func _spec(title: String, price: float, photo: String, stats: Array, note: String, buy: Callable,
		done := func() -> bool: return false, owned := func() -> int: return 0, warning := func() -> String: return "") -> Dictionary:
	return {"title": title, "price": price, "photo": photo, "stats": stats, "note": note, "buy": buy, "done": done, "owned": owned, "warning": warning}


func _parts(categories: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for category: String in categories:
		for id: String in PartDB.all():
			if PartDB.category(id) != category:
				continue
			var stats := []
			for stat: Array in STATS:
				var value := PartDB.stat(id, stat[0])
				if value > 0.0:
					var many := GameSim.heat_held(1.0) if stat[0] == "cooling" else 1.0 # Told in watts of machines.
					var best := value
					for other: String in PartDB.all():
						if PartDB.category(other) == category:
							best = maxf(best, PartDB.stat(other, stat[0]))
					stats.append([stat[1], value * many if many == 1.0 else floorf(value * many), value / best])
			var note := Lang.t("uses %d W", [int(PartDB.stat(id, "watts"))]) if PartDB.stat(id, "watts") > 0.0 else ""
			if PartDB.text(id, "socket") != "":
				note += "   " + Lang.t("socket %s", [PartDB.text(id, "socket")])
			if PartDB.stat(id, "thick") > 0.0:
				note += "   " + Lang.t("3 slots thick")
			if category == "case":
				note = Lang.t("6 more fan mounts, 65% less dust")
			var warning := func() -> String:
				var socket := PartDB.text(sim.rig.part_in("mobo"), "socket")
				return Lang.t("DOES NOT FIT YOUR BOARD") if PartDB.category(id) == "cpu" and socket != "" and PartDB.text(id, "socket") != socket else ""
			out.append(_spec(PartDB.display_name(id), PartDB.price(id), id, stats, note.strip_edges(), sim.buy.bind(id),
				func() -> bool: return false, func() -> int: return sim.inventory.count(id), warning))
	return out


func _room() -> Array[Dictionary]:
	var list: Array[Dictionary] = [
		_spec("Box fan", float(GameSim.BOX_FAN.price), "", _cools(float(GameSim.BOX_FAN.cooling)), _cooler_note(GameSim.BOX_FAN),
			sim.buy_box_fan, func() -> bool: return sim.box_fans >= int(GameSim.BOX_FAN.max), func() -> int: return sim.box_fans),
		_spec("Cooling unit", float(GameSim.COOLING_UNIT.price), "ac_gale_glacier_30", _cools(float(GameSim.COOLING_UNIT.cooling)), _cooler_note(GameSim.COOLING_UNIT),
			sim.buy_cooling_unit, func() -> bool: return sim.cooling_unit),
		_spec("240 V circuit", float(Places.LIST[sim.home].wire), "", [["breaker W", float(Places.LIST[sim.home].circuit[1]), 1.0]], "the breaker stops tripping so soon",
			sim.buy_circuit_upgrade, func() -> bool: return sim.circuit_upgraded),
	]
	if not Places.hall(sim.home):
		return list
	for id: String in Fittings.LIST:
		var it: Dictionary = Fittings.LIST[id]
		var note := Lang.t(it.note)
		if float(it.cooling) > 0.0:
			note = _cooler_note(it)
		elif float(it.watts) > 0.0:
			note = Lang.t("uses %d W", [int(it.watts)])
		match id:
			"battery": note += ", " + Lang.t("%d racks keep running for %d seconds", [Fittings.BATTERY_RACKS, int(Fittings.BATTERY_LASTS)])
			"generator": note = Lang.t("%s W more; starts %d seconds after a blackout and turns everything back on", [Hud._thousands(Fittings.GENERATOR_WATTS), int(Fittings.GENERATOR_STARTS)])
		if id != "aisle":
			note += ". " + Lang.t("It arrives without connecting.")
		var card := _spec(it.name, float(it.price), "garage/hall_" + id, _cools(float(it.cooling)), note,
			sim.buy_fitting.bind(id), func() -> bool: return sim.fittings.count(id, sim) >= int(it.max), func() -> int: return sim.fittings.count(id, sim))
		card.most = int(it.max)
		list.append(card)
	return list


## The bar of a cooling machine, next to the best one that can stand here.
func _cools(cooling: float) -> Array:
	var best := float(Fittings.LIST.crac.cooling) if Places.hall(sim.home) else float(GameSim.COOLING_UNIT.cooling)
	return [["cools W", floorf(GameSim.heat_held(cooling)), cooling / best]] if cooling > 0.0 else []


static func _cooler_note(machine: Dictionary) -> String:
	return Lang.t("keeps %s W of machines cool, uses %d W", [Hud._thousands(GameSim.heat_held(float(machine.cooling))), int(machine.watts)])


func _add_card(spec: Dictionary) -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _card_style(false))
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_child(card)
	# The card under the mouse lights up.
	card.mouse_entered.connect(func() -> void:
		card.add_theme_stylebox_override("panel", _card_style(true)))
	card.mouse_exited.connect(func() -> void:
		if not card.get_global_rect().has_point(card.get_global_mouse_position()):
			card.add_theme_stylebox_override("panel", _card_style(false)))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	card.add_child(column)

	var window := PanelContainer.new()
	window.add_theme_stylebox_override("panel", Paper.bar(Color("cfd9d2"), 6.0))
	window.custom_minimum_size.y = 176
	column.add_child(window)
	var path := "res://assets/models/%s.glb" % spec.photo
	if spec.photo != "" and ResourceLoader.exists(path):
		var photo := TextureRect.new()
		photo.texture = _photo(spec.photo)
		photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		window.add_child(photo)
	else:
		var none := _line("[ no photo ]", 18, FADED, window)
		none.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		none.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var owned := _line("", 20, Paper.MAROON, window)
	owned.size_flags_vertical = Control.SIZE_SHRINK_BEGIN

	var title := _line(spec.title, 28, CHALK, column)
	Paper.write(title, Paper.title(), 28, CHALK)
	title.clip_text = true
	for stat: Array in spec.stats:
		var row := HBoxContainer.new()
		column.add_child(row)
		_line(stat[0], 19, FADED, row).custom_minimum_size.x = 110
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.value = float(stat[2]) * 100.0
		bar.custom_minimum_size.y = 10
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(bar)
		var number := _line("%.1f" % stat[1] if fmod(stat[1], 1.0) > 0.0 else "%d" % int(stat[1]), 21, CHALK, row)
		number.custom_minimum_size.x = 52
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_line(spec.note, 19, FADED, column).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var warning := _line("", 19, RED, column)

	var bottom := HBoxContainer.new()
	bottom.size_flags_vertical = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END
	column.add_child(bottom)
	var tag := Label.new()
	tag.text = " $%d " % int(spec.price)
	Paper.write(tag, Paper.title(), 34, Paper.MAROON)
	var price := Paper.strip(Paper.YELLOW, int(spec.price))
	price.pad(6, 6, 4)
	tag.add_theme_stylebox_override("normal", price)
	bottom.add_child(tag)
	var buy := Button.new()
	Terminal.juice(buy)
	buy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Terminal._paint(buy, Paper.GREEN, Paper.CREAM)
	buy.pressed.connect(func() -> void:
		var reason: String = (spec.buy as Callable).call()
		if reason == "":
			Sfx.play("success")
		chosen.emit(reason))
	bottom.add_child(buy)
	_cards.append({"spec": spec, "buy": buy, "owned": owned, "warning": warning})


## A clipping; the one under the mouse lifts.
static func _card_style(lifted: bool) -> Paper:
	var style := Paper.strip(Paper.WHITE if lifted else Paper.CREAM, 5)
	style.rim = 0.0
	style.torn = 1.6
	style.lift = Vector2(5, 8) if lifted else Vector2(3, 4)
	return style.pad(10)


func _line(text: String, size_px: int, color: Color, parent: Node) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


## Renders the part's model once, seen from above and to one side, filling the frame.
func _photo(id: String) -> Texture2D:
	if _photos.has(id):
		return _photos[id]
	var view := SubViewport.new()
	view.size = Vector2i(440, 264)
	view.own_world_3d = true
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_4X
	add_child(view)
	var model := Garage.dressed(view, id.trim_prefix("garage/")) if id.begins_with("garage/") else Build3D.sharpen(Build3D.part(view, id))
	var box := Build3D.bounds(model)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	var centre := box.get_center()
	var from := (Vector3(-1.0, 0.45, 0.8) if PartDB.has(id) and PartDB.category(id) == "case" else Vector3(0.7, 0.75, 1.0)).normalized()
	view.add_child(camera)
	camera.look_at_from_position(centre + from * 3.0, centre)
	# Size the frame to the corners of the box as the camera sees them.
	var half := Vector2.ZERO
	for i in 8:
		var seen := camera.global_transform.affine_inverse() * box.get_endpoint(i)
		half = half.max(Vector2(absf(seen.x), absf(seen.y)))
	camera.size = maxf(half.y, half.x * view.size.y / view.size.x) * 2.15
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0, 0, 0, 0)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.85, 0.87, 0.95)
	environment.ambient_light_energy = 0.7
	camera.environment = environment
	var lamp := DirectionalLight3D.new()
	lamp.rotation_degrees = Vector3(-50, 25, 0)
	lamp.light_energy = 1.3
	view.add_child(lamp)
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	_photos[id] = view.get_texture()
	return _photos[id]
