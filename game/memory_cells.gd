class_name MemoryCells
extends Control
## The AI's memory as a tray of slots: one lights up for every sentence it holds.

var used := 0
var total := 30


func show_use(p_used: int, p_total: int) -> void:
	if p_used != used or p_total != total:
		used = p_used
		total = p_total
		queue_redraw()


func _draw() -> void:
	var columns := 10 if total <= 30 else 25
	var rows := ceili(total / float(columns))
	var cell := Vector2(size.x / columns, minf(size.y / rows, 22.0))
	for i in total:
		var at := Vector2(i % columns, i / columns) * cell
		var box := Rect2(at.floor() + Vector2(2, 2), (cell - Vector2(4, 4)).floor())
		draw_rect(box, Paper.YELLOW if i < used else Color(Paper.INK, 0.10))
		if i < used:
			draw_rect(Rect2(box.position, Vector2(box.size.x, 3)), Color(1, 1, 1, 0.55))
		draw_rect(box, Color(Paper.INK, 0.35), false, 1.0)
