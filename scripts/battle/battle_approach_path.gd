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
