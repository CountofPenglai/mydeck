extends RefCounted
class_name BattleTokenLabels

## 头像先占位，再放生命和意图。移动花费标注读取同一组矩形，避免挤掉战斗信息。
var occupied: Array[Rect2] = []
var labels: Array[Dictionary] = []


func _init(view: BattleMapView, font: Font) -> void:
	var actors: Array[BattleUnitState] = []
	var viewport := Rect2(Vector2.ZERO, view.size)
	for unit in view.controller.units:
		if not unit.is_deployed or not unit.is_alive():
			continue
		var center := view.map_to_screen(unit.position)
		var radius := view._display_token_radius(unit) * view.view_zoom + 5.0
		var portrait := Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)
		if not viewport.intersects(portrait):
			continue
		occupied.append(portrait)
		actors.append(unit)
		for cell in unit.get_occupied_cells():
			if cell != unit.cell:
				var position := view.map_to_screen(view.controller.map_data.cell_to_map(cell))
				occupied.append(Rect2(position - Vector2(7, 7), Vector2(14, 14)))
	var safe := view._get_fit_safe_rect()
	for unit in actors:
		_add(view, unit, view._unit_label_rect(unit, font), {}, safe)
	for unit in actors:
		var intent := view._enemy_intent_presentation(unit, font)
		if not intent.is_empty():
			_add(view, unit, intent.rect, intent, safe)


func _add(view: BattleMapView, unit: BattleUnitState, preferred: Rect2, intent: Dictionary, safe: Rect2) -> void:
	var origin := view.map_to_screen(unit.position)
	var radius := view._display_token_radius(unit) * view.view_zoom
	var rect := preferred
	# 只对处在可见区域的单位调整位置，避免把滚出画面的标记堆在屏幕边缘。
	if safe.has_point(origin) and not _available(rect, safe):
		rect = _nearest(origin, radius, preferred, safe)
	occupied.append(rect.grow(3.0))
	labels.append({"rect": rect, "unit": unit, "intent": intent, "origin": origin, "radius": radius, "shifted": rect != preferred})


func _nearest(origin: Vector2, radius: float, preferred: Rect2, safe: Rect2) -> Rect2:
	var half := preferred.size * 0.5
	var gap := Vector2.ONE * (radius + 8.0) + half
	for extra in [0.0, 28.0, 56.0, 84.0, 112.0]:
		for direction in [Vector2.UP, Vector2.DOWN, Vector2.RIGHT, Vector2.LEFT, Vector2(1, -1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var candidate := Rect2(origin + direction * (gap + Vector2.ONE * extra) - half, preferred.size)
			if _available(candidate, safe):
				return candidate
	return preferred


func _available(rect: Rect2, safe: Rect2) -> bool:
	if not safe.encloses(rect):
		return false
	for other in occupied:
		if rect.intersects(other):
			return false
	return true
