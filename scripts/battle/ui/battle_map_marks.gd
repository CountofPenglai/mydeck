extends RefCounted
class_name BattleMapMarks

## 战场上的小图形使用屏幕像素，不随地面投影压扁。符号和颜色同时区分仇恨、锁定与选择。
const CLOTH := preload("res://assets/art/ui/battle_hud/bookcloth.png")
const INK := Color("102124")
const GOLD := Color("d1ae70")
const PAPER := Color("fff0ce")
const WALK := Color("91d4e7")
const THREAT := Color("96e4ea")
const LOCK := Color("ff7862")
const TRACKING := Color("68baff")
const HIGHLIGHT := Color("ffda59")
const AIM := Color("a1ffe2")
const STEP := EnemyIntentCategory.Type


static func plaque(canvas: CanvasItem, rect: Rect2, edge: Color = GOLD) -> void:
	var p := rect.position.round()
	var x := Vector2.RIGHT * rect.size.x
	var y := Vector2.DOWN * rect.size.y
	var a := Vector2(4, 0)
	var b := Vector2(0, 4)
	var rim := PackedVector2Array([p + a, p + x - a, p + x + b, p + x + y - b, p + x + y - a, p + y + a, p + y - b, p + b])
	canvas.draw_colored_polygon(rim, INK)
	canvas.draw_texture_rect(CLOTH, rect.grow(-2), true, Color(0.36, 0.68, 0.88, 0.38))
	rim.append(rim[0])
	canvas.draw_polyline(rim, Color("0b171ac2"), 3.0, true)
	canvas.draw_polyline(rim, edge, 1.0, true)
	canvas.draw_line(p + a + Vector2.DOWN * 2, p + x - a + Vector2.DOWN * 2, Color(edge, 0.22))


## Only the four base elements are returned by get_readable_elements().
static func element(canvas: CanvasItem, p: Vector2, kind: int, r: float) -> void:
	var x := Vector2.RIGHT * r
	var y := Vector2.DOWN * r
	canvas.draw_circle(p, r, INK, true, -1, true)
	match kind:
		BattleSurfaceState.Element.FIRE:
			canvas.draw_colored_polygon([p - x * 0.62, p - x * 0.3 - y * 0.29,
				p - x * 0.25 - y * 0.93, p + x * 0.31 - y * 0.21, p + x * 0.58 - y * 0.41,
				p + x * 0.65 + y * 0.24, p + y * 0.83, p - x * 0.55 + y * 0.43], Color("ff7946"))
			canvas.draw_circle(p + y * 0.32, r * 0.28, Color("ffde80"), true, -1, true)
		BattleSurfaceState.Element.WATER:
			var base := p + y * 0.22
			canvas.draw_colored_polygon([p - y * 0.86, p + x * 0.53, p - x * 0.53], Color("70caff"))
			canvas.draw_circle(base, r * 0.57, Color("70caff"), true, -1, true)
			canvas.draw_circle(base - x * 0.22, r * 0.15, PAPER, true, -1, true)
		BattleSurfaceState.Element.EARTH:
			canvas.draw_colored_polygon([p - y * 0.81, p + x * 0.8 + y * 0.5,
				p - x * 0.8 + y * 0.5], Color("afce6d"))
			canvas.draw_line(p - x * 0.28, p + x * 0.28, INK, r * 0.2, true)
		BattleSurfaceState.Element.AIR:
			canvas.draw_line(p - x * 0.72 - y * 0.09, p + x * 0.29 - y * 0.09, PAPER, r * 0.26, true)
			canvas.draw_arc(p + x * 0.29 - y * 0.37, r * 0.28, -PI, PI * 0.5, 10, PAPER, r * 0.26, true)
			canvas.draw_line(p - x * 0.46 + y * 0.42, p + x * 0.45 + y * 0.42, PAPER, r * 0.24, true)


static func eye(canvas: CanvasItem, p: Vector2, color := THREAT, crossed := false) -> void:
	canvas.draw_colored_polygon(PackedVector2Array([
		p + Vector2(-9, 0), p + Vector2(-4, -4), p + Vector2(1, -5), p + Vector2(5, -4),
		p + Vector2(9, 0), p + Vector2(4, 4), p + Vector2(-1, 5), p + Vector2(-5, 4)]), color)
	canvas.draw_circle(p, 3.8, INK, true, -1.0, true)
	canvas.draw_circle(p, 1.6, color, true, -1.0, true)
	if crossed:
		var slash := Vector2(7, -7)
		canvas.draw_line(p - slash, p + slash, INK, 4, true)
		canvas.draw_line(p - slash, p + slash, color, 1.8, true)


