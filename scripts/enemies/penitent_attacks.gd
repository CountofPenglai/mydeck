extends RefCounted
class_name PenitentAttacks

## 两种抓取共用落点与预判。常态看友军火力和隔离，失控只看玩家人数。
static func landing(c: BattleController, u: BattleUnitState, victim: BattleUnitState, origin: Vector2i, wild: bool) -> Dictionary:
	var best := {"cell": BattleHexGrid.INVALID_CELL, "count": 0, "value": -INF}
	for cell in c.map_data.get_cells_in_range(origin, 5 if wild else 4):
		if cell == origin or cell == victim.cell or not BattlePathfinder.can_land(c, victim, cell):
			continue
		var count := int(wild and victim.faction != u.faction)
		var isolation := 99
		for t in c.units:
			if t == u or t == victim or not t.is_deployed or not t.is_alive():
				continue
			var dist := BattleHexGrid.distance(cell, t.cell)
			if t.faction != u.faction:
				isolation = mini(isolation, dist)
				if wild and dist <= 1:
					count += 1
			elif not wild and BattleAttackCoverage.contains_cell(c, t, cell):
				count += 1
		var value := count * 10000 + (0 if wild else isolation * 100) + c.surface_state.entry_damage(cell, victim)
		if value > best.value:
			best = {"cell": cell, "count": count, "value": value}
	return best


static func sector(c: BattleController, u: BattleUnitState, origin: Vector2i) -> Array[Vector2i]:
	var targets := c.get_opposing_units(u).filter(func(t): return t.is_alive() and t.is_deployed and BattleHexGrid.distance(origin, t.cell) <= 2)
	var primary := EnemyTargetSelectionService.select(c, u, targets) as BattleUnitState
	if primary == null:
		return []
	var best: Array[Vector2i] = []
	var count := 0
	for dir in 6:
		var area := BattleHexLines.sector(c, origin, dir, 2)
		if area.has(primary.cell):
			var hits := BattleHexLines.opponents(c, u, area).size()
			if hits > count:
				count = hits
				best = area
	return best


## 血路按完整路线计算不同敌人，不能只在最短路径的终点数人。
static func march(c: BattleController, u: BattleUnitState, blood: bool) -> Array[Vector2i]:
	var path: Array[Vector2i] = [u.cell]
	var best := {"path": path, "score": -INF}
	_visit(c, u, path, blood, best, 0)
	return best.path


static func _visit(c: BattleController, u: BattleUnitState, path: Array[Vector2i], blood: bool, best: Dictionary, slides: int) -> void:
	var cell := path.back() as Vector2i
	var limit := 3 if blood else 2
	var hits := victims(c, u, path, blood)
	var score := hits.size() * 100 - EnemyTendencyRules.nearest_distance(c, u, cell) * 3 - path.size()
	if score > best.score:
		best.path = path.duplicate()
		best.score = score
	if c._get_path_movement_cost(u, path) >= limit or not u.can_start_voluntary_movement():
		return
	for next in BattleHexGrid.neighbors(cell):
		if path.has(next) or not BattlePathfinder.can_land(c, u, next):
			continue
		var size := path.size()
		path.append(next)
		var slide := slides < BattleSurfaceState.SLIDES_PER_MOVE and BattleForcedMovement.enters_ice(c, u, next)
		if slide:
			path.append_array(BattleForcedMovement.slide_cells(c, u, cell, next))
		if c._get_path_movement_cost(u, path) <= limit:
			_visit(c, u, path, blood, best, slides + int(slide))
		path.resize(size)


static func victims(c: BattleController, u: BattleUnitState, path: Array[Vector2i], blood: bool) -> Array[BattleUnitState]:
	if not blood:
		return BattleHexLines.opponents(c, u, sector(c, u, path.back()))
	var result: Array[BattleUnitState] = []
	for t in c.get_opposing_units(u):
		if t.is_alive() and t.is_deployed and path.any(func(cell): return BattleHexGrid.distance(cell, t.cell) <= 1):
			result.append(t)
	return result
