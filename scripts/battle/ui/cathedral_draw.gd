extends RefCounted
class_name CathedralDraw

## 武器轨迹与徽记在屏幕空间描绘。地面波纹、剑路和落点共用战场投影。
const GOLD := Color("ffca66")
const LIGHT := Color("fff5c1")
const RUST := Color("f15a44")
const INK := Color("1e1822")
const BADGE := [Color("ffcd68"), Color("9ce4dc"), Color("bbd6ff"), Color("f88e72")]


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


## 同一组圣徽用于廊柱、神谕与复起。深色底座让不同的轮廓在暖石上也清楚。
static func badge(v: BattleMapView, center: Vector2, index: int, radius: float, alpha := 1.0, broken := false) -> void:
	var tint: Color = RUST if broken else BADGE[index]
	var mark := Color(tint, alpha)
	v.draw_circle(center, radius, Color(INK, alpha * 0.94), true, -1, true)
	v.draw_arc(center, radius, 0, TAU, 24, Color(tint, alpha * 0.94), 1.4, true)
	v.draw_set_transform(center, 0.0, Vector2.ONE * radius)
	match index:
		0:
			v.draw_colored_polygon(PackedVector2Array([Vector2(0,-.78),Vector2(.14,-.43),Vector2(.09,.19),Vector2(-.09,.19),Vector2(-.14,-.43)]), mark)
			v.draw_line(Vector2(-.43,.22),Vector2(.43,.22),mark,.16,true)
			v.draw_line(Vector2(0,.19),Vector2(0,.65),mark,.18,true)
		1:
			for d in [-1, 1]:
				for j in 3:
					v.draw_line(Vector2(d * .11, j * .21), Vector2(d * (.75 - .14 * j), -.44 + j * .25), mark, .15, true)
		2:
			v.draw_colored_polygon(PackedVector2Array([Vector2(0,-.65),Vector2(.52,-.44),Vector2(.44,.25),Vector2(0,.68),Vector2(-.44,.25),Vector2(-.52,-.44)]),mark)
			v.draw_line(Vector2(0,-.46),Vector2(0,.4),Color(INK, alpha),.11,true)
		3:
			v.draw_colored_polygon(PackedVector2Array([Vector2(-.6,-.52),Vector2(.6,-.52),Vector2(.4,-.02),Vector2(0,.23),Vector2(-.4,-.02)]),mark)
			v.draw_line(Vector2(0,.06),Vector2(0,.54),mark,.16,true)
			v.draw_line(Vector2(-.39,.55),Vector2(.39,.55),mark,.13,true)
	if broken:
		v.draw_polyline(PackedVector2Array([Vector2(.36,-.89),Vector2(-.12,-.02),Vector2(.17,.05),Vector2(-.49,.86)]),Color(INK,alpha),.21,true)
	v.draw_set_transform(Vector2.ZERO)


static func drag(v: BattleMapView, foot: Vector2, extent: float, flip: bool, phase: float) -> void:
	var trail := -1.0 if flip else 1.0
	var pt := foot + Vector2(trail * 0.596, -0.025) * extent
	for i in 6:
		var p := fposmod(phase * 1.35 + i * 0.33, 1.0)
		var arc := Vector2(trail * p * (0.18 + 0.046 * i), -sin(p * PI) * (0.05 + i * 0.022))
		v.draw_line(pt + arc * extent, pt + arc * extent * 0.81, Color(GOLD, 1.0 - p), 1.52, true)
	_star(v, pt, extent * 0.068, GOLD, 0.94)


## 折翼会撞开侧面的敌人。仅在已经发生接触的方向画出破布尖端的轨迹。
static func wing_edge(v: BattleMapView, caster: BattleUnitState, point: Vector2, age: float, contact: float) -> void:
	if age > contact + .10: return
	var d := _pitch(v)
	var track := v.effect_player.figures.tracks.get(caster) as BattleFigureMotion.Track
	var pos := track.location(caster.position) if track != null else caster.position
	var start := v.map_to_screen(pos) - Vector2(0, d * .54)
	var end := v.map_to_screen(point) - Vector2(0, d * .38)
	var tip := start.lerp(end, smoothstep(0.0, maxf(.025, contact), age))
	var fade := 1.0 - smoothstep(contact, contact + .10, age)
	if start.distance_squared_to(tip) < 1.0: return
	var edge := start.direction_to(end).orthogonal() * d * .17
	v.draw_colored_polygon(PackedVector2Array([start - edge, tip, start + edge]), Color(RUST, .48 * fade))
	_line(v, start - edge, tip, 2.0, RUST, fade)
	_line(v, start + edge, tip, 1.1, RUST, fade)


