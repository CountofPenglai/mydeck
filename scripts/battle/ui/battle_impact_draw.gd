extends RefCounted
class_name BattleImpactDraw

## 地面效果与棋盘共用投影。光线、火星与碎屑由动作进度确定。
const LIGHT := Color("fff5c1")


static func _pitch(v: BattleMapView) -> float:
	return v.controller.map_data.hex_size * BattleHexGrid.SQRT_THREE * v.view_zoom


static func _line(v: BattleMapView, a: Vector2, b: Vector2, width: float, ink: Color, alpha: float) -> void:
	v.draw_line(a, b, Color(ink, alpha * 0.16), width * 3.3, true)
	v.draw_line(a, b, Color(ink, alpha * 0.80), width * 1.6, true)
	v.draw_line(a, b, Color(LIGHT, alpha), maxf(0.88, width * 0.57), true)


static func _star(v: BattleMapView, at: Vector2, radius: float, ink: Color, alpha: float) -> void:
	if radius < 0.1 or alpha <= 0.0: return
	v.draw_circle(at, radius * 0.54, Color(ink, 0.19 * alpha))
	for i in 4:
		var axis := Vector2.from_angle(i * PI * 0.5)
		var wing := axis.orthogonal() * radius * 0.19
		v.draw_colored_polygon(PackedVector2Array([at + wing, at + axis * radius, at - wing]), Color(LIGHT, alpha))


static func _ring(v: BattleMapView, center: Vector2, radius: float, p: float, color: Color) -> void:
	if p < 0.0 or p >= 1.0: return
	var r := radius * (0.06 + 0.94 * (1.0 - pow(1.0 - p, 2)))
	var alpha := 1.0 - p
	v.draw_set_transform(center, 0, Vector2(1, BattleTerrainRenderer3D.GROUND_Y_SCALE))
	v.draw_circle(Vector2.ZERO, r, Color(color, 0.15 * alpha))
	v.draw_arc(Vector2.ZERO, r, 0, TAU, 54, Color(color, 0.57 * alpha), 4.8, true)
	v.draw_arc(Vector2.ZERO, r, 0, TAU, 54, Color(LIGHT, alpha), 1.7, true)
	v.draw_arc(Vector2.ZERO, r * 0.82, 0, TAU, 54, Color(color, alpha), 1.1, true)
	v.draw_set_transform(Vector2.ZERO)


static func _scatter(v: BattleMapView, pos: Vector2, radius: float, p: float, ink: Color, count := 13) -> void:
	if p <= 0.0 or p >= 1.0: return
	for i in count:
		var axis := Vector2.from_angle(i * 2.4) * Vector2(1.0, 0.54)
		var vel := 0.54 + float((i * 7) % 9) * 0.061
		var tip := pos + radius * (axis * p * vel - Vector2.DOWN * sin(PI * p) * (0.18 + (i % 3) * 0.08))
		v.draw_line(tip, tip - axis * (1.0 - p) * 0.12 * radius, Color(LIGHT if i % 3 else ink, 1.0 - p), 1.8, true)
