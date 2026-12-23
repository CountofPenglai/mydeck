extends Control

## Upper half of a weathered sun seal, with a continuous horizon.
const GOLD := MenuTheme.ACCENT


func _ready() -> void:
	custom_minimum_size.y = 70
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var p := Vector2(size.x / 2, 53)
	for r in [22, 27, 40]:
		draw_arc(p, r, PI, TAU, 56, Color(GOLD, 0.5 if r == 40 else 1.0), 1.0, true)
	for i in range(1, 32):
		var d := Vector2.LEFT.rotated(i * PI / 32)
		var length := 51 if i == 16 else (44 if i % 4 == 0 else (36 if i % 2 == 0 else 32))
		draw_line(p + d * 29, p + d * length, GOLD, 1.5 if i % 4 == 0 else 1.0, true)
	for y in range(0, 19, 3):
		var half := sqrt(380 - y * y)
		draw_line(p + Vector2(-half, -y), p + Vector2(half, -y), GOLD, 1.8, true)
	for direction in [-1, 1]:
		for tick in [61, 72, 123]:
			var center := p + Vector2(direction * tick, 0)
			var radius := 4.5 if tick == 72 else 2.5
			draw_colored_polygon([center + Vector2.UP * radius, center + Vector2.RIGHT * radius,
				center + Vector2.DOWN * radius, center + Vector2.LEFT * radius], GOLD)
		draw_line(p, p + Vector2(145 * direction, 0), GOLD, 1.2, true)
		draw_line(p + Vector2(36 * direction, 4), p + Vector2(55 * direction, 4), GOLD, 1.0)
	for i in 3:
		var w := 26 - i * 8
		draw_line(p + Vector2(-w, 4 + i * 4), p + Vector2(w, 4 + i * 4), GOLD)
