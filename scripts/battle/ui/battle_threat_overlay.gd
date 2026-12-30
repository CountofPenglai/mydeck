extends RefCounted
class_name BattleThreatOverlay

## 徽记与观察连线只消费同一帧的 BattleThreat。小琥珀表示公开的 AP 预算，不推算伤害。
const Marks = preload("res://scripts/battle/ui/battle_map_marks.gd")
const STEP_WIDTH := 32
const MOTION_WIDTH := 17
const LEGEND_SIZE := Vector2(516, 28)
const BADGE_HEIGHT := 40
const DAMAGE_SIZE := 21
const SUB_SIZE := 13


static func extent(font: Font, threat: BattleThreat, expanded: bool) -> Vector2:
	var width := _glyph_width(threat)
	if expanded and not threat.hidden:
		width = maxf(width, minf(138, font.get_string_size(threat.headline, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x) + 16)
		return Vector2(width, BADGE_HEIGHT + 18)
	return Vector2(width, BADGE_HEIGHT)


static func _glyph_width(threat: BattleThreat) -> float:
	var width := 10.0 + movement_width(threat.movement)
	if threat.hidden or threat.steps.is_empty():
		width += 60 if threat.hidden else STEP_WIDTH
	for row in threat.steps:
		width += step_width(row)
	if threat.fixed_area:
		width += 22
	if not threat.locks.is_empty() or threat.lost_lock:
		width += 22 + 22 * threat.locks.size() + 14 * int(threat.lost_lock)
	if threat.first != null:
		width += 47
	return width


static func movement_width(distance: int) -> float:
	if distance < 0:
		return 0
	return 28 + ceilf(InspectionLeaf.reading(600).get_string_size(str(distance), HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x)


static func movement_color(distance: int) -> Color:
	return Marks.WALK if distance > 0 else Color("b1b8ba")


static func draw_movement(view: Control, p: Vector2, distance: int) -> void:
	var color := movement_color(distance)
	Marks.footprints(view, p + Vector2(9, 0), color)
	view.draw_string(InspectionLeaf.reading(600), p + Vector2(20, 6), str(distance), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, color)


static func extra_motion(row: Dictionary) -> bool:
	return row.motion in [&"path", &"transfer"] and row.category not in [
		EnemyIntentCategory.Type.APPROACH, EnemyIntentCategory.Type.RETREAT]


static func step_width(row: Dictionary) -> float:
	return STEP_WIDTH + (MOTION_WIDTH if extra_motion(row) else 0) + damage_width(row)


static func damage_width(row: Dictionary) -> float:
	var w := 0.0
	var damage: Vector2i = row.damage
	if damage.x > 0:
		var font := MenuTheme.titles()
		w += 12 if row.estimate else 0
		w += font.get_string_size(str(damage.x), HORIZONTAL_ALIGNMENT_LEFT, -1, DAMAGE_SIZE).x + 3
		if damage.y > 0:
			w += font.get_string_size(str(damage.y), HORIZONTAL_ALIGNMENT_LEFT, -1, SUB_SIZE).x + 2
	return ceilf(w)


static func draw_step(view: Control, center: Vector2, category: int, scale: float) -> void:
	view.draw_set_transform(center.round(), 0, Vector2.ONE * scale)
	Marks.step(view, Vector2.ZERO, category)
	view.draw_set_transform(Vector2.ZERO)


static func draw_action(view: Control, center: Vector2, row: Dictionary, scale: float) -> void:
	if row.motion == &"charge":
		Marks.charge(view, center, scale * .9)
	else:
		draw_step(view, center, row.category, scale)


## 主图标、位移提示和伤害共用一个 AP 点列，不能让附加图标看起来像另一次出牌。
static func draw_inline(view: Control, start: Vector2, row: Dictionary, scale := 1.4) -> void:
	if extra_motion(row):
		Marks.advance(view, start + Vector2(8, 0))
		start.x += MOTION_WIDTH
	draw_action(view, start + Vector2(15, 0), row, scale)
	draw_damage(view, start + Vector2(30, 6), row)


static func draw_damage(view: Control, baseline: Vector2, row: Dictionary) -> void:
	var damage: Vector2i = row.damage
	if damage.x <= 0:
		return
	var font := MenuTheme.titles()
	if row.estimate:
		view.draw_string(view.get_theme_default_font(), baseline, "≈", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Marks.GOLD)
		baseline.x += 12
	for i in (2 if damage.y > 0 else 1):
		var value := str(damage[i])
		var px := DAMAGE_SIZE if i == 0 else SUB_SIZE
		var color := Color("fff2dc") if i == 0 else Color("ffbf85")
		view.draw_string_outline(font, baseline, value, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 3, Marks.INK)
		view.draw_string(font, baseline, value, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)
		baseline += Vector2(font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + 2, 5)


static func compact_size(threat: BattleThreat, pitch: float) -> Vector2:
	var width := 26.0
	if not threat.steps.is_empty() and threat.steps[0].damage.x > 0:
		var row := threat.steps[0]
		width += MenuTheme.titles().get_string_size(str(row.damage.x), HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 9 * int(row.estimate)
	return Vector2(minf(ceilf(width), maxf(24, floorf(pitch) - 4)), 22)


static func draw_compact(view: Control, rect: Rect2, threat: BattleThreat, focused: bool) -> void:
	var edge := Marks.LOCK if threat.fixed_area else Marks.TRACKING if not threat.locks.is_empty() else Marks.GOLD
	Marks.plaque(view, rect, Marks.PAPER if focused else edge)
	var center := rect.get_center().round()
	if threat.hidden:
		Marks.eye(view, center, Color("c3bedb"), true)
	elif threat.steps.is_empty():
		draw_step(view, center, EnemyIntentCategory.Type.APPROACH if threat.wandering else -1, 0.98)
	else:
		var row := threat.steps[0]
		var value := ("≈" if row.estimate else "") + str(row.damage.x) if row.damage.x > 0 else ""
		var font := MenuTheme.titles()
		var px := 15
		while px > 11 and font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > rect.size.x - 21:
			px -= 1
		if value.is_empty() or font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > rect.size.x - 18:
			draw_action(view, center, row, 0.96)
		else:
			draw_action(view, Vector2(rect.position.x + 11, center.y), row, 0.92)
			view.draw_string(font, Vector2(rect.position.x + 19, center.y + 5), value, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x - 20, px, Marks.PAPER)
		if threat.steps.size() > 1:
			view.draw_line(rect.position + Vector2(6, 1), rect.end - Vector2(6, rect.size.y - 1), Marks.GOLD, 2)
			view.draw_circle(rect.end - Vector2(3, 3), 2.5, Marks.PAPER, true, -1, true)


static func draw_badge(view: Control, font: Font, rect: Rect2, threat: BattleThreat, focused: bool) -> void:
	Marks.plaque(view, rect, Marks.PAPER if focused else Marks.GOLD)
	var center := rect.get_center().round()
	var p := Vector2(center.x - _glyph_width(threat) * 0.5 + 5, rect.end.y - BADGE_HEIGHT * 0.5).round()
	if rect.size.y > BADGE_HEIGHT:
		var title := threat.headline
		while title.length() > 2 and font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x > rect.size.x - 12:
			title = title.left(-2) + "…"
		view.draw_string(font, rect.position + Vector2(5, 16), title, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x - 10, 12, Marks.PAPER)
	if threat.movement >= 0:
		draw_movement(view, p, threat.movement)
		p.x += movement_width(threat.movement)
		view.draw_line(p + Vector2(-3, -11), p + Vector2(-3, 11), Color(Marks.WALK, .48))
	if threat.hidden:
		Marks.eye(view, p + Vector2(11, 0), Color("c3bedb"), true)
		view.draw_string(font, p + Vector2(23, 5), "潜行中", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Marks.PAPER)
		p.x += 60
	elif threat.steps.is_empty():
		draw_step(view, p + Vector2(16, 0), EnemyIntentCategory.Type.APPROACH if threat.wandering else -1, 1.4)
		p.x += STEP_WIDTH
	else:
		for row in threat.steps:
			var ap: int = row.remaining if row.allocated else row.cap
			if row.fallback:
				view.draw_dashed_line(p + Vector2(0, -8), p + Vector2(0, 8), Marks.GOLD, 1, 3)
			var width := step_width(row)
			draw_inline(view, p + Vector2(0, -4), row)
			for i in ap:
				var center_x := width * 0.5 + (i - (ap - 1) * 0.5) * 5.0
				view.draw_circle(p + Vector2(center_x, 13), 1.9, Color("ffcd73"), true, -1, true)
			p.x += width
	if threat.fixed_area:
		Marks.fixed_area(view, p + Vector2(10, 0))
		p.x += 22
	if not threat.locks.is_empty() or threat.lost_lock:
		Marks.padlock(view, p + Vector2(11, 0))
		p.x += 22
		for target in threat.locks:
			Marks.cameo(view, p + Vector2(10, 0), target, Marks.LOCK)
			p.x += 22
		if threat.lost_lock:
			view.draw_line(p - Vector2(0, 5), p + Vector2(10, 5), Marks.LOCK, 2, true)
			view.draw_line(p + Vector2(0, 5), p + Vector2(10, -5), Marks.LOCK, 2, true)
			p.x += 14
	if threat.first != null:
		view.draw_line(p + Vector2(1, -8), p + Vector2(1, 8), Color(Marks.GOLD, 0.55))
		Marks.eye(view, p + Vector2(14, 0))
		Marks.cameo(view, p + Vector2(35, 0), threat.first, Marks.THREAT)


static func draw_legend(view: Control, font: Font, rect: Rect2) -> void:
	Marks.plaque(view, rect)
	var p := rect.position + Vector2(17, 14)
	Marks.footprints(view, p)
	view.draw_string(font, p + Vector2(11, 5), "可移动", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Marks.WALK)
	p.x += 66
	Marks.charge(view, p)
	view.draw_string(font, p + Vector2(13, 5), "冲锋", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Marks.PAPER)
	p.x += 56
	Marks.advance(view, p)
	view.draw_string(font, p + Vector2(11, 5), "附带位移", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Marks.WALK)
	p.x += 77
	Marks.eye(view, p)
	view.draw_string(font, p + Vector2(13, 5), "第一仇恨", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Marks.THREAT)
	p.x += 81
	Marks.padlock(view, p)
	view.draw_string(font, p + Vector2(11, 5), "点名", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Marks.PAPER)
	p.x += 56
	view.draw_dashed_line(p - Vector2(10, 0), p + Vector2(10, 0), Marks.TRACKING, 2, 4)
	view.draw_string(font, p + Vector2(15, 5), "跟随目标", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Marks.TRACKING)
	p.x += 82
	Marks.fixed_area(view, p)
	view.draw_string(font, p + Vector2(12, 5), "锁区", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Marks.LOCK)
	p.x += 54
	view.draw_circle(p + Vector2(0, 1), 2.5, Color("ffcd73"))
	view.draw_string(font, p + Vector2(8, 5), "AP", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Marks.PAPER)


static func draw_links(view: BattleMapView, threat: BattleThreat, focus: Variant, expanded: bool) -> void:
	var outgoing: bool = expanded or focus == threat.source
	if threat.first != null and (outgoing or focus == threat.first):
		_path(view, threat.source, threat.first, false)
	for target in threat.locks:
		if outgoing or focus == target:
			_path(view, threat.source, target, true)


static func _path(view: BattleMapView, source: BattleUnitState, target: Variant, locked: bool) -> void:
	var start := view.map_to_screen(source.position)
	var end: Vector2
	var margin: float
	var color := Marks.LOCK if locked else Marks.THREAT
	if target is BattleObjectState:
		var bounds := view.terrain_renderer.object_screen_bounds(target)
		end = bounds.get_center()
		margin = maxf(bounds.size.length() * 0.33, 10.0)
		Marks.crosshair(view, end, margin, color)
	else:
		end = view.map_to_screen(target.position)
		margin = view._display_token_radius(target) * view.view_zoom + 5
	var span := start.distance_to(end)
	if span < 1:
		return
	# 仇恨和点名即使同向也走不同的弧线。贴身时只绕过两者之间的窄缝。
	var h := start.direction_to(end).orthogonal() * (-1 if locked else 1)
	var radius := view._display_token_radius(source) * view.view_zoom + 3
	var bend := clampf(span * 0.18, 12, 66)
	if span < (radius + margin + 12):
		bend = maxf(radius, margin) * 1.4
	var mid := start.lerp(end, 0.5) + h * bend
	start += start.direction_to(mid) * radius
	end += end.direction_to(mid) * margin
	var points := PackedVector2Array([start])
	var steps := maxi(5, ceili((start.distance_to(mid) + mid.distance_to(end)) / 7))
	for i in range(1, steps + 1):
		var t := float(i) / steps
		points.append(start.bezier_interpolate(start.lerp(mid, 0.67), end.lerp(mid, 0.67), end, t))
	view.draw_polyline(points, Color(Marks.INK, 0.75), 4.0, true)
	if locked:
		view.draw_polyline(points, color, 2.0, true)
	else:
		for i in range(1, steps + 1, 2):
			view.draw_line(points[i - 1], points[i], color, 2.1, true)
	var d := points[-2].direction_to(end)
	var length := clampf(start.distance_to(end) * 0.55, 5, 10)
	var wing := d.orthogonal() * length * 0.5
	var head := PackedVector2Array([end, end - d * length + wing, end - d * length * 0.8, end - d * length - wing])
	view.draw_polyline(head + PackedVector2Array([end]), Marks.INK, 2, true)
	view.draw_colored_polygon(head, color)


static func draw_locks(view: BattleMapView, threats: Array[BattleThreat]) -> void:
	var marked := {}
	for threat in threats:
		if view.inspected_enemy != null and threat.source != view.inspected_enemy:
			continue
		if not view.observing and view.effect_player != null and view.effect_player.performing(threat.source):
			continue
		for target in threat.locks:
			if marked.has(target):
				continue
			marked[target] = true
			var center := view.map_to_screen(target.position)
			var radius := view._display_token_radius(target) * view.view_zoom + 5
			view.draw_arc(center, radius, 0, TAU, 48, Color("631f19"), 4, true)
			view.draw_arc(center, radius, 0, TAU, 48, Marks.LOCK, 2, true)
			var p := (center + Vector2(0.71, -0.71) * radius).round()
			view.draw_circle(p, 9.0, Marks.INK, true, -1.0, true)
			view.draw_arc(p, 9.0, 0, TAU, 28, Marks.LOCK, 1.3, true)
			Marks.padlock(view, p)
