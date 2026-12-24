class_name Board
extends Control
## The cork board: cards the player drags around and joins with string, with the data running along them.

signal plugged(link: String)
signal unplugged(link: String)

const PORT := 20.0
const CABLE := Color("d0423a")
const CABLE_OFF := Color("8a7a66")

var blocks := {} ## id -> BoardBlock
var links: Array[Dictionary] = [] ## {id, from, to, on, flow}

var _dragging := "" ## Link whose cable is in the player's hand.
var _mouse := Vector2.ZERO
var _time := 0.0


func _process(delta: float) -> void:
	if is_visible_in_tree():
		_time += delta
		queue_redraw()


func _out_port(link: Dictionary) -> Vector2:
	var block: BoardBlock = blocks[link.from]
	return block.position + block.port(block.out_side)


func _in_port(link: Dictionary) -> Vector2:
	var block: BoardBlock = blocks[link.to]
	return block.position + block.port(block.in_side)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_mouse = event.position
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT:
		return
	_mouse = event.position
	for link in links:
		if not (blocks[link.from] as BoardBlock).visible:
			continue
		var from := _out_port(link).distance_to(event.position) <= PORT
		var to := _in_port(link).distance_to(event.position) <= PORT
		if event.pressed and (from or to):
			if link.on:
				unplugged.emit(link.id)
			else:
				_dragging = link.id
			accept_event()
			return
		if not event.pressed and _dragging == link.id and to:
			_dragging = ""
			plugged.emit(link.id)
			return
	if not event.pressed:
		_dragging = ""


## A cable with right-angle bends, leaving each block straight out of its side.
func _path(link: Dictionary, end: Vector2) -> PackedVector2Array:
	var start := _out_port(link)
	var block: BoardBlock = blocks[link.from]
	if block.out_side in [SIDE_TOP, SIDE_BOTTOM]:
		var mid_y := (start.y + end.y) * 0.5
		return PackedVector2Array([start, Vector2(start.x, mid_y), Vector2(end.x, mid_y), end])
	var mid_x := (start.x + end.x) * 0.5
	return PackedVector2Array([start, Vector2(mid_x, start.y), Vector2(mid_x, end.y), end])


func _draw() -> void:
	for link in links:
		if not (blocks[link.from] as BoardBlock).visible:
			continue
		var color := CABLE if link.on else CABLE_OFF
		if link.on or _dragging == link.id:
			var path := _path(link, _in_port(link) if link.on else _mouse)
			# Shadow on the wood, black sleeve, and a shine along the top.
			var shadow := Transform2D(0.0, Vector2(6, 8)) * path
			draw_polyline(shadow, Color(0, 0, 0, 0.3), 8.0)
			draw_polyline(path, color.darkened(0.45), 9.0, true)
			draw_polyline(path, color, 6.0, true)
			draw_polyline(Transform2D(0.0, Vector2(-1, -1.5)) * path, color.lightened(0.4), 1.5, true)
			if link.flow:
				_draw_data(path)
		for port: Vector2 in [_out_port(link), _in_port(link)]:
			draw_circle(port + Vector2(3, 5), 10.0, Color(0, 0, 0, 0.28))
			draw_circle(port, 10.0, color.darkened(0.3))
			draw_circle(port - Vector2(1, 1.5), 8.0, color)
			draw_circle(port - Vector2(3, 4), 2.4, Color(1, 1, 1, 0.7))
		if not link.on and _dragging != link.id:
			# A blinking ring says: grab here.
			if fmod(_time, 1.0) < 0.6:
				draw_arc(_out_port(link), 17.0, 0.0, TAU, 28, Paper.YELLOW, 3.5, true)


## Squares, circles and triangles travelling down the cable.
func _draw_data(path: PackedVector2Array) -> void:
	var length := 0.0
	for i in path.size() - 1:
		length += path[i].distance_to(path[i + 1])
	var count := int(length / 46.0) + 1
	for n in count:
		var left := fmod(_time * 70.0 + n * 46.0, maxf(length, 1.0))
		for i in path.size() - 1:
			var piece := path[i].distance_to(path[i + 1])
			if left > piece:
				left -= piece
				continue
			var at := path[i].move_toward(path[i + 1], left)
			if n % 3 == 0:
				draw_rect(Rect2(at - Vector2(6, 6), Vector2(12, 12)), Color.WHITE)
			elif n % 3 == 1:
				draw_circle(at, 7.0, Color.WHITE)
			else:
				draw_colored_polygon(PackedVector2Array([at + Vector2(0, -8), at + Vector2(8, 6), at + Vector2(-8, 6)]), Color.WHITE)
			break
