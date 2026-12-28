extends RefCounted
class_name SiegeGeometry

## 只读选向、选点与落点评分。点名只记单位编号，区域只记坐标。
static func target(c: BattleController, id: int) -> BattleUnitState:
	for unit in c.units:
		if unit.unit_id == id and unit.is_alive() and unit.is_deployed:
			return unit
	return null


static func priority(c: BattleController, u: BattleUnitState, wounded := false, cluster := false) -> BattleUnitState:
	var best: BattleUnitState
	var score := -INF
	for t in c.get_opposing_units(u):
		if not t.is_alive() or not t.is_deployed:
			continue
		var value := EnemyTargetSelectionService.score(c, u, t)
		if wounded and EnemyTendencyRules.health_ratio(t) <= 0.5:
			value += 100
		if cluster:
			value += 100 * BattleHexLines.opponents(c, u, c.map_data.get_cells_in_range(t.cell, 1)).size()
		if value > score:
			best = t
			score = value
	return best


## 先求重锤兵能覆盖主目标的路线，再选择将尽可能多的敌人推入路线的方向。
static func breach(c: BattleController, leader: BattleUnitState, hammer: BattleUnitState, t: BattleUnitState, o: SiegeOrder) -> void:
	o.push_direction = o.direction
	if hammer == null:
		return
	o.origin = hammer.cell
	o.direction = BattleHexGrid.direction_index(hammer.cell, t.cell)
	var line := BattleHexCharge.trace(c, hammer, o.direction, 7, hammer.cell, {"width": 3, "piercing": true, "bonus": 4})
	o.route.assign(line.cells)
	var score := -INF
	for d in 6:
		var value := 0.0
		for opponent in c.get_opposing_units(leader):
			if not opponent.is_deployed or not opponent.is_alive():
				continue
			var from := BattleForcedMovement.next_cell(opponent.cell, -BattleHexGrid.AXIAL_DIRECTIONS[d])
			var end := BattleForcedMovement.projected_push(c, opponent, from, 2, leader)
			if o.route.has(end):
				value += 3 if opponent == t else 1
		if value > score:
			score = value
			o.push_direction = d


static func bomb_sites(c: BattleController, leader: BattleUnitState, bomber: BattleUnitState, o: SiegeOrder) -> void:
	# 两枚定点弹须能从同一个合法起手格投出，实际执行时会重新求落点。
	var aim := target(c, o.target).cell
	var area := BattleHexLines.sector(c, leader.cell, o.direction, 4)
	var origins: Array[Vector2i] = [bomber.cell]
	if bomber.can_start_voluntary_movement():
		for cell in EnemyMovementCosts.new(c, bomber, true, true).reachable_cells(0):
			if BattlePathfinder.can_land(c, bomber, cell):
				origins.append(cell)
	var can_throw := func(origin: Vector2i, cell: Vector2i):
		return AttackComponentRules.can_aim(c, bomber, origin, cell, 6, CardEnums.AttackMode.THROWN)
	for first in [true, false]:
		var best := BattleHexGrid.INVALID_CELL
		var score := -INF
		for cell in c.map_data.get_all_cells():
			if first and not area.has(cell):
				continue
			if not first and not o.centers.is_empty() and c.map_data.get_distance(o.centers[0], cell) < 3:
				continue
			if not origins.any(func(origin): return can_throw.call(origin, cell)):
				continue
			var hits := BattleHexLines.opponents(c, bomber, c.map_data.get_cells_in_range(cell, 1))
			var value := hits.size() * 10 - c.map_data.get_distance(cell, aim)
			if value > score:
				best = cell
				score = value
		if best != BattleHexGrid.INVALID_CELL:
			o.centers.append(best)
			origins = origins.filter(func(origin): return can_throw.call(origin, best))


static func direction(c: BattleController, u: BattleUnitState, origin: Vector2i, o: SiegeOrder) -> int:
	var t := target(c, o.target)
	return BattleHexGrid.direction_index(origin, t.cell) if t != null else maxi(0, o.direction)


## 预警、响应与实际命中共用这套扇形。预警跟随当前站位，第一刀出手后才固定第二刀的基准方向。
static func sector_direction(c: BattleController, u: BattleUnitState, o: SiegeOrder, card_id: StringName) -> int:
	if card_id == CardIds.ENEMY_SIEGE_EARTH:
		return o.direction
	var d := direction(c, u, u.cell, o)
	if card_id in [CardIds.ENEMY_SIEGE_BREACH, CardIds.ENEMY_SIEGE_HAND]:
		return d
	if o.sweep_direction >= 0:
		d = o.sweep_direction
	if card_id in [CardIds.ENEMY_SIEGE_RIGHT, CardIds.ENEMY_SIEGE_BLADE]:
		d = (d + 1) % 6
	return d


static func sector(c: BattleController, u: BattleUnitState, o: SiegeOrder, card_id: StringName) -> Array[Vector2i]:
	var d := sector_direction(c, u, o, card_id)
	var reach := 2
	if card_id == CardIds.ENEMY_SIEGE_EARTH:
		reach = 4
	elif card_id in [CardIds.ENEMY_SIEGE_BREACH, CardIds.ENEMY_SIEGE_HAND]:
		reach = 3
	return BattleHexLines.sector(c, u.cell, d, reach)


static func position_score(c: BattleController, u: BattleUnitState, cell: Vector2i, id: StringName, o: SiegeOrder) -> float:
	var t := target(c, o.target)
	# 点名与锁区独立。即使追踪弹失去目标，仍要为两发定点弹走到射程内。
	if id in [&"siege_fire", &"siege_fragment"]:
		var covered := int(t != null and AttackComponentRules.can_aim(c, u, cell, t.cell, 6, CardEnums.AttackMode.THROWN))
		for site in o.centers:
			covered += int(AttackComponentRules.can_aim(c, u, cell, site, 6, CardEnums.AttackMode.THROWN))
		return 50.0 * covered
	if t == null:
		return 0.0
	var d := direction(c, u, cell, o)
	var distance := c.map_data.get_distance(cell, t.cell)
	match id:
		&"siege_assist", &"siege_dance":
			var left := BattleHexLines.sector(c, cell, d, 2)
			var right := BattleHexLines.sector(c, cell, (d + 1) % 6, 2)
			return 100.0 * (int(left.has(t.cell)) + int(right.has(t.cell))) - distance
		&"siege_shoulder", &"siege_chase":
			var line := BattleHexCharge.aim(c, u, t.cell, 4, cell, {"piercing": false, "bonus": 3}) if id == &"siege_chase" else BattleHexCharge.trace(c, u, d, 4, cell, {"piercing": false})
			return 50.0 * int(line.cells.has(t.cell)) - maxf(0, distance - 4)
		&"siege_defense":
			return -distance
		&"siege_slam":
			return 30.0 * BattleHexLines.opponents(c, u, c.map_data.get_cells_in_range(cell, 2)).size() - distance
		&"siege_earth":
			var earth := BattleHexLines.sector(c, cell, o.direction, 4)
			return 50.0 * int(not o.centers.is_empty() and earth.has(o.centers[0])) + 10.0 * BattleHexLines.opponents(c, u, earth).size()
	return 20.0 * BattleHexLines.opponents(c, u, BattleHexLines.sector(c, cell, d, 3)).size() - distance
