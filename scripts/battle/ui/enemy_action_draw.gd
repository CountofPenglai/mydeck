extends BattleImpactDraw
class_name EnemyActionDraw

const AMBER := Color("ffbd4c")
const FLAME := Color("ff693a")
const STEEL := Color("aad8ff")
const GHOST := Color("72f5cc")
const DARK := Color("302023")


static func ground(v: BattleMapView, m: EnemyActionMotion) -> void:
	var center := v.map_to_screen(m.origin)
	var d := _pitch(v)
	var dt := m.age - m.contact
	var p := dt / (m.length - m.contact)
	match m.action:
		CardIds.ENEMY_SIEGE_EARTH:
			# 一格一条向外崩开的裂纹，只画本次实际铺土范围。
			for i in m.points.size():
				var at := v.map_to_screen(m.points[i])
				var t := (dt - center.distance_to(at) / d * 0.037) / 0.155
				if t < 0 or t >= 1:
					continue
				var axis := center.direction_to(at) * d
				var bend := axis.orthogonal() * (0.16 if i % 2 else -0.16)
				var path := PackedVector2Array([at - axis * 0.42, at - axis * 0.09 + bend, at + axis * 0.05, at + axis * 0.42 * sin(t * PI * 0.5)])
				v.draw_polyline(path, Color(DARK, 1.0 - t), 5.0, true)
				v.draw_polyline(path, Color(AMBER, 1.0 - t), 1.7, true)
			_ring(v, center, d * 1.3, p, AMBER)
		CardIds.ENEMY_SIEGE_SLAM:
			_ring(v, center, d * 2.22, p, FLAME)
			_ring(v, center, d * 1.45, p, AMBER)
		CardIds.ENEMY_SIEGE_DEFENSE:
			_ring(v, center, d * 0.73, p, STEEL)
		CardIds.ENEMY_SIEGE_ROLL, CardIds.ENEMY_SIEGE_SHOULDER, CardIds.ENEMY_SIEGE_CHASE, CardIds.ENEMY_RELIC_LANCE, CardIds.ENEMY_SPECTRAL_CHARGE:
			_wake(v, m, d)
		CardIds.ENEMY_SIEGE_FIRE, CardIds.ENEMY_SIEGE_FRAGMENT, CardIds.ENEMY_SIEGE_ESCAPE:
			_ring(v, v.map_to_screen(m.aim), d * 1.28, p, FLAME if m.action == CardIds.ENEMY_SIEGE_FIRE else AMBER)
		CardIds.ENEMY_SPECTRAL_RANK:
			for point in m.points:
				_ring(v, v.map_to_screen(point), d * 1.29, p, GHOST)
				_scatter(v, v.map_to_screen(point), d * 0.9, p, GHOST, 8)
		CardIds.ENEMY_SPECTRAL_DANCE:
			_ring(v, v.map_to_screen(m.aim), d * 0.68, m.age / m.length, GHOST)
			_ring(v, center, d * 0.75, p, GHOST)
		EnemyActionCue.WAKE, CardIds.ENEMY_RELIC_SWORD:
			_ring(v, center, d * 0.72, m.age / m.length, GHOST)


static func _wake(v: BattleMapView, m: EnemyActionMotion, d: float) -> void:
	var track := v.effect_player.figures.tracks.get(m.caster) as BattleFigureMotion.Track
	var spear := m.action == CardIds.ENEMY_RELIC_LANCE
	var ink := GHOST if spear or m.action == CardIds.ENEMY_SPECTRAL_CHARGE else (STEEL if m.action == CardIds.ENEMY_SIEGE_CHASE else AMBER)
	if m.landed and m.age >= m.contact:
		_ring(v, v.map_to_screen(m.caster.position), d * 0.86, (m.age - m.contact) / 0.15, ink)
		return
	if track == null or not track.walking() or track.delay > 0.0:
		return
	var head := v.map_to_screen(track.location(m.caster.position))
	var axis := v.map_to_screen(m.origin).direction_to(head)
	if axis.is_zero_approx():
		return
	var wing := axis.orthogonal() * Vector2(1, BattleTerrainRenderer3D.GROUND_Y_SCALE)
	var width := 1.08 if m.action in [CardIds.ENEMY_SIEGE_ROLL, CardIds.ENEMY_SPECTRAL_CHARGE] else 0.32
	var trail := minf(d * 1.76, head.distance_to(v.map_to_screen(m.origin)))
	if spear:
		head -= Vector2.DOWN * d * 0.34
	for side: float in [-1.0, 1.0]:
		var lead := head + wing * width * side * d
		_line(v, lead - axis * trail, lead, d * 0.042, ink, 0.78)
		_scatter(v, lead, d * 0.45, fmod(m.age * 8, 1.0), ink, 5)


