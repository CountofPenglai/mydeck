extends RefCounted
class_name HighPriestRules

## 主祭只在上个回合结束时选择下一招，错过大潮不改变四回合节拍。
static func scheduled(u: BattleUnitState, id: StringName) -> bool:
	return ((u.turn_serial + 1) % 4 == 0) == (id == &"lake_wave")


static func wet_allies(c: BattleController, u: BattleUnitState) -> Array[BattleUnitState]:
	var result: Array[BattleUnitState] = []
	for t in c.units:
		if t != u and t.faction == u.faction and t.is_alive() and t.is_deployed and BattleCombatConditions.on_water(c, t.cell):
			result.append(t)
	return result


static func heal_target(targets: Array) -> BattleUnitState:
	var best: BattleUnitState
	for t in targets:
		if t.get_current_health() < t.get_max_health() and (best == null or EnemyTendencyRules.health_ratio(t) < EnemyTendencyRules.health_ratio(best)):
			best = t
	return best


## 中心命中优先，同等仇恨下再考虑为未得水的同伴铺水。
static func spring_at(c: BattleController, u: BattleUnitState, cell: Vector2i) -> Dictionary:
	var hit: BattleUnitState
	var dry := false
	for t in c.units:
		if not t.is_deployed or not t.is_alive() or t == u:
			continue
		if t.faction != u.faction and t.get_occupied_cells().has(cell):
			hit = t
		elif t.faction == u.faction and c.map_data.get_distance(t.cell, cell) <= 2 and not BattleCombatConditions.on_water(c, t.cell):
			dry = true
	return {"target": hit, "dry": dry}


static func spring_score(c: BattleController, u: BattleUnitState, cell: Vector2i) -> float:
	var coverage := spring_at(c, u, cell)
	var score := 100.0 * BattleHexLines.opponents(c, u, c.map_data.get_cells_in_range(cell, 2)).size()
	if coverage.target != null:
		score += EnemyTargetSelectionService.score(c, u, coverage.target)
	return score + int(coverage.dry)


static func weight(c: BattleController, u: BattleUnitState, id: StringName, targets: Array, base: int) -> int:
	match id:
		&"lake_bless":
			var count := wet_allies(c, u).size()
			return 0 if count == 0 else (12 if count >= 2 else 10)
		&"lake_heal":
			var t := heal_target(targets)
			if t == null or u.get_current_health() <= LakeHealEffect.AMOUNT:
				return 0
			return 30 if EnemyTendencyRules.health_ratio(t) < 0.5 else 10
		&"lake_spring":
			var value := 0
			for center in targets:
				var coverage := spring_at(c, u, center)
				if coverage.target != null and coverage.dry:
					return 12
				if coverage.target != null or coverage.dry:
					value = 10
			return value
	return base


static func wave_plan(c: BattleController, u: BattleUnitState) -> Dictionary:
	var axis := 0
	var best: Array[Vector2i] = []
	var score := -1
	for direction in 6:
		var area := wave_area(c.map_data, u.cell, direction)
		var hits := BattleHexLines.opponents(c, u, area).size()
		if hits > score or (hits == score and area.size() > best.size()):
			axis = direction
			best = area
			score = hits
	return {"direction": axis, "area": best}


## 六边形交错行取最贴近垂直轴的列起点。每列单独检测永久障碍。
static func wave_area(map: BattleMapData, origin: Vector2i, axis: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var forward := BattleHexGrid.AXIAL_DIRECTIONS[axis]
	for lane in range(-3, 4):
		var offset := BattleHexGrid.AXIAL_DIRECTIONS[posmod(axis + signi(lane), 6)] * absi(lane)
		var start := BattleHexGrid.offset_to_axial(origin) + offset - forward * (1 + absi(lane) / 2)
		var entered := false
		for n in 8:
			var cell := BattleHexGrid.axial_to_offset(start + n * forward)
			if map.get_cell_kind(cell) == BattleMapData.CellKind.OUTSIDE and not entered:
				continue
			if map.blocks_static_sight(cell):
				break
			cells.append(cell)
			entered = true
	return cells
