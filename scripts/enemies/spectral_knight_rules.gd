extends RefCounted
class_name SpectralKnightRules

## 选招时只读沉睡格与可能命中的敌人。第四回合的施咒窗口不会延后或挤入其他轮次。
static func permits(u: BattleUnitState, move: EnemyMoveDefinition) -> bool:
	var state := u.enemy_state
	if state.curse_move != null and u.turn_serial == 3:
		return move == state.curse_move
	if move == state.curse_move:
		return false
	return move.move_id == &"spectral_dance" or move.move_id != state.last_move_id


static func weight(c: BattleController, u: BattleUnitState, id: StringName) -> float:
	var last := u.enemy_state.last_move_id
	var role: StringName = SpectralRelics.MOVES.get(id, &"")
	if role.is_empty():
		return 10
	var value := 10
	var slots: Array = u.enemy_state.runtime_state.get("relics", [])
	for i in slots.size():
		if SpectralRelics.ROLES[i] != role:
			continue
		var cell: Vector2i = slots[i].cell
		if role == &"lance":
			var dir := SpectralRelics.direction(c, u, cell)
			if not BattleHexLines.opponents(c, u, BattleHexLines.cells(c.map_data, cell, dir, 4)).is_empty():
				value += 5
		else:
			for t in c.get_opposing_units(u):
				if not t.is_deployed or c.map_data.get_distance(cell, t.cell) > SpectralRelics.RANGES[role]:
					continue
				if role == &"sword" or c.targeting.has_line_of_sight(cell, t.cell):
					value += 5
					break
	var distance := EnemyTendencyRules.nearest_distance(c, u, u.cell)
	match role:
		&"sword":
			value += 10 * int(distance in [3, 4]) + 10 * int(last == &"spectral_volley")
		&"lance":
			if HolySpearEffect.aim(c, u, u.cell, false).size() > 0:
				var area := HolySpearEffect.aim(c, u, u.cell, false)
				value += 15 * int(BattleHexLines.opponents(c, u, area).size() >= 2)
			value += 10 * int(last == &"spectral_dance")
		&"bolt":
			value += 10 * int(distance <= 1) + 5 * int(u.get_current_health() * 2 <= u.get_max_health())
			value += 10 * int(last == &"spectral_rank")
	return value if last != id else value * 0.5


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