static func in_front(v: BattleMapView, m: EnemyActionMotion) -> void:
	var d := _pitch(v)
	var origin := v.map_to_screen(m.origin)
	var aim := v.map_to_screen(m.aim)
	var body := origin + Vector2.UP * d * 0.41
	var axis := origin.direction_to(aim)
	var dt := m.age - m.contact
	var p := dt / (m.length - m.contact)
	match m.action:
		CardIds.ENEMY_SIEGE_BREACH, CardIds.ENEMY_SIEGE_RIGHT, CardIds.ENEMY_SIEGE_BLADE, CardIds.ENEMY_SIEGE_SHIELD, CardIds.ENEMY_SIEGE_LEFT:
			var bash := m.action in [CardIds.ENEMY_SIEGE_LEFT, CardIds.ENEMY_SIEGE_SHIELD]
			var reach := 1.69 if m.action == CardIds.ENEMY_SIEGE_BREACH else 1.24
			_sweep(v, body, m.origin.direction_to(m.aim), d * reach, (dt + 0.081) / 0.26, STEEL if bash else AMBER, bash)
		CardIds.ENEMY_SIEGE_HAND:
			if m.points.is_empty():
				_hook(v, body, axis, d, m.age / m.length, 1.25)
			for point in m.points:
				var delta := v.map_to_screen(point) - origin
				_hook(v, body, delta.normalized(), d, m.age / m.length, delta.length() / d)
		CardIds.ENEMY_SIEGE_THROAT:
			_sting(v, body, aim + Vector2.UP * d * 0.56, d, (dt + 0.057) / 0.19, AMBER)
		CardIds.ENEMY_SIEGE_SLAM:
			var anvil := origin + Vector2(0.8 if m.right else -0.8, -0.09) * d
			_sting(v, anvil - Vector2.DOWN * d, anvil, d, (dt + 0.062) / 0.21, FLAME)
			_scatter(v, anvil, d * 1.8, p, AMBER, 20)
		CardIds.ENEMY_SIEGE_CHASE:
			if m.landed:
				var start := v.map_to_screen(m.caster.position) + Vector2.UP * d * 0.42
				_sting(v, start, aim + Vector2.UP * d * 0.41, d, (dt + 0.047) / 0.17, STEEL)
				if m.follow:
					_sweep(v, start, m.caster.position.direction_to(m.aim), d, (dt - 0.056) / 0.19, AMBER, false)
		CardIds.ENEMY_SIEGE_ROLL, CardIds.ENEMY_SIEGE_SHOULDER:
			if m.landed:
				_scatter(v, v.map_to_screen(m.caster.position) + axis * d * 0.49, d, p, AMBER)
		CardIds.ENEMY_SIEGE_FIRE, CardIds.ENEMY_SIEGE_FRAGMENT, CardIds.ENEMY_SIEGE_ESCAPE:
			_bomb(v, m, origin, aim, d, p)
		CardIds.ENEMY_SPECTRAL_VOLLEY:
			var target := aim + Vector2.UP * d * 0.38
			_sting(v, body - Vector2.DOWN * d * 0.22, target, d * 1.36, (m.age - 0.089) / 0.192, GHOST)
		CardIds.ENEMY_SPECTRAL_ORDER:
			for pos in m.points:
				_command(v, body + Vector2.UP * d * 0.36, v.map_to_screen(pos) - Vector2.DOWN * d * 0.34, d, m.age / m.length)
		EnemyActionCue.PLACE:
			_command(v, v.map_to_screen(m.points[0]), aim, d, m.age / m.length)
		CardIds.ENEMY_RELIC_BOLT:
			_sting(v, body, aim + Vector2.UP * d * 0.39, d, (m.age - 0.09) / 0.184, GHOST)
		EnemyActionCue.RIPOSTE:
			_sweep(v, body, m.origin.direction_to(m.aim), d * 1.24, m.age / m.length, GHOST, false)