static func padlock(canvas: CanvasItem, p: Vector2, color := LOCK) -> void:
	canvas.draw_arc(p + Vector2(0, -2), 4, PI, TAU, 16, color, 2, true)
	canvas.draw_rect(Rect2(p - Vector2(6, 2), Vector2(12, 9)), color)
	canvas.draw_circle(p + Vector2(0, 1), 1.6, INK)
	canvas.draw_line(p + Vector2(0, 2), p + Vector2(0, 5), INK, 1.6)


static func fixed_area(canvas: CanvasItem, p: Vector2) -> void:
	var rim := PackedVector2Array()
	for i in 7:
		rim.append(p + Vector2.from_angle(i * TAU / 6 - PI / 2) * 8)
	canvas.draw_polyline(rim, LOCK, 1.6, true)
	canvas.draw_line(p - Vector2(4, 0), p + Vector2(4, 0), LOCK, 1.6, true)
	canvas.draw_line(p - Vector2(0, 4), p + Vector2(0, 4), LOCK, 1.6, true)


static func shield(canvas: CanvasItem, p: Vector2, scale := 1.0) -> void:
	var x := Vector2.RIGHT * scale
	var y := Vector2.DOWN * scale
	canvas.draw_colored_polygon(PackedVector2Array([p - y * 8, p + x * 7 - y * 6, p + x * 6 + y * 3,
		p + y * 8, p - x * 6 + y * 3, p - x * 7 - y * 6]), Color("bddde9"))
	canvas.draw_colored_polygon(PackedVector2Array([p - y * 5, p + x * 5 - y * 4, p + x * 4 + y * 2, p + y * 5]), Color("507c93"))


static func cards(canvas: CanvasItem, p: Vector2) -> void:
	canvas.draw_rect(Rect2(p - Vector2(5, 6), Vector2(8, 10)), GOLD)
	canvas.draw_rect(Rect2(p - Vector2(3, 4), Vector2(9, 11)), INK)
	canvas.draw_rect(Rect2(p - Vector2(2, 3), Vector2(7, 9)), PAPER)
	canvas.draw_rect(Rect2(p + Vector2(0, 0), Vector2(3, 3)), Color("916438"))


## 足印表示尚可自主走的格数，双箭头只跟随含位移的招式。
static func footprints(canvas: CanvasItem, p: Vector2, color := WALK, scale := 1.0) -> void:
	for side: int in [-1, 1]:
		var origin := p + Vector2(4.0 * side, -2.8 * side) * scale
		var x := Vector2.RIGHT.rotated(side * 0.21) * scale
		var y := x.orthogonal()
		canvas.draw_colored_polygon([origin - x * 3 - y * 3, origin - x * 2 - y * 6,
			origin + x * 2 - y * 6, origin + x * 3 - y * 3, origin + x * 2 + y,
			origin - x * 2 + y], color)
		canvas.draw_line(origin + y * 4.1 - x * 2, origin + y * 4.1 + x * 2, color, 3 * scale, true)


static func advance(canvas: CanvasItem, p: Vector2, scale := 1.0) -> void:
	for n: int in [-3, 3]:
		var mid := p + Vector2.RIGHT * n * scale
		canvas.draw_polyline([mid + Vector2(-2, -5) * scale, mid + Vector2(2, 0) * scale,
			mid + Vector2(-2, 5) * scale], WALK, 2.2 * scale, true)


## 冲锋用带速度线的横向枪锋，与普通攻击的斜剑、行走的蓝箭头区分。
static func charge(canvas: CanvasItem, p: Vector2, scale := 1.0) -> void:
	var x := Vector2.RIGHT * scale
	var y := Vector2.DOWN * scale
	for i: int in [-1, 1]:
		var edge := p + y * i * 4
		canvas.draw_line(edge - x * 8, edge - x * 4, GOLD, 1.4 * scale, true)
	canvas.draw_line(p - x * 10, p + x * 6, PAPER, 1.8 * scale, true)
	var tip := p + x * 10
	var spine := p + x * 2
	var top := p - x * 3 - y * 8
	var bottom := p - x * 3 + y * 8
	canvas.draw_colored_polygon([top, tip, spine], Color("ffca78"))
	canvas.draw_colored_polygon([bottom, tip, spine], LOCK)
	canvas.draw_line(top, tip, PAPER, 1.15 * scale, true)
	canvas.draw_line(bottom, tip, Color("ff8e57"), 1.1 * scale, true)


