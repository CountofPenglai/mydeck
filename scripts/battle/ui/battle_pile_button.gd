extends Button
class_name BattlePileButton

@export var is_discard := false
@onready var pile_label: Label = $PileLabel


func set_pile(label: String, count: int, _accent: Color) -> void:
	pile_label.text = "%s  %d" % [label, maxi(0, count)]
	pile_label.add_theme_color_override("font_color", Color("ffe8bd"))
	pile_label.add_theme_font_size_override("font_size", 15)
	tooltip_text = "%s · %d 张" % [label, maxi(0, count)]
	queue_redraw()


func _draw() -> void:
	var center := (size * Vector2(0.5, 0.37)).round()
	var gold := Color("ffdd88") if is_hovered() else Color("e4ba76")
	if disabled: gold = gold.darkened(0.32)
	for i in range(2, -1, -1):
		var dir := 1 if is_discard else -1
		draw_set_transform(center + Vector2(dir * (i - 1) * 4, i * 2), dir * (i - 1) * 0.125)
		if i == 0:
			draw_rect(Rect2(-15, -21, 30, 42), Color("4a3847") if is_discard else Color("245052"))
		else:
			draw_rect(Rect2(-15, -21, 30, 42), Color("152528"))
		draw_rect(Rect2(-15, -21, 30, 42), gold, false, 1.3, true)
	draw_rect(Rect2(-12, -18, 24, 36), Color(gold, .66), false, 1, true)
	if is_discard:
		for h in [-5, 0, 5]:
			var wave := PackedVector2Array()
			for x in 19:
				wave.append(Vector2(x - 9, h + sin(float(x) * .35 + PI) * 2.1))
			draw_polyline(wave, gold, 1.6, true)
	else:
		draw_circle(Vector2.ZERO, 5, gold, true, -1, true)
		for ray in 12:
			var axis := Vector2.from_angle(TAU * ray / 12.0)
			draw_line(axis * 6.8, axis * (11 if ray % 3 == 0 else 9), gold, 1.4, true)
	draw_set_transform(Vector2.ZERO)