## 刃口在战斗平面上转过扇区，盾弧反向起笔，连舞的第二击沿新方向收口。
static func _sweep(v: BattleMapView, origin: Vector2, axis: Vector2, radius: float, p: float, color: Color, reverse: bool) -> void:
	if p <= 0 or p >= 1:
		return
	var head := smoothstep(0, 0.62, p)
	var tail := smoothstep(0.24, 1.0, p)
	var fade := 1.0 - smoothstep(0.58, 1, p)
	var edge := PackedVector2Array()
	var rim := PackedVector2Array()
	var inner := PackedVector2Array()
	var plane := Vector2(1, BattleTerrainRenderer3D.GROUND_Y_SCALE)
	for i in 23:
		var t := i / 22.0
		var theta := (lerpf(tail, head, t) - 0.5) * (2.08 if reverse else -2.08)
		var ray := axis.rotated(theta) * plane * radius
		edge.append(origin + ray)
		rim.append(origin + ray * 0.79)
		inner.append(origin + ray * (1.0 - 0.14 * sin(PI * t)))
	inner.reverse()
	if head - tail < 0.01:
		return
	v.draw_colored_polygon(edge + inner, Color(color, 0.54 * fade))
	v.draw_polyline(edge, Color(color, 0.34 * fade), 5, true)
	v.draw_polyline(edge, Color(LIGHT, fade), 2.0, true)
	v.draw_polyline(rim, Color(color, 0.72 * fade), 1.3, true)
	_star(v, edge[-1], radius * 0.115, color, fade)


static func _command(v: BattleMapView, start: Vector2, end: Vector2, d: float, p: float) -> void:
	var path := PackedVector2Array()
	for i in 11:
		var t := lerpf(smoothstep(0.36, 1.0, p), smoothstep(0, 0.71, p), i * 0.1)
		path.append(start.lerp(end, t) + Vector2.UP * d * sin(t * PI) * 0.6)
	var alpha := sin(p * PI)
	v.draw_polyline(path, Color(GHOST, alpha * 0.25), 6, true)
	v.draw_polyline(path, Color(GHOST, alpha), 1.8, true)
	_star(v, path[-1], d * 0.22, GHOST, alpha)


static func _hook(v: BattleMapView, origin: Vector2, axis: Vector2, d: float, p: float, distance: float) -> void:
	var reach := distance * smoothstep(0.0, 0.41, p) * (1.0 - smoothstep(0.46, 0.98, p))
	if reach < 0.06:
		return
	var tip := origin + axis * d * reach
	var crossbar := axis.orthogonal() * d * 0.22
	_line(v, origin + axis * d * 0.4, tip, d * 0.03, AMBER, sin(PI * p))
	for side: float in [-1.0, 1.0]:
		var corner := tip + crossbar * side - axis * d * 0.08
		_line(v, tip, corner, d * 0.04, AMBER, sin(PI * p))
		_line(v, corner, corner - axis * d * 0.17 - crossbar * side * 0.28, d * 0.034, AMBER, sin(PI * p))


static func _sting(v: BattleMapView, from: Vector2, to: Vector2, d: float, p: float, color: Color) -> void:
	if p <= 0 or p >= 1:
		return
	var axis := from.direction_to(to)
	var tip := from.lerp(to, minf(1.0, p * 1.42))
	var wing := axis.orthogonal() * d * 0.065
	var alpha := 1.0 - smoothstep(0.75, 1.0, p)
	_line(v, from.lerp(to, p * p), tip, d * 0.05, color, alpha)
	var heel := tip - axis * d * 0.16
	v.draw_colored_polygon(PackedVector2Array([tip, heel + wing, heel - wing]), Color(LIGHT, alpha))
	if p >= 0.7:
		_star(v, tip, d * 0.25, color, alpha)


