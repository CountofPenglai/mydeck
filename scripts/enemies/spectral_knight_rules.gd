extends RefCounted
class_name SpectralKnightRules

## 只读局势评分。声明才锁定落点与枪线，骑士的冲锋路线始终跟随点名者。
const GUARD := &"spectral_dance"
const VOLLEY := &"spectral_volley"
const RANK := &"spectral_rank"
const CHARGE := &"spectral_charge"
const CHARGE_CENTER := 4
const CHARGE_SIDE := 1
const NEXT := {GUARD: VOLLEY, VOLLEY: RANK, RANK: CHARGE, CHARGE: GUARD}
const OPENING := {GUARD: 35, VOLLEY: 25, RANK: 20, CHARGE: 20}


static func permits(u: BattleUnitState, move: EnemyMoveDefinition) -> bool:
	return OPENING.has(move.move_id) and move.move_id != u.enemy_state.last_move_id


static func charge(c: BattleController, knight: BattleUnitState, target: BattleUnitState) -> Dictionary:
	return BattleHexCharge.towards(c, knight, target, 5, knight.cell, {"width": 3, "center_bonus": CHARGE_CENTER, "bonus": CHARGE_SIDE, "push": 1})


static func predicted_landings(c: BattleController, knight: BattleUnitState, line: Dictionary) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for t in BattleHexLines.opponents(c, knight, line.cells):
		result.append(BattleShoulderAside.projected_position(c, knight, t, line))
	return result


static func weight(c: BattleController, u: BattleUnitState, id: StringName, targets: Array = []) -> float:
	var last := u.enemy_state.last_move_id
	if last == id or not OPENING.has(id):
		return 0
	var value := int(OPENING[id]) if not NEXT.has(last) else 40 if NEXT[last] == id else 10
	var opponents := c.get_opposing_units(u).filter(func(t): return t.is_alive() and t.is_deployed)
	match id:
		GUARD:
			var adjacent := opponents.filter(func(t): return u.cell_distance_to(t) == 1).size()
			value += 25 if adjacent >= 2 else 10 if adjacent == 1 else 0
			value += 10 * int(u.get_current_health() * 2 <= u.get_max_health())
		VOLLEY:
			var both := false
			var low := false
			for target in targets:
				if target is BattleUnitState and _bolts(c, u, target) == 2:
					both = true
					low = low or target.get_current_health() * 4 <= target.get_max_health()
			value += 15 * int(both) + 20 * int(low)
		RANK:
			var covered := 0
			var triple := false
			var points := formation(c, u).values()
			if points.is_empty():
				return 0
			for t in opponents:
				var hits := points.filter(func(cell): return c.map_data.get_distance(t.cell, cell) <= 1).size()
				covered += int(hits > 0)
				triple = triple or hits >= 3
			value += 10 * int(covered >= 2) + 15 * int(triple)
		CHARGE:
			var target := EnemyTargetSelectionService.select(c, u, targets) as BattleUnitState
			if target == null:
				return 0
			var projected := predicted_landings(c, u, charge(c, u, target))
			var count := 0
			var combined := 0
			var slots: Array = u.enemy_state.runtime_state.get("relics", [])
			for index in slots.size():
				if SpectralRelics.ROLES[index] != &"lance":
					continue
				count += 1
				var cell: Vector2i = slots[index].cell
				var dir := SpectralRelics.direction(c, u, cell, projected)
				var cells := BattleHexLines.cells(c.map_data, cell, dir, 6)
				if projected.any(func(p): return cells.has(p)) or not BattleHexLines.opponents(c, u, cells).is_empty():
					combined += 1
			value += 10 * int(count >= 3) + 10 * int(projected.size() >= 2) + 15 * int(combined >= 2)
	return value


