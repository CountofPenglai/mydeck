extends RefCounted
class_name BattleTokenLabels

## 生命与状态只由棋子脚点和缩放决定。意图优先在头顶显示，空间不足时就地缩成下一步。
var icons: Array[Dictionary] = []
var _plates: Array[Rect2] = []
var occupied: Array[Rect2] = []
var labels: Array[Dictionary] = []
var threats: Array[BattleThreat] = []
var legend := Rect2()


func _init(view: BattleMapView, font: Font) -> void:
	var actors: Array[BattleUnitState] = []
	var viewport := Rect2(Vector2.ZERO, view.size)
	var safe := view._get_label_safe_rect()
	var detail_pinned := safe.end.x < view._get_fit_safe_rect().end.x
	var active := view.controller.phase == BattleController.Phase.BATTLE
	var pitch := view.controller.map_data.hex_size * BattleHexGrid.SQRT_THREE * view.view_zoom
	for unit in view.controller.units:
		if not unit.is_deployed or not unit.is_alive():
			continue
		if active and EnemyIntentPresentation.has_turn(unit):
			threats.append(BattleThreat.new(view.controller, unit, view.warning_zones.intent_damage))
		var center := view.map_to_screen(unit.position)
		var portrait := BattleFigureDraw.bounds(view, unit).grow(5.0)
		if not viewport.intersects(portrait):
			continue
		occupied.append(portrait)
		# 被固定面板遮住的单位暂时收起名牌，避免边缘露出半截血条或意图。
		if detail_pinned and center.x >= safe.end.x:
			continue
		actors.append(unit)
		# 手牌箭头从头像下方入射。选牌时一次性给全部合法目标留位，移过目标不再跳动。
		if view._card_target_preview_units.has(unit):
			occupied.append(Rect2(Vector2(center.x - 13, portrait.end.y), Vector2(26, 26)))
		for cell in unit.get_occupied_cells():
			if cell != unit.cell:
				var position := view.map_to_screen(view.controller.map_data.cell_to_map(cell))
				occupied.append(Rect2(position - Vector2(7, 7), Vector2(14, 14)))
	# 物件沿用实际立体投影的命中框，给血条和陷阱的仇恨标记留出位置。
	for object in view.controller.battle_objects:
		if object != null and object.is_active():
			var body := view.terrain_renderer.object_screen_bounds(object)
			var center := view.map_to_screen(view.controller.map_data.cell_to_map(object.cell))
			var width := clampf(40 * view.view_zoom, 28, 60)
			occupied.append(body.merge(Rect2(center - Vector2(width * 0.5, 0), Vector2(width, 20))).grow(3))
	# 先固定所有血条。切换观察、预览攻击与移动路径都不会挪动它们。
	for unit in actors:
		var rect := view._unit_label_rect(unit, MenuTheme.numbers())
		if detail_pinned and rect.end.x > safe.end.x:
			continue
		var origin := view.map_to_screen(unit.position)
		_add(rect, unit, origin, null)
	# 同排和前后排共用一套血条占位。先排满所有血条，再给每组图标分配下方空隙。
	for bar in labels:
		var effects := BattleStatusIcon.collect(bar.unit)
		if not effects.is_empty():
			_status_row(bar.unit, bar.rect, effects, pitch, safe if detail_pinned else viewport)
	if active and view.observing:
		for threat in threats:
			if view.inspected_enemy != null and threat.source != view.inspected_enemy:
				continue
			if threat.first != null:
				_reserve_link(view, threat.source, threat.first)
			for target in threat.locks:
				_reserve_link(view, threat.source, target)
		var extent := BattleThreatOverlay.LEGEND_SIZE
		for x in [safe.get_center().x - extent.x * 0.5, safe.position.x + 4, safe.end.x - extent.x - 4]:
			var candidate := Rect2(Vector2(x, safe.position.y + 4), extent)
			if _available(candidate, safe):
				legend = candidate
				occupied.append(legend.grow(3))
				break
	# 落点与折线沿途留白，尤其是角色向正上方出发时，血条不能盖住第一步。
	if view.battle_scene != null and view.battle_scene.input_mode == BattleScene.InputMode.MOVE:
		for cell in view._move_hover_path:
			var point := view.map_to_screen(view.controller.map_data.cell_to_map(cell))
			occupied.append(Rect2(point - Vector2(14, 10), Vector2(28, 20)))
	for threat in threats:
		if actors.has(threat.source):
			_intent(view, threat, font, safe, pitch)


