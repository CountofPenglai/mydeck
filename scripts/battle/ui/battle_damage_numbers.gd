extends RefCounted

## 数字比闪光多停留一会儿。只读命中快照，不占用刀光的实例，也不延长结算。
const LIFETIME := 0.68
const INK := Color("291312")
const COLORS := [Color.WHITE, Color("fff3ce"), Color("ffdb7e"), Color("ffab52"), Color("ff7045")]

class Pop:
	var event: BattleEffectEvent
	var text: String
	var age: float
	var lifetime: float
	var size: int
	var color: Color
	var offset: Vector2
	var extent: Vector2

var active: Array[Pop] = []
var _pool: Array[Pop] = []


func _init(capacity: int) -> void:
	for i in capacity:
		_pool.append(Pop.new())


func add(event: BattleEffectEvent, contact: float) -> void:
	if event.kind != BattleEffectEvent.Kind.HIT or event.amount <= 0:
		return
	var pop: Pop = active.pop_front() if _pool.is_empty() else _pool.pop_back()
	pop.event = event
	pop.text = str(event.amount)
	pop.age = -contact
	pop.lifetime = maxf(0.4, FolioMotion.duration(LIFETIME))
	# 字号连续放大，极高伤害限制上限，避免盖住相邻角色。色阶沿用打击反馈。
	pop.size = mini(54, roundi(18.0 + 4.6 * sqrt(float(event.amount))))
	pop.color = COLORS[BattleStrikeFeedback.damage_tier(event.amount)]
	pop.extent = Vector2.ZERO
	active.append(pop)


func advance(elapsed: float) -> bool:
	if active.is_empty():
		return false
	for i in range(active.size() - 1, -1, -1):
		var pop := active[i]
		pop.age += elapsed
		if pop.age >= pop.lifetime:
			pop.event = null
			_pool.append(pop)
			active.remove_at(i)
	return true


func clear() -> void:
	for pop in active:
		pop.event = null
		_pool.append(pop)
	active.clear()


func draw(view: BattleMapView, layout: BattleTokenLabels) -> void:
	if active.is_empty():
		return
	var font := MenuTheme.numbers()
	var safe := view._get_label_safe_rect().grow(-4)
	var reserved: Array[Rect2] = []
	for pop in active:
		if pop.age < 0:
			continue
		var event := pop.event
		var ground := view.map_to_screen(event.target_position)
		if not safe.grow(24).has_point(ground):
			continue
		var unit := event.target_ref.get_ref() as BattleUnitState if event.target_ref != null else null
		var origin := BattleFigureDraw.chest(view, unit, ground)
		# 只在命中帧选一次方向。镜头移动时重新投影落点，不让后续移动把数字拖走。
		if pop.extent == Vector2.ZERO:
			var width := font.get_string_size(pop.text, HORIZONTAL_ALIGNMENT_LEFT, -1, pop.size).x
			pop.extent = Vector2(width + 10, pop.size * 0.84 + 8)
			var figure_size := ground.y - origin.y
			pop.offset = _choose_offset(pop, origin, figure_size, safe, layout, reserved)
		var apex := (origin + pop.offset).clamp(safe.position + pop.extent * 0.5, safe.end - pop.extent * 0.5)
		if pop.age < 0.88 * pop.lifetime:
			reserved.append(Rect2(apex - pop.extent * 0.5, pop.extent))
		_draw_pop(view, font, pop, origin, apex)
	view.draw_set_transform(Vector2.ZERO)


## 优先朝打击方向的上方弹出。连击与同时命中邻格时，优先避开先前数字和常驻标签。
func _choose_offset(pop: Pop, origin: Vector2, figure_size: float, safe: Rect2, layout: BattleTokenLabels, reserved: Array[Rect2]) -> Vector2:
	var side := -1.0 if pop.event.source_position.x > pop.event.target_position.x else 1.0
	var clearance := maxf(16.0, figure_size)
	var x := side * (clearance + pop.extent.x * 0.5)
	var rise := maxf(26.0 + pop.size * 0.36, clearance + pop.extent.y * 0.5)
	var face := Rect2(origin - Vector2(0.45, 1.0) * clearance, Vector2(0.9, 0.9) * clearance)
	var best := Vector2.ZERO
	var lowest := INF
	for offset: Vector2 in [Vector2(x, -rise), Vector2(-x, -rise), Vector2(0, -rise - 20),
			Vector2(x * 1.4, -rise + 14), Vector2(-x * 1.4, -rise + 14), Vector2(0, -rise),
			Vector2(x, -rise - pop.extent.y), Vector2(-x, -rise - pop.extent.y)]:
		var point := (origin + offset).clamp(safe.position + pop.extent * 0.5, safe.end - pop.extent * 0.5)
		var rect := Rect2(point - pop.extent * 0.5, pop.extent)
		var path := rect.merge(Rect2(_position(origin, point, 0) - pop.extent * 0.5, pop.extent))
		var cost := point.distance_to(origin + offset) + offset.length() * 1.5 + absf(offset.x) * 0.45
		cost += path.intersection(face).get_area()
		for earlier in reserved:
			cost += 5.0 * rect.intersection(earlier).get_area() + path.intersection(earlier).get_area()
		for label in layout.labels:
			cost += 3.0 * path.intersection(label.rect).get_area()
		for block in layout.occupied:
			cost += 0.2 * rect.intersection(block).get_area()
		if cost < lowest:
			best = offset
			lowest = cost
	return best


func _position(origin: Vector2, apex: Vector2, t: float) -> Vector2:
	var flight := 1.0 - t / 0.62
	# 正上方只做短跳，向侧上方抛出时再拉长弧线。
	var rise := clampf(origin.y - apex.y - 4.0, 0.0, minf(36.0, 16.0 + absf(origin.x - apex.x) * 0.5))
	return Vector2(lerpf(origin.x, apex.x, 0.70 + 0.30 * smoothstep(0.0, 0.55, t)), apex.y + rise * flight * flight)


func _draw_pop(view: BattleMapView, font: Font, pop: Pop, origin: Vector2, apex: Vector2) -> void:
	var t := clampf(pop.age / pop.lifetime, 0.0, 1.0)
	var alpha := 1.0 - smoothstep(0.62, 1.0, t)
	var scale := 1.0
	var center := apex
	if FolioMotion.speed != 2:
		center = _position(origin, apex, t)
		scale = 0.78 + 0.36 * smoothstep(0, 0.12, t) - 0.14 * smoothstep(0.12, 0.3, t)
	var baseline := Vector2(-0.5 * (pop.extent.x - 10), pop.size * 0.34).round()
	view.draw_set_transform(center.round(), 0.0, Vector2.ONE * scale)
	var stroke := maxi(3, roundi(pop.size * 0.105))
	view.draw_string_outline(font, baseline + Vector2.DOWN * 2, pop.text, HORIZONTAL_ALIGNMENT_LEFT, -1, pop.size, stroke + 1, Color(INK, 0.5 * alpha))
	view.draw_string_outline(font, baseline, pop.text, HORIZONTAL_ALIGNMENT_LEFT, -1, pop.size, stroke, Color(INK, alpha))
	view.draw_string(font, baseline, pop.text, HORIZONTAL_ALIGNMENT_LEFT, -1, pop.size, Color(pop.color, alpha))
