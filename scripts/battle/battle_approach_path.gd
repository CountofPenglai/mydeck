extends RefCounted
class_name BattleApproachPath

## 突进以最短的实际步数到达相邻格。不同于可任选身后落点的普通冲锋，不能额外绕两步。
static func adjacent(c: BattleController, u: BattleUnitState, origin: Vector2i, center: Vector2i, limit: int) -> Array[Vector2i]:
	var best: Array[Vector2i] = []
	var distance := c.map_data.get_distance(origin, center)
	if distance > limit + 1:
		return best
	if distance == 1:
		return [origin]
	for cell in BattleHexGrid.neighbors(center):
		if c.map_data.get_distance(origin, cell) > limit:
			continue
		var path := BattleCardPathMovement.query_path(c, u, origin, cell, limit)
		if not path.is_empty() and (best.is_empty() or best.size() > path.size()):
			best = path
			if path.size() == distance:
				break
	return best


## 向目标前进至多指定步数。可额外偏好能同时威胁更多对手的落点。
static func approach(c: BattleController, u: BattleUnitState, limit: int, prefer_group := false) -> Array[Vector2i]:
	var path: Array[Vector2i] = [u.cell]
	var target: Variant = EnemyTargetSelectionService.select(c, u, c.get_opposing_units(u).filter(func(t): return t.is_deployed))
	if target == null:
		return path
	var best := -INF
	for cell in c.map_data.get_cells_in_range(u.cell, limit):
		var candidate := BattleCardPathMovement.query_path(c, u, u.cell, cell, limit)
		if candidate.is_empty():
			continue
		var value := -float(c.map_data.get_distance(cell, target.cell)) - 0.01 * candidate.size()
		if prefer_group:
			value += 10.0 * BattleHexLines.opponents(c, u, c.map_data.get_cells_in_range(cell, 1)).size()
		if value > best:
			path = candidate
			best = value
	return path