static func behind(v: BattleMapView, m: CathedralMotion) -> void:
	if m.caster == null: return
	var at := v.map_to_screen(m.origin)
	var d := _pitch(v)
	var a := m.age
	var dt := a - m.contact
	var ink := RUST if m.twisted else GOLD
	match m.action:
		CathedralBattle.AWAKENED:
			_awakening(v, m, at, d)
		CardIds.ENEMY_PALADIN_GUARD, CardIds.ENEMY_GOD_SHIELD:
			_ring(v, at, d * (2.42 if m.action == CardIds.ENEMY_GOD_SHIELD else 0.81), dt / 0.29, BADGE[2])
		CardIds.ENEMY_PALADIN_VERDICT, CardIds.ENEMY_GOD_BLADES, CardIds.ENEMY_GOD_RAIN:
			_swords(v, m, at, d, ink)
		CardIds.ENEMY_PALADIN_THROW:
			_ring(v, v.map_to_screen(m.target.position), d * 0.86, dt / 0.20, GOLD)
		CathedralBattle.WING_SLAM:
			_ring(v, v.map_to_screen(m.aim), d * 2.36, dt / 0.24, GOLD)
		CathedralBattle.WING_LANDED:
			_ring(v, v.map_to_screen(m.points[0]), d, a * 4.0, BADGE[1])
			_ring(v, at, d * 0.8, (a - 0.09) / 0.16, BADGE[1])
		CardIds.ENEMY_GOD_FALL, CardIds.ENEMY_PALADIN_DOUBLE:
			var track := v.effect_player.figures.tracks.get(m.caster) as BattleFigureMotion.Track
			if track != null and track.walking():
				var end := v.map_to_screen(track.location(m.caster.position))
				var axis := (end - at).normalized()
				for i in [-1, 1]:
					var side: Vector2 = axis.orthogonal() * i * d * (0.63 if m.twisted else 0.28)
					_line(v, at.lerp(end, 0.27) + side, end + side, 2.0, ink, 0.72)
			if m.landed and m.twisted:
				_ring(v, v.map_to_screen(m.caster.position), d * 2.36, dt / 0.27, RUST)
		CardIds.ENEMY_GOD_CUP, CardIds.ENEMY_GOD_THIRST, CardIds.ENEMY_GOD_STRIP:
			var phase := clampf(a / (m.contact + 0.08), 0.0, 1.0)
			var color: Color = Color("f56055") if m.action == CardIds.ENEMY_GOD_THIRST else (BADGE[2] if m.twisted else GOLD)
			for point in m.points:
				var start := v.map_to_screen(point) - Vector2(0, d * 0.29)
				var dest := at - Vector2(0, d * 0.77)
				var head := start.lerp(dest, phase) - Vector2.DOWN * d * 0.56 * sin(phase * PI)
				var t := maxf(0.0, phase - 0.25)
				var tail := start.lerp(dest, t) - Vector2.DOWN * d * 0.56 * sin(t * PI)
				_line(v, tail, head, 2.9, color, sin(PI * phase))
				_star(v, head, 0.19 * d, color, sin(PI * phase))
			if not m.points.is_empty():
				_ring(v, at, d, dt / 0.27, color)


