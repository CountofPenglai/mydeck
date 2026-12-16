extends RefCounted
class_name BastionInfantry

## 固定回合在加权之前筛选。弩手是否装填与上次招式分开记录，插入施咒不会改变弹药。
static func permits(u: BattleUnitState, move: EnemyMoveDefinition) -> bool:
	var state := u.enemy_state
	match state.enemy_data.archetype_id:
		&"holy_spearman":
			return (u.turn_serial == 2) == (move.move_id == &"holy_bloom")
		&"fortress_crossbow":
			return move == state.curse_move or (move.move_id == &"fortress_load") == state.runtime_state.has("unloaded")
	return true


static func allies(c: BattleController, u: BattleUnitState, origin: Vector2i, radius: int) -> Array[BattleUnitState]:
	var result: Array[BattleUnitState] = []
	for t in c.units:
		if t != u and t.is_alive() and t.is_deployed and t.faction == u.faction and c.map_data.get_distance(origin, t.cell) <= radius:
			result.append(t)
	return result


static func bandages(c: BattleController, u: BattleUnitState) -> Array[BattleUnitState]:
	var result := allies(c, u, u.cell, 3)
	result.sort_custom(func(a, b): return missing(a) > missing(b) if missing(a) != missing(b) else a.unit_id < b.unit_id)
	var selected: Array[BattleUnitState] = []
	for t in result:
		if missing(t) > 0 and selected.size() < 2:
			selected.append(t)
	return selected


static func missing(t: BattleUnitState) -> int:
	return maxi(0, t.get_max_health() - t.get_current_health())


static func adjacent_count(c: BattleController, u: BattleUnitState, cell: Vector2i) -> int:
	return BattleHexLines.opponents(c, u, c.map_data.get_cells_in_range(cell, 1)).size()


static func wall_score(c: BattleController, u: BattleUnitState, cell: Vector2i) -> int:
	var threatened := adjacent_count(c, u, cell)
	if threatened == 0:
		return 0
	return (20 if threatened >= 2 else 10) + (0 if allies(c, u, cell, 1).is_empty() else 5)


static func weight(c: BattleController, u: BattleUnitState, move: EnemyMoveDefinition, targets: Array, costs: EnemyMovementCosts, base: int) -> int:
	match move.move_id:
		&"wall_advance":
			return 20 if adjacent_count(c, u, u.cell) == 0 else 10
		&"wall_watch":
			var best := 0
			var free := u.get_max_ap(c.config) - EnemyMovePosition.reserve(c, u, move, u.get_max_ap(c.config))
			for cell in EnemyMovePosition.origins(c, u, move, free, costs):
				best = maxi(best, wall_score(c, u, cell))
			return best
		&"holy_stab":
			var count := 0
			for t in targets:
				if t is BattleUnitState:
					count = maxi(count, HolySpearEffect.supporters(c, u, t, u.cell).size())
			return 10 + 15 * mini(2, count)
		&"holy_sweep":
			return [0, 5, 30, 50][mini(3, adjacent_count(c, u, u.cell))]
		&"martin_bandage":
			var recovery := 0
			for t in bandages(c, u):
				recovery += mini(4, missing(t))
			return 25 if recovery >= 7 else (15 if recovery >= 4 else (5 if recovery > 0 else 0))
	return base


static func opening_score(c: BattleController, u: BattleUnitState, id: StringName, cell: Vector2i, targets: Array) -> float:
	match id:
		&"wall_watch":
			return 10.0 * wall_score(c, u, cell)
		&"holy_sweep":
			return 20.0 * HolySpearEffect.sweep(c, u, cell).size()
		&"holy_stab":
			return 8.0 * HolySpearEffect.supporters(c, u, targets[0], cell).size()
	return 0.0


static func spacing(c: BattleController, u: BattleUnitState, cell: Vector2i, distance: int) -> float:
	match u.enemy_state.enemy_data.archetype_id:
		&"fortress_crossbow":
			var score := 1.0 if distance == 4 else 0.0
			for t in allies(c, u, cell, 1):
				if t.enemy_state != null and t.enemy_state.enemy_data.archetype_id == &"gray_shield_guard":
					return score + 0.5
			return score
		&"field_priest":
			return minf(distance, 5) + (2.0 if not allies(c, u, cell, 3).is_empty() else 0.0)
		&"gray_shield_guard":
			return 0.5 if not allies(c, u, cell, 1).is_empty() else 0.0
	return 0.0


## 按完整武器打击触发一次，包含护甲完全抵消的情况。逃跑沿逐格路径结算。
static func struck(c: BattleController, victim: BattleUnitState, attacker: BattleUnitState, range_type: int) -> void:
	if victim.enemy_state == null or victim.enemy_state.enemy_data.archetype_id != &"field_priest" or range_type != EquipmentData.WeaponRangeType.MELEE:
		return
	var state := victim.enemy_state.runtime_state
	if state.get("scatter_round", -1) == c.battle_round:
		return
	state.scatter_round = c.battle_round
	c.enqueue_trigger(Callable(BastionInfantry, "scatter"), [c, victim, attacker], BattleEffectPriority.BENEFIT, "一哄而散")


static func scatter(c: BattleController, u: BattleUnitState, attacker: BattleUnitState) -> void:
	if not u.is_alive() or not u.can_start_voluntary_movement():
		return
	var farthest := u.cell_distance_to(attacker)
	var path: Array[Vector2i] = []
	for cell in c.map_data.get_cells_in_range(u.cell, 2):
		var distance := c.map_data.get_distance(cell, attacker.cell)
		if distance <= farthest:
			continue
		var candidate := BattleCardPathMovement.query_path(c, u, u.cell, cell, 2)
		if not candidate.is_empty():
			path = candidate
			farthest = distance
	if not path.is_empty():
		BattleCardPathMovement.execute(c, u, path, "一哄而散")
