extends RefCounted
class_name BattleStrikeDraw

# 归一化轨迹逐段生成：未到达的刀痕根本不提交绘制，避免整张图同时淡入。
# 绘制只读取实例创建时确定的方向；几何和重绘不访问任何随机源。
const SEGMENTS := 24
const SLASH_SEGMENTS := 48
const REVEAL_END := 0.42


static func trace_points(motion: int, progress: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	if progress <= 0.0 or progress >= 1.0:
		return points
	var head := clampf(progress / REVEAL_END, 0.0, 1.0)
	var tail := clampf((progress - 0.68) / 0.32, 0.0, 1.0)
	if head <= tail:
		return points
	var sample_count := SLASH_SEGMENTS if motion == BattleStrikeFeedback.Motion.SLASH else SEGMENTS
	var steps := maxi(1, ceili((head - tail) * sample_count))
	for index in steps + 1:
		var t := lerpf(tail, head, float(index) / steps)
		match motion:
			BattleStrikeFeedback.Motion.SLASH:
				# 椭圆上半弧保持连续曲率，两端自然转向；避免线性横移叠加正弦形成尖拱。
				var angle := lerpf(PI, TAU, t)
				points.append(Vector2(cos(angle) * 1.55, sin(angle) * 1.15 + 0.3))
			BattleStrikeFeedback.Motion.THRUST:
				points.append(Vector2(lerpf(-1.85, 1.15, t), 0.0))
			_:
				points.append(Vector2(lerpf(-1.35, 0.12, t), 0.0))
	return points


static func draw(canvas: CanvasItem, motion: int, center: Vector2, direction: Vector2, radius: float, progress: float, color: Color, alpha: float, count: int = 1) -> void:
	if progress <= 0.0 or progress >= 1.0:
		return
	canvas.draw_set_transform(center, direction.angle(), Vector2.ONE * radius)
	var points := trace_points(motion, progress)
	var width := 0.18 if motion == BattleStrikeFeedback.Motion.SLASH else 0.09
	if motion == BattleStrikeFeedback.Motion.IMPACT:
		width = 0.28
	_ribbon(canvas, points, width, color, alpha, radius)
	match motion:
		BattleStrikeFeedback.Motion.SLASH:
			# 浅色刃口和两条错开的干笔残痕，共享同一生长方向。
			for index in 2:
				var echo := trace_points(motion, maxf(0.0, progress - 0.035 * (index + 1)))
				for point_index in echo.size():
					echo[point_index] = echo[point_index] * (0.87 - index * 0.1) + Vector2(0.03, 0.21 + index * 0.18)
				if echo.size() > 1:
					canvas.draw_polyline(echo, Color(color, alpha * (0.36 if index == 0 else 0.19)), 1.15 / radius, true)
			if count > 1:
				canvas.draw_set_transform(center, direction.angle() + 0.35, Vector2.ONE * radius * 0.86)
				_ribbon(canvas, points, width * 0.6, color, alpha * 0.42, radius)
		BattleStrikeFeedback.Motion.IMPACT:
			_impact(canvas, progress, color, alpha, radius)
		BattleStrikeFeedback.Motion.THRUST:
			if progress > 0.22:
				var spread := clampf((progress - 0.22) / 0.5, 0.0, 1.0)
				for sign_value in [-1.0, 1.0]:
					var start := Vector2(0.18, sign_value * (0.1 + spread * 0.45))
					canvas.draw_line(start, start + Vector2(-0.35 * (1.0 - spread), sign_value * 0.18), Color(color, alpha * 0.8), 1.5 / radius, true)
	canvas.draw_set_transform(Vector2.ZERO)


static func _ribbon(canvas: CanvasItem, points: PackedVector2Array, width: float, color: Color, alpha: float, radius: float) -> void:
	if points.size() < 2:
		return
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for index in points.size():
		var tangent := points[mini(index + 1, points.size() - 1)] - points[maxi(0, index - 1)]
		var normal := Vector2(-tangent.y, tangent.x).normalized()
		var t := float(index) / (points.size() - 1)
		var taper := pow(sin(PI * t), 0.7)
		left.append(points[index] + normal * width * taper)
		right.append(points[index] - normal * width * taper * 0.6)
	# 两端只保留一个顶点，避免重复顶点／退化三角形。
	var polygon := left.duplicate()
	for index in range(right.size() - 2, 0, -1):
		polygon.append(right[index])
	if polygon.size() >= 3:
		canvas.draw_colored_polygon(polygon, Color(color, alpha * 0.88))
		canvas.draw_polyline(polygon + PackedVector2Array([polygon[0]]), Color(color, alpha * 0.65), 0.8 / radius, true)
	canvas.draw_polyline(points, Color(color.lightened(0.35), alpha), 1.3 / radius, true)


static func _impact(canvas: CanvasItem, progress: float, color: Color, alpha: float, radius: float) -> void:
	var burst := clampf((progress - 0.18) / 0.64, 0.0, 1.0)
	if burst <= 0.0:
		return
	var ring_radius := lerpf(0.2, 1.0, burst)
	for index in 7:
		var angle := index * TAU / 7.0 + 0.19
		var direction := Vector2.from_angle(angle)
		var side := Vector2(-direction.y, direction.x)
		var start := direction * ring_radius
		var length := (0.38 + 0.12 * sin(index * 2.4)) * (1.0 - burst)
		canvas.draw_colored_polygon(PackedVector2Array([start - side * 0.065, start + direction * length, start + side * 0.065]), Color(color, alpha * 0.85))
		var arc := PackedVector2Array()
		for step in 4:
			arc.append(Vector2.from_angle(angle + step * 0.13) * ring_radius)
		canvas.draw_polyline(arc, Color(color, alpha * 0.55), 1.5 / radius, true)
