extends Button
class_name BattlePileButton

@export var is_discard := false
@onready var pile_label: Label = $PileLabel


func set_pile(label: String, count: int, _accent: Color) -> void:
	pile_label.text = "%s %d" % [label, maxi(0, count)]
	pile_label.add_theme_color_override("font_color", BattleTheme.INK)
	tooltip_text = "%s：%d 张" % [label, maxi(0, count)]


func _draw() -> void:
	var origin := Vector2(size.x * 0.5, size.y * 0.36)
	var ink := Color("6b5d4d") if disabled else Color("48372b")
	if is_discard:
		var diamond := PackedVector2Array([Vector2(-12, 0), Vector2(0, -6),
			Vector2(12, 0), Vector2(0, 6), Vector2(-12, 0)])
		draw_set_transform(origin)
		draw_polyline(diamond, ink, 1.5, true)
		for depth in [4, 8]:
			draw_polyline(PackedVector2Array([Vector2(-12, depth), Vector2(0, depth + 6),
				Vector2(12, depth)]), ink, 1.4, true)
	else:
		draw_set_transform(origin + Vector2(3, 0), 0.25)
		draw_rect(Rect2(-7, -10, 14, 20), ink, false, 1.4, true)
		draw_set_transform(origin + Vector2(-2, 1), -0.12)
		draw_rect(Rect2(-7, -10, 14, 20), Color("cbb596"))
		draw_rect(Rect2(-7, -10, 14, 20), ink, false, 1.5, true)