static func _bomb(v: BattleMapView, m: EnemyActionMotion, start: Vector2, end: Vector2, d: float, p: float) -> void:
	if p < 0:
		if m.action == CardIds.ENEMY_SIEGE_ESCAPE or m.age < EnemyActionMotion.RELEASE:
			return
		var t := (m.age - EnemyActionMotion.RELEASE) / (m.contact - EnemyActionMotion.RELEASE)
		# 动作格中抛勺口相对脚点为 (-136,-122)，弹体从空勺前端脱离。
		start += Vector2(0.79 if m.right else -0.79, -0.71) * d
		var height := minf(1.32 * d, start.distance_to(end) * 0.32)
		var tail := PackedVector2Array()
		for i in 9:
			var t0 := maxf(0, t - (8 - i) * 0.027)
			tail.append(start.lerp(end, t0) + Vector2.UP * (height * 4.0 * t0 * (1.0 - t0)))
		v.draw_polyline(tail, Color(AMBER, 0.47), 3.5, true)
		var at := tail[-1]
		v.draw_circle(at, d * 0.104, LIGHT, true, -1, true)
		v.draw_circle(at, d * 0.084, DARK, true, -1, true)
		_star(v, at - Vector2.ONE * d * 0.081, d * 0.09, FLAME, 1.0)
		return
	var fire := m.action == CardIds.ENEMY_SIEGE_FIRE
	var ink := FLAME if fire else STEEL
	var center := end - Vector2.DOWN * d * 0.13
	_scatter(v, center, d * 1.69, p, ink, 17)
	_star(v, center, d * (0.76 - p), AMBER, 1.0 - p)
	for i in 8:
		var axis := Vector2.from_angle(2.4 * i)
		var position := center + d * (axis * p * 0.85 + Vector2.UP * 0.31 * sin(PI * p))
		if fire:
			v.draw_circle(position, d * 0.27 * (1.0 - p), Color(FLAME, 0.56 * (1.0 - p)), true, -1, true)
			_star(v, position, d * (1.0 - p) * 0.18, AMBER, 1.0 - p)
		else:
			_line(v, position, position + axis * d * 0.22, d * 0.047, ink, 1.0 - p)


## 遗兵是刚体。以武器自身为旋转中心，弩的后坐与残剑的旋切都不牵动脚点或选取。
static func relic(v: BattleMapView, m: EnemyActionMotion, foot: Vector2, size: float, tint: Color) -> void:
	var p := m.age / m.length
	var texture := m.caster.get_battle_texture()
	var center := foot - Vector2.DOWN * size * 0.34
	var axis := v.map_to_screen(m.origin).direction_to(v.map_to_screen(m.aim))
	var angle := 0.0
	var flip := -1.0 if m.right else 1.0
	match m.action:
		EnemyActionCue.WAKE:
			center.y += (1.0 - smoothstep(0, 0.73, p)) * size * 0.23
			angle = (1.0 - p) * 1.5 * flip
			tint.a *= smoothstep(0.0, 0.29, p)
		CardIds.ENEMY_RELIC_SWORD:
			angle = -sin(PI * p) * 0.86 * flip
			center.y -= sin(PI * p) * size * 0.18
		EnemyActionCue.RIPOSTE:
			flip = 1.0
			angle = axis.angle() + PI * 0.25 + (smoothstep(0.0, 0.66, p) - 0.5) * 2.48
			center += axis * sin(p * PI) * size * 0.66
		_:
			flip = 1.0
			angle = axis.angle() + PI * 0.75
			if m.action == CardIds.ENEMY_RELIC_BOLT:
				center -= axis * size * 0.17 * sin(PI * clampf((m.age - 0.09) / 0.19, 0, 1))
			else:
				center += axis * size * 0.28 * sin(PI * p)
	if not m.caster.is_alive():
		tint.a *= 1.0 - smoothstep(0.64, 1.0, p)
	var dst := Rect2(-Vector2.ONE * size * 0.5, Vector2.ONE * size)
	v.draw_circle(center, size * 0.28, Color(GHOST, 0.22 * sin(PI * p)))
	BattleFigureDraw.paint(v, texture, dst, Rect2(Vector2.ZERO, texture.get_size()), center, size, flip, tint, angle)