static func step(canvas: CanvasItem, p: Vector2, category: int) -> void:
	var x := Vector2.RIGHT
	var y := Vector2.DOWN
	match category:
		STEP.ATTACK, STEP.HARVEST:
			# 斜刃、护手与剑首。收割另有血滴。
			var d := x - y
			var h := x + y
			canvas.draw_colored_polygon(PackedVector2Array([p + d * 8, p + d * 4 + h * 2, p - d * 3 + h * 2,
				p - d * 3 - h * 2, p + d * 4 - h * 2]), LOCK)
			canvas.draw_line(p - d * 3, p + d * 6, Color("ffd3a9"), 1.1, true)
			canvas.draw_line(p - d * 3 - h * 3, p - d * 3 + h * 3, GOLD, 2.2, true)
			canvas.draw_line(p - d * 4, p - d * 7, PAPER, 2, true)
			canvas.draw_circle(p - d * 7, 1.8, GOLD)
			if category == STEP.HARVEST:
				canvas.draw_circle(p + Vector2(5, 6), 2.5, LOCK)
		STEP.DEFEND:
			shield(canvas, p)
		STEP.UTILITY:
			var glow := Color("a0ebbb")
			canvas.draw_colored_polygon(PackedVector2Array([p - y * 9, p + x * 2 - y * 2, p + x * 8, p + x * 2 + y * 2,
				p + y * 9, p - x * 2 + y * 2, p - x * 8, p - x * 2 - y * 2]), glow)
			canvas.draw_circle(p + Vector2(6, -6), 1.6, PAPER)
			canvas.draw_circle(p - Vector2(6, -6), 1.6, PAPER)
		STEP.CURSE:
			canvas.draw_circle(p, 7.5, Color("e3adee"), true, -1.0, true)
			canvas.draw_circle(p + Vector2(3, -3), 6.0, INK, true, -1.0, true)
			canvas.draw_circle(p + Vector2(4, -3), 2.0, PAPER)
		STEP.APPROACH, STEP.RETREAT:
			var d := x if category == STEP.APPROACH else -x
			for offset in [-4, 3]:
				var tip: Vector2 = p + d * offset
				canvas.draw_polyline(PackedVector2Array([tip - d * 3 - y * 6, tip + d * 3, tip - d * 3 + y * 6]), PAPER, 2.5, true)
		_:
			for offset in [-5, 0, 5]:
				canvas.draw_circle(p + Vector2(offset, 0), 1.6, GOLD)


static func cameo(canvas: Control, p: Vector2, target: Variant, color: Color) -> void:
	if target is BattleUnitState:
		UnitPortraitToken.draw_token(canvas, target, p, 9.0, color, false, false)
		return
	# 物件采用折面晶石，与圆形人物头像区分。
	var diamond := PackedVector2Array([p + Vector2(0, -9), p + Vector2(8, 0),
		p + Vector2(0, 9), p + Vector2(-8, 0)])
	canvas.draw_colored_polygon(diamond, color)
	canvas.draw_colored_polygon(PackedVector2Array([diamond[0], p, diamond[3]]), PAPER)
	canvas.draw_colored_polygon(PackedVector2Array([diamond[1], diamond[2], p]), Color("326e72"))


static func crosshair(canvas: CanvasItem, p: Vector2, radius: float, color: Color) -> void:
	for quadrant in 4:
		var angle := quadrant * PI * 0.5 + PI * 0.25
		var d := Vector2.from_angle(angle)
		var h := d.orthogonal()
		var tip := p + d * radius
		canvas.draw_arc(p, radius, angle - 0.37, angle + 0.37, 14, INK, 4.5, true)
		canvas.draw_arc(p, radius, angle - 0.37, angle + 0.37, 14, color, 2.5, true)
		canvas.draw_colored_polygon(PackedVector2Array([tip - d * 2, tip + d * 5 + h * 3, tip + d * 5 - h * 3]), color)