# 观察模式才让标签避开箭头两端，普通悬停不让标签来回跳动。
func _reserve_link(view: BattleMapView, source: BattleUnitState, target: Variant) -> void:
	var start := view.map_to_screen(source.position)
	var end: Vector2 = view.map_to_screen(view.controller.map_data.cell_to_map(target.cell))
	var d := start.direction_to(end)
	var from := start + d * (view._display_token_radius(source) * view.view_zoom + 12)
	occupied.append(Rect2(from - Vector2(12, 12), Vector2(24, 24)))
	if target is BattleUnitState:
		var to := end - d * (view._display_token_radius(target) * view.view_zoom + 12)
		occupied.append(Rect2(to - Vector2(12, 12), Vector2(24, 24)))


func _add(rect: Rect2, unit: BattleUnitState, origin: Vector2, intent: BattleThreat, compact := false, shifted := false) -> void:
	occupied.append(rect.grow(2))
	_plates.append(rect)
	labels.append({"rect": rect, "unit": unit, "intent": intent, "origin": origin,
		"compact": compact, "shifted": shifted})


## 同排不延伸到旁边的血条下。前排的血条挤进图标区时，可以向空的一侧多排几个。
func _status_space(bar: Rect2, height: int, bounds: Rect2) -> Vector2:
	var center := bar.get_center().x
	var left := maxf(center - 84, bounds.position.x)
	var right := minf(center + 84, bounds.end.x)
	for other in _plates:
		var x := other.get_center().x
		if other == bar:
			continue
		var same_row := absf(other.position.y - bar.position.y) < 1
		if same_row or (other.end.y > bar.end.y and other.position.y < bar.end.y + height + 3):
			if x < center:
				left = maxf(left, other.end.x + 2)
			else:
				right = minf(right, other.position.x - 2)
	return Vector2(ceilf(left), floorf(right))


func _status_row(unit: BattleUnitState, bar: Rect2, effects: Array[BattleStatusIcon], pitch: float, bounds: Rect2) -> void:
	var normal := clampi(roundi(pitch * 0.42), 18, 26)
	var available := maxf(36, floorf(pitch * 1.38 - bar.size.y - 4))
	var center := bar.get_center().x
	var best := INF
	var slot := Rect2()
	var step := normal
	var per_row := effects.size()
	# 行数不变时，优先让图标居中；过近的前排会迫使整组排成一行。
	for rows in range(1, mini(effects.size(), floori(available / 10)) + 1):
		var columns := ceili(float(effects.size()) / rows)
		for spacing in range(mini(normal, floori(available / rows)), 9, -1):
			var edges := _status_space(bar, rows * spacing, bounds)
			var width := columns * spacing
			if width > edges.y - edges.x:
				continue
			var x := clampf(roundf(center - width * 0.5), edges.x, edges.y - width)
			var shift := absf(x + width * 0.5 - center)
			var cost := (normal - spacing) + maxf(0, shift - 6) * 0.23 + (rows - 1) * 3
			if cost < best:
				best = cost
				step = spacing
				per_row = columns
				slot = Rect2(x, bar.end.y + 2, width, rows * spacing)
			if shift < 1:
				break
		if best < 1:
			break
	if not slot.has_area():
		# 拉到最远且四周都挤满时，在同一列内紧贴最近的空行，避免挤成不可点击的小点。
		step = 12
		per_row = clampi(floori((bar.size.x + 2) / step), 1, effects.size())
		var width := per_row * step
		slot = Rect2(roundf(center - width * 0.5), bar.end.y + 2, width, ceili(float(effects.size()) / per_row) * step)
		for i in _plates.size():
			var start := slot.position.y
			for other in _plates:
				if slot.intersects(other.grow(1)):
					slot.position.y = other.end.y + 2
			if slot.position.y == start:
				break
	_plates.append(slot)
	occupied.append(slot.grow(1))
	for i in effects.size():
		var column := i % per_row
		var n := mini(per_row, effects.size() - i + column)
		var x := slot.get_center().x + (column - n * 0.5) * step
		var y := slot.position.y + floori(float(i) / per_row) * step
		var rect := Rect2(Vector2(x, y).round(), Vector2.ONE * maxi(1, step - 1))
		icons.append({"rect": rect, "unit": unit, "icon": effects[i]})


