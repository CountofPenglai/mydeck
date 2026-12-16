extends RefCounted
class_name CathedralMoves

## 同一圣徽的两种牌固定相差四项。声明时筛选一次，执行中不再检查廊柱完整性。
const MIRACLES := [&"god_blades", &"god_wing", &"god_shield", &"god_cup", &"god_rain", &"god_fall", &"god_strip", &"god_thirst"]
const CARDS := [CardIds.ENEMY_GOD_BLADES, CardIds.ENEMY_GOD_WING, CardIds.ENEMY_GOD_SHIELD, CardIds.ENEMY_GOD_CUP,
	CardIds.ENEMY_GOD_RAIN, CardIds.ENEMY_GOD_FALL, CardIds.ENEMY_GOD_STRIP, CardIds.ENEMY_GOD_THIRST]


static func permits(u: BattleUnitState, id: StringName) -> bool:
	var i := MIRACLES.find(id)
	if i < 0:
		return false
	return CathedralBattle.has_badge(u, CathedralBattle.BADGES[i % 4]) == (i < 4)


static func weight(c: BattleController, u: BattleUnitState, id: StringName, base: float) -> float:
	var last := u.enemy_state.last_move_id
	if id in MIRACLES:
		return base * 0.25 if MIRACLES.has(last) and MIRACLES.find(last) % 4 == MIRACLES.find(id) % 4 else base
	var distance := EnemyTendencyRules.nearest_distance(c, u, u.cell)
	match id:
		&"paladin_double":
			return base * (2.0 if distance == 1 else 1.0) * (0.5 if last == id else 1.0)
		&"paladin_press":
			return base * (1.5 if distance >= 2 else 1.0) * (0.5 if last == id else 1.0)
		&"paladin_verdict":
			return base * (1.5 if distance >= 3 else 1.0)
	return base


static func coverage(c: BattleController, u: BattleUnitState, id: StringName, cell: Vector2i) -> int:
	if id == &"paladin_press":
		return BattleHexLines.opponents(c, u, fan(c, u, cell)).size()
	if id == &"god_blades":
		return BattleHexLines.opponents(c, u, c.map_data.get_cells_in_range(cell, u.get_attack_range())).size()
	return 0


static func positioning(c: BattleController, u: BattleUnitState, id: StringName, cell: Vector2i) -> float:
	if id == &"paladin_guard" and c.cathedral != null:
		var distance := 999
		for p in c.cathedral.pillars:
			if p.is_active():
				distance = mini(distance, c.map_data.get_distance(cell, p.cell))
		return -3.0 * distance if distance < 999 else 0.0
	return 10.0 * coverage(c, u, id, cell)


static func fan(c: BattleController, u: BattleUnitState, origin: Vector2i) -> Array[Vector2i]:
	var best: Array[Vector2i] = []
	var score := -1
	for direction in 6:
		var area := BattleHexLines.fan(c.map_data, origin, direction, 2)
		var hits := BattleHexLines.opponents(c, u, area).size()
		if hits > score:
			best = area
			score = hits
	return best


static func landing(c: BattleController, u: BattleUnitState, t: BattleUnitState) -> Vector2i:
	var best := BattleHexGrid.INVALID_CELL
	var score := -INF
	for cell in c.map_data.get_cells_in_range(t.cell, 1):
		if cell == t.cell or cell == u.cell or not BattlePathfinder.can_land(c, u, cell):
			continue
		var count := coverage(c, u, &"god_blades", cell)
		var value := count * 100.0 - EnemyOpeningMovementPlanner.landing_damage(c, u, cell)
		if value > score:
			best = cell
			score = value
	return best


static func select_target(c: BattleController, u: BattleUnitState, wing: bool) -> BattleUnitState:
	var candidates: Array = []
	for t in c.get_opposing_units(u):
		if t.is_deployed and u.cell_distance_to(t) <= 5 and (not wing or landing(c, u, t) != BattleHexGrid.INVALID_CELL):
			candidates.append(t)
	return EnemyTargetSelectionService.select(c, u, candidates) as BattleUnitState


static func warn(c: BattleController, u: BattleUnitState, d: EnemyIntentDeclaration, id: StringName) -> void:
	d.target_visibility = EnemyIntentDeclaration.TargetVisibility.EXPLICIT
	d.target_source = EnemyIntentDeclaration.TargetSource.DECLARATION
	d.warning_origin = u.cell
	if id == CardIds.ENEMY_GOD_WING:
		d.target_kind = EnemyIntentDeclaration.TargetKind.UNIT
		var t := select_target(c, u, true)
		if t != null:
			d.target_ids = PackedInt64Array([t.unit_id])
		return
	d.target_kind = EnemyIntentDeclaration.TargetKind.AREA
	if id == CardIds.ENEMY_GOD_RAIN:
		# 红区只画一次，实际结算保留每把剑各自的位置。
		for t in c.get_opposing_units(u):
			if t.is_deployed:
				d.target_cells.append(t.cell)
				for cell in c.map_data.get_cells_in_range(t.cell, 1):
					if not d.warning_cells.has(cell):
						d.warning_cells.append(cell)
		return
	var best := -1
	for direction in 6:
		var area: Array[Vector2i]
		var landing_cell := BattleHexGrid.INVALID_CELL
		if id == CardIds.ENEMY_GOD_FALL:
			var line := BattleHexCharge.trace(c, u, direction, 6)
			area = BattleHexLines.cells(c.map_data, u.cell, direction, line.cells.size(), 3)
			landing_cell = line.path.back()
		else:
			area = BattleHexLines.cells(c.map_data, u.cell, direction, 6)
		var score := BattleHexLines.opponents(c, u, area).size() * 100 + area.size()
		if score <= best:
			continue
		best = score
		d.warning_direction = direction
		d.warning_cells = area.duplicate()
		if landing_cell != BattleHexGrid.INVALID_CELL:
			d.target_cells = [landing_cell]
			d.warning_path = area.duplicate()
			for cell in c.map_data.get_cells_in_range(landing_cell, 1):
				if not d.warning_cells.has(cell):
					d.warning_cells.append(cell)