static func _bolts(c: BattleController, knight: BattleUnitState, target: BattleUnitState) -> int:
	var total := 0
	var slots: Array = knight.enemy_state.runtime_state.get("relics", [])
	for i in slots.size():
		if SpectralRelics.ROLES[i] != &"bolt":
			continue
		var bolt: Variant = slots[i]
		var origin: Vector2i = bolt.cell
		if bolt is BattleObjectState and c.get_unit_at_cell(origin) != null:
			origin = SpectralRelics.nearest(c, origin)
		var source := bolt as BattleUnitState
		var reach := 6 + c.surface_state.wind_range_bonus(origin) + int(BattleElevation.downhill(c, origin, target.cell))
		if source != null:
			reach = AttackComponentRules.cap_range(source, reach)
		if origin != BattleHexGrid.INVALID_CELL and AttackComponentRules.cell_in_range(c, origin, target.cell, reach, CardEnums.AttackMode.RANGED):
			total += 1
	return total


static func volley_target(c: BattleController, u: BattleUnitState, targets: Array) -> BattleUnitState:
	var best: BattleUnitState
	var maximum := -INF
	for target in targets:
		if not target is BattleUnitState or target.faction == u.faction:
			continue
		var ratio := EnemyTendencyRules.health_ratio(target)
		var value := EnemyTargetSelectionService.score(c, u, target) + 12 * _bolts(c, u, target)
		value += 16 if ratio <= 0.25 else 8 if ratio <= 0.5 else 0
		if value > maximum:
			maximum = value
			best = target
	return best


static func destination(c: BattleController, u: BattleUnitState) -> Vector2i:
	var best := BattleHexGrid.INVALID_CELL
	var best_value := -INF
	for cell in c.map_data.get_cells_in_range(u.cell, 4):
		if cell == u.cell or not BattlePathfinder.can_land(c, u, cell):
			continue
		var nearest := 999
		for item in u.enemy_state.runtime_state.get("relics", []):
			nearest = mini(nearest, c.map_data.get_distance(cell, item.cell))
		var score := 2.0 * EnemyTendencyRules.nearest_distance(c, u, cell) - nearest - EnemyOpeningMovementPlanner.landing_damage(c, u, cell)
		if score > best_value:
			best_value = score
			best = cell
	return best


## 每处落点独立保留。优先覆盖新目标，再叠加同一目标伤害，枪侧翼、剑正面。
static func formation(c: BattleController, u: BattleUnitState) -> Dictionary:
	var slots: Array = u.enemy_state.runtime_state.get("relics", [])
	var selected := {}
	var seen := {}
	var enemies := c.get_opposing_units(u).filter(func(t): return t.is_alive() and t.is_deployed)
	for turn in 3:
		var best := -INF
		var chosen := BattleHexGrid.INVALID_CELL
		var slot := -1
		for cell in c.map_data.get_cells_in_range(u.cell, 3):
			if not SpectralRelics._free(c, cell) or selected.values().has(cell):
				continue
			var value := 0.0
			var flank := 0.0
			var nearest := 999
			for enemy in enemies:
				var distance := c.map_data.get_distance(cell, enemy.cell)
				nearest = mini(nearest, distance)
				if distance <= 1:
					value += 100 if seen.has(enemy) else 140
					flank += absf(float(c.map_data.get_distance(u.cell, cell) - c.map_data.get_distance(u.cell, enemy.cell)))
			for i in slots.size():
				if selected.has(i) or SpectralRelics.ROLES[i] == &"bolt":
					continue
				var sword: bool = SpectralRelics.ROLES[i] == &"sword"
				var score := value - nearest + (flank if sword else -flank)
				if sword and c.map_data.get_distance(u.cell, cell) < nearest + 2:
					score += 0.5
				if score > best:
					best = score
					chosen = cell
					slot = i
		if slot < 0:
			break
		selected[slot] = chosen
		for enemy in enemies:
			if c.map_data.get_distance(chosen, enemy.cell) <= 1:
				seen[enemy] = true
	return selected
