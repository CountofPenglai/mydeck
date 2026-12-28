extends RefCounted
class_name BattleTokenLabels

## 全身像按站姿占位，再放生命和意图。出手和受击不使标签抖动。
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
	for unit in actors:
		_add(view, unit, view._unit_label_rect(unit, font), null, safe)
	for threat in threats:
		if not actors.has(threat.source):
			continue
		var panel := BattleThreatOverlay.extent(font, threat, view.observing)
		var center := view.map_to_screen(threat.source.position)
		var top := BattleFigureDraw.bounds(view, threat.source).position.y
		var rect := Rect2(Vector2(center.x - panel.x * 0.5, top - panel.y - 8.0), panel)
		_add(view, threat.source, rect, threat, safe)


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


func _add(view: BattleMapView, unit: BattleUnitState, preferred: Rect2, intent: BattleThreat, safe: Rect2) -> void:
	var origin := view.map_to_screen(unit.position)
	var radius := view._display_token_radius(unit) * view.view_zoom
	var rect := preferred
	# 只对处在可见区域的单位调整位置，避免把滚出画面的标记堆在屏幕边缘。
	if safe.has_point(origin) and not _available(rect, safe):
		rect = _nearest(origin, BattleFigureDraw.bounds(view, unit), preferred, safe)
	occupied.append(rect.grow(3.0))
	labels.append({"rect": rect, "unit": unit, "intent": intent, "origin": origin, "radius": radius, "shifted": rect != preferred})


func _nearest(origin: Vector2, body: Rect2, preferred: Rect2, safe: Rect2) -> Rect2:
	var half := preferred.size * 0.5
	var gap := body.size * 0.5 + Vector2.ONE * 8.0 + half
	for extra in [0.0, 28.0, 56.0, 84.0, 112.0]:
		for direction in [Vector2.UP, Vector2.DOWN, Vector2.RIGHT, Vector2.LEFT, Vector2(1, -1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var candidate := Rect2(body.get_center() + direction * (gap + Vector2.ONE * extra) - half, preferred.size)
			candidate.position = candidate.position.clamp(safe.position, safe.end - preferred.size)
			if _available(candidate, safe):
				return candidate
	# 极密集站位时，在可见区域内选择最近的空位，用引线保留归属。
	var result := preferred
	var distance := INF
	for y in range(ceili(safe.position.y), floori(safe.end.y - preferred.size.y), 14):
		for x in range(ceili(safe.position.x), floori(safe.end.x - preferred.size.x), 18):
			var candidate := Rect2(Vector2(x, y), preferred.size)
			var next := candidate.get_center().distance_squared_to(origin)
			if next < distance and _available(candidate, safe):
				distance = next
				result = candidate
	return result


func _available(rect: Rect2, safe: Rect2) -> bool:
	if not safe.encloses(rect):
		return false
	for other in occupied:
		if rect.intersects(other):
			return false
	return true