func _intent(view: BattleMapView, threat: BattleThreat, font: Font, safe: Rect2, pitch: float) -> void:
	var unit := threat.source
	var origin := view.map_to_screen(unit.position)
	var body := BattleFigureDraw.bounds(view, unit)
	var anchor := Vector2(origin.x, body.position.y - 7)
	var limit := clampf(pitch * 0.43, 10, 34)
	var full := BattleThreatOverlay.extent(font, threat, view.observing)
	var compact := BattleThreatOverlay.compact_size(threat, pitch)
	# 仅在棋子头顶附近试放。挤在一起时保留图标和主伤害，完整行动通过悬停和详情查看。
	for size in [full, compact]:
		var preferred := Rect2((anchor - Vector2(size.x * 0.5, size.y)).round(), size)
		if size == full and size.x > safe.size.x:
			continue
		for offset in [Vector2.ZERO, Vector2(0, -10), Vector2(-limit, 0), Vector2(limit, 0)]:
			var rect := Rect2((preferred.position + offset).round(), size)
			if _available(rect, safe):
				_add(rect, unit, origin, threat, size == compact, rect != preferred)
				return
	# 队列纵向重叠时，贴近本人的头肩，在局部取遮挡最少的位置。绝不把标记推向远处的空位。
	var fallback := Rect2()
	var least_overlap := INF
	var best := INF
	for offset in [Vector2.ZERO, Vector2(0, -14), Vector2(0, 10), Vector2(-limit, 0),
			Vector2(limit, 0), Vector2(-limit, 10), Vector2(limit, 10), Vector2(0, compact.y)]:
		var rect := Rect2((anchor + offset - Vector2(compact.x * 0.5, compact.y)).round(), compact)
		if not safe.encloses(rect):
			continue
		# 固定文字与可点击图标优先。即使名牌仅重叠一像素，也优先找不相交的位置。
		var overlap := 0.0
		for other in _plates:
			overlap += rect.intersection(other).get_area()
		if overlap > least_overlap:
			continue
		var cost: float = offset.length()
		for other in occupied:
			cost += rect.intersection(other).get_area()
		if overlap < least_overlap or cost < best:
			least_overlap = overlap
			best = cost
			fallback = rect
	# 头部贴住窗口上沿时，意图仍要留在画面里。
	if not fallback.has_area() and safe.has_point(origin) and safe.size.x >= compact.x and safe.size.y >= compact.y:
		var position := anchor - Vector2(compact.x * 0.5, compact.y)
		fallback = Rect2(position.clamp(safe.position, safe.end - compact), compact)
	if fallback.has_area():
		_add(fallback, unit, origin, threat, true, absf(fallback.get_center().x - anchor.x) > 5)


func _available(rect: Rect2, safe: Rect2) -> bool:
	if not safe.encloses(rect):
		return false
	for other in occupied:
		if rect.intersects(other):
			return false
	return true