static func _swords(v: BattleMapView, m: CathedralMotion, at: Vector2, d: float, ink: Color) -> void:
	var dt := m.age - m.contact
	var p := clampf((dt + 0.064) / 0.25, 0, 1)
	var fading := 1.0 - smoothstep(0.12, 0.35, dt)
	for i in range(0, m.rays.size(), 2):
		var start := v.map_to_screen(m.rays[i])
		var end := v.map_to_screen(m.rays[i + 1])
		var aim := start.lerp(end, 1.0 - (1.0 - p) * (1.0 - p))
		if p <= 0: continue
		var width := (2.3 if m.action == CardIds.ENEMY_GOD_BLADES else 3.2) * fading
		_line(v, start, aim, maxf(0.28, width), ink, fading)
		_star(v, aim, d * 0.092, ink, fading)
	for o in m.points:
		var point := v.map_to_screen(o)
		if m.twisted:
			var z := 1.0 - smoothstep(0.125, m.contact, m.age)
			var tip := point - Vector2(0, d * 3.5 * z)
			var cross := tip - Vector2(0, d * 0.86)
			_line(v, cross, tip, 5.6, RUST, fading)
			_line(v, cross - Vector2(d * 0.23, 0), cross + Vector2(d * 0.23, 0), 3.4, GOLD, fading)
			_line(v, cross, cross - Vector2(0, d * 0.24), 2.4, GOLD, fading)
			_ring(v, point, d * 2.34, dt / 0.32, RUST)
		else:
			_star(v, point, d * 0.38, GOLD, sin(PI * minf(1.0, m.age / 0.48)))
	if m.action == CardIds.ENEMY_GOD_BLADES:
		_ring(v, at, d * 2.36, dt / .32, ink)
	_scatter(v, at, d, dt / 0.32, ink)


## 祭台上就能看到合拢的圣骸。复起时沿用同一姿势，先亮起再展开。
static func sleeping(v: BattleMapView, altar: Vector2, light := 0.0) -> void:
	var d := _pitch(v)
	var foot := altar - Vector2(0, 0.13 * d * (1.0 - light))
	var factor := d * lerpf(1.04, 1.52, light) / CathedralPose.HEIGHT
	var dst := Rect2(-CathedralPose.FOOT * factor, CathedralPose.SIZE * factor)
	var tint := Color("97877a").lerp(Color.WHITE, light)
	v.draw_texture_rect_region(CathedralPose.ATLAS, Rect2(foot + dst.position, dst.size), CathedralPose.region(CathedralPose.Pose.ASLEEP), tint)


static func _awakening(v: BattleMapView, m: CathedralMotion, altar: Vector2, d: float) -> void:
	var a := m.age
	var dim := smoothstep(0.0, 0.33, a) * (1.0 - smoothstep(1.45, 1.94, a))
	v.draw_rect(Rect2(Vector2.ZERO, v.size), Color("090b1b", 0.50 * dim))
	if a < 1.05:
		sleeping(v, altar, smoothstep(0.57, 1.05, a))
	var fallen := m.target
	var pos := v.map_to_screen(m.aim)
	var extent := BattleFigureDraw.side(v, fallen, BattleFigureArt.for_unit(fallen))
	var frame := CathedralPose.Pose.STUMBLE
	if a >= 0.145: frame = CathedralPose.Pose.KNEEL
	if a >= 0.34: frame = CathedralPose.Pose.SALUTE
	if a >= 0.76: frame = CathedralPose.Pose.FALLEN
	extent *= 1.0 + 0.095 * smoothstep(0.0, 0.26, a)
	var scale := extent / CathedralPose.HEIGHT
	var flip := -1.0 if v.effect_player.figures.facing_right(fallen) else 1.0
	var opacity := 1.0 - smoothstep(0.86, 1.40, a)
	if opacity > 0:
		BattleFigureDraw.paint(v, CathedralPose.ATLAS, Rect2(-CathedralPose.FOOT * scale, CathedralPose.SIZE * scale), CathedralPose.region(frame),
			pos, extent, flip, Color(1, 1, 1, opacity))
		_star(v, pos + Vector2(-flip * 0.064, -0.39) * extent, extent * .16, GOLD, sin(PI * smoothstep(.35, .75, a)))
	for i in m.points.size():
		var start := v.map_to_screen(m.points[i]) - Vector2(0,d * .42)
		var t := smoothstep(.56 + i * .076, 1.23 + i * .076, a)
		if t <= 0 or t >= 1: continue
		var center := start.lerp(altar - Vector2(0,d*.72),t) - Vector2(0, sin(PI*t)*d*.51)
		_line(v, start.lerp(center, .63), center, 2.7, GOLD, sin(PI*t))
		badge(v, center, m.emblems[i], d * .25, sin(PI*t))
	var light := smoothstep(.59,1.27,a) * (1.0 - smoothstep(1.56,1.94,a))
	var head := altar - Vector2(0,d * 1.01)
	for i in 16:
		var dir := Vector2.from_angle(i * TAU / 16 + a * .08)
		var tail := head + dir * d * .5
		var size := .33 if i % 2 else .81
		_line(v, tail, tail + dir * size * d * light, 2.0, GOLD, light * .7)
	v.draw_arc(head, d * .63, -.3, 5.52, 56, Color(GOLD,light), 2.0,true)
	_ring(v, altar, d * 2.58, (a - m.contact) / .38, GOLD)
	_scatter(v, altar, d * 2.40, (a - m.contact) / .39, GOLD, 23)


