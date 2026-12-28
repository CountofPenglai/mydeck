extends RefCounted
class_name BastionInfantry

## 循环按公开声明推进。被打断仍换招，纯移动不改变招式顺序。
const CYCLES := {
	&"fortress_crossbow": [&"fortress_snipe", &"fortress_load"],
	&"gray_shield_guard": [&"wall_advance", &"wall_watch"],
}


static func record(state: EnemyState, id: StringName) -> void:
	var cycle: Array = CYCLES.get(state.enemy_data.archetype_id, [])
	if cycle.has(id):
		state.runtime_state.next_attack = cycle[1 - cycle.find(id)]


static func permits(u: BattleUnitState, move: EnemyMoveDefinition) -> bool:
	var state := u.enemy_state
	var id := state.enemy_data.archetype_id
	if id == &"holy_spearman":
		return (u.turn_serial == 2) == (move.move_id == &"holy_bloom")
	if CYCLES.has(id):
		return move.move_id == state.runtime_state.get("next_attack", CYCLES[id][0])
	return true


static func allies(c: BattleController, u: BattleUnitState, origin: Vector2i, radius: int) -> Array[BattleUnitState]:
	var result: Array[BattleUnitState] = []
	for t in c.units:
		if t != u and t.is_alive() and t.is_deployed and t.faction == u.faction and c.map_data.get_distance(origin, t.cell) <= radius:
			result.append(t)
	return result


static func bandages(c: BattleController, u: BattleUnitState) -> Array[BattleUnitState]:
	return MartinCompanion.recipients(c, u)


static func missing(t: BattleUnitState) -> int:
	return maxi(0, t.get_max_health() - t.get_current_health())


static func adjacent_count(c: BattleController, u: BattleUnitState, cell: Vector2i) -> int:
	return BattleHexLines.opponents(c, u, c.map_data.get_cells_in_range(cell, 1)).size()


static func wall_score(c: BattleController, u: BattleUnitState, cell: Vector2i) -> int:
	var threatened := adjacent_count(c, u, cell)
	if threatened == 0:
		return 0
	return (20 if threatened >= 2 else 10) + (0 if allies(c, u, cell, 1).is_empty() else 5)


## 横扫须预留整招费用；突刺可以用剩余 AP 疾跑。两种落点都按下一回合预算和水域费用判定。
static func _sweep_weight(c: BattleController, u: BattleUnitState, costs: EnemyMovementCosts) -> int:
	var hits := 0
	for move in u.enemy_state.enemy_data.moves:
		if move.move_id == &"holy_sweep":
			for cell in EnemyMovePosition.origins(c, u, move, u.get_max_ap(c.config), costs, true):
				hits = maxi(hits, HolySpearEffect.sweep(c, u, cell).size())
				if hits >= 3:
					return 70
			break
	return 40 if hits == 2 else 0


static func weight(c: BattleController, u: BattleUnitState, move: EnemyMoveDefinition, targets: Array, costs: EnemyMovementCosts, base: int) -> int:
	match move.move_id:
		&"holy_sweep":
			return _sweep_weight(c, u, costs)
		&"holy_stab":
			var stab := 100 - _sweep_weight(c, u, costs)
			for cell in EnemyMovePosition.origins(c, u, move, u.get_max_ap(c.config), costs, true):
				for t in HolySpearEffect.sweep(c, u, cell):
					if targets.has(t) and not HolySpearEffect.supporters(c, u, t, cell).is_empty():
						return stab + 30
			return stab
		&"martin_bandage", &"martin_pray":
			var eligible := bandages(c, u)
			var recovery := 0
			for t in eligible:
				recovery += mini(4, missing(t))
			var chance := eligible.size() * 30
			if move.move_id == &"martin_pray":
				return 100 - chance
			return chance + (60 if recovery >= 8 else (30 if recovery >= 4 else 0))
	return base


static func opening_score(c: BattleController, u: BattleUnitState, id: StringName, cell: Vector2i, targets: Array) -> float:
	match id:
		&"wall_watch":
			return 5.0 * allies(c, u, cell, 1).size()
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
