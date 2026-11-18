extends ProgressBar

# The brass setting stays full width as the enamel recedes with the unit's health.
func _draw() -> void:
	var well := Rect2(Vector2(3, 2), size - Vector2(6, 4))
	if not well.has_area():
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color("62482d"))
	draw_rect(Rect2(Vector2.ONE, size - Vector2(2, 2)), Color("b89a60"))
	draw_rect(well, Color("302d25"))
	var fill_width := roundf(well.size.x * ratio)
	if fill_width > 0:
		draw_rect(Rect2(well.position, Vector2(fill_width, well.size.y)), Color("345b42"))
		draw_rect(Rect2(well.position, Vector2(fill_width, 1)), Color("9eb18a"))
		draw_rect(Rect2(well.position + Vector2.DOWN, Vector2(fill_width, 1)), Color("698f63"))
	for quarter in range(1, 4):
		var x := roundf(well.position.x + well.size.x * quarter / 4.0)
		draw_line(Vector2(x, size.y - 3), Vector2(x, size.y - 1), Color("ac966a"))