static func in_front(v: BattleMapView, m: CathedralMotion) -> void:
	if m.caster == null: return
	var at := v.map_to_screen(m.origin)
	var d := _pitch(v)
	var dt := m.age - m.contact
	var ink := RUST if m.twisted else GOLD
	if m.action == CathedralBattle.ORACLE_REVEALED or m.oracle:
		var height := BattleFigureDraw.side(v, m.caster, BattleFigureArt.for_unit(m.caster))
		var alpha := sin(PI * clampf(m.age / m.length, 0.0, 1.0))
		var center := v.map_to_screen(m.caster.position) - Vector2(0, height * 0.74)
		v.draw_arc(center, height * .39, -.97 * PI, -.03 * PI, 36, Color(ink, alpha), 1.8, true)
		if m.action == CathedralBattle.ORACLE_REVEALED:
			badge(v, center - Vector2(0, height * .39), m.emblems[0], maxf(10, d * .225), alpha, m.twisted)
	match m.action:
		CardIds.ENEMY_PALADIN_PRESS:
			var axis := v.map_to_screen(m.aim) - at
			var t := smoothstep(.105,.35,m.age)
			var fade := 1.0 - smoothstep(.285,.46,m.age)
			if t <= 0.0 or fade <= 0.0: return
			var center := at - Vector2(0, d * .395)
			for i in 21:
				var p := i / 21.0
				var angle := axis.angle() - 1.44 + 2.88 * t
				var a := angle - p * 2.21 * t
				var b := angle - (p + .048) * 2.21 * t
				var radius := d * 1.02
				_line(v, center + Vector2.from_angle(a)*radius, center + Vector2.from_angle(b)*radius, maxf(.6, d * .077 * (1-p)), GOLD, fade * (1-p))
			_scatter(v, v.map_to_screen(m.aim) - Vector2(0, .4*d), d*.84, dt/.24, GOLD)
		CardIds.ENEMY_PALADIN_GUARD, CardIds.ENEMY_PALADIN_VERDICT:
			var pos := at + Vector2(.33 if m.right else -.33, 0) * d
			_scatter(v, pos, d*.92, dt/.24, GOLD)
		CardIds.ENEMY_PALADIN_THROW, CathedralBattle.WING_SLAM:
			_scatter(v, v.map_to_screen(m.target.position), d, dt/.19, GOLD)
		CardIds.ENEMY_GOD_WING:
			var start := at + Vector2(.69 if m.right else -.69, -.95) * d
			var end := BattleFigureDraw.chest(v, m.target, v.map_to_screen(m.aim))
			var phase := smoothstep(.145, .275, m.age)
			if phase > 0.0 and phase < 1.0:
				var axis := start.direction_to(end)
				var tip := start.lerp(end, phase)
				_line(v, tip - axis * d * .72, tip, 3.1, GOLD, 1.0)
				var fin := axis.orthogonal() * d * .071
				var heel := tip - axis * d * .27
				v.draw_colored_polygon(PackedVector2Array([tip, heel + fin, heel - fin]), LIGHT)
				_star(v, tip, d*.21, GOLD, 1.0)
			_scatter(v, end, d*.7, dt/.14, GOLD)
