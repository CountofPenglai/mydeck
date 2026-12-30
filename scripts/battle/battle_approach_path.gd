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


## 向目标前进至多指定步数。招式可提供落点评分，不能借此越过路径与距离限制。
static func approach(c: BattleController, u: BattleUnitState, limit: int, prefer_group := false, landing_score := Callable()) -> Array[Vector2i]:
	var path: Array[Vector2i] = [u.cell]
	var target: Variant = EnemyTargetSelectionService.select(c, u, c.get_opposing_units(u).filter(func(t): return t.is_deployed))
	if target == null:
		return path
	var best := -INF
	var initial_distance := c.map_data.get_distance(u.cell, target.cell)
	for cell in c.map_data.get_cells_in_range(u.cell, limit):
		var distance := c.map_data.get_distance(cell, target.cell)
		if distance > initial_distance:
			continue
		var candidate := BattleCardPathMovement.query_path(c, u, u.cell, cell, limit)
		if candidate.is_empty():
			continue
		var value := -float(distance) - 0.01 * candidate.size()
		if landing_score.is_valid():
			value += float(landing_score.call(cell))
		if prefer_group:
			value += 10.0 * BattleHexLines.opponents(c, u, c.map_data.get_cells_in_range(cell, 1)).size()
		if value > best:
			path = candidate
			best = value
	return path
