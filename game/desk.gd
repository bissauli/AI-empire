class_name Desk
extends Control
## The wooden bench under everything, drawn once: planks, grain, knots and old coffee rings.


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func _draw() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var plank := 96.0
	for row in int(size.y / plank) + 1:
		var top := row * plank
		var wood := Color("4a3426").lightened(rng.randf_range(-0.04, 0.05))
		draw_rect(Rect2(0, top, size.x, plank), wood)
		for i in 90:
			var at := Vector2(rng.randf() * size.x, top + rng.randf() * plank)
			var tone := wood.darkened(0.22) if rng.randf() < 0.65 else wood.lightened(0.09)
			draw_rect(Rect2(at.floor(), Vector2(rng.randf_range(24, 190), 2)), Color(tone, 0.75))
		var knot := Vector2(rng.randf() * size.x, top + rng.randf_range(24, plank - 24))
		for ring in 4:
			draw_arc(knot, 4.0 + ring * 4.0, 0, TAU, 20, Color(wood.darkened(0.35), 0.8 - ring * 0.18), 2.0)
		draw_rect(Rect2(0, top, size.x, 3), Color("21150f"))
		var seam := rng.randf() * size.x
		draw_rect(Rect2(seam, top, 3, plank), Color("21150f"))
		for nail: float in [-12.0, 15.0]:
			draw_rect(Rect2(seam + nail, top + 14, 5, 5), Color("8d8478"))
			draw_rect(Rect2(seam + nail, top + plank - 18, 5, 5), Color("8d8478"))
	for i in 3:
		var stain := Vector2(rng.randf_range(0.1, 0.9) * size.x, rng.randf_range(0.2, 0.9) * size.y)
		var radius := rng.randf_range(34, 46)
		draw_circle(stain, radius, Color(0.13, 0.07, 0.03, 0.07))
		draw_arc(stain, radius, 0, TAU, 48, Color(0.13, 0.07, 0.03, 0.2), 3.0)
	# Lamp light falls off towards the edges.
	for i in 14:
		draw_rect(Rect2(Vector2.ZERO, size).grow(-i * 6.0), Color(0, 0, 0, 0.035), false, 7.0)
