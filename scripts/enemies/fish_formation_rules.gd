extends RefCounted
class_name FishFormationRules

## 以可到达的友军为候选，依次比较生命、围攻和保护对象身份。
const ORDER := {&"high_priest": 3, &"fish_priest": 2, &"fish_champion": 1}


static func priority(c: BattleController, t: BattleUnitState) -> int:
	var surrounded := BattleHexLines.opponents(c, t, BattleHexGrid.neighbors(t.cell)).size() >= 2
	var base := int(ORDER.get(t.enemy_state.enemy_data.archetype_id, 0)) if t.enemy_state != null else 0
	return base + 10 * int(surrounded) + 20 * int(t.get_current_health() * 4 <= t.get_max_health())


static func cover_target(c: BattleController, targets: Array) -> BattleUnitState:
	var best: BattleUnitState
	for t in targets:
		if best == null or priority(c, t) > priority(c, best):
			best = t
	return best


static func blessing_score(t: BattleUnitState) -> float:
	var plan := t.enemy_state.intent_plan if t.enemy_state != null else null
	if plan != null and not plan.is_finished() and plan.move != null and plan.move.move_id in [&"champion_charge", &"champion_cleave", &"guard_bash", &"fish_pounce"]:
		return 20.0
	return 10.0


static func _rain(c: BattleController, u: BattleUnitState, center: Vector2i) -> int:
	var dry := 0
	var wounded := 0
	var score := 0
	for t in c.units:
		if t.faction != u.faction or not t.is_deployed or not t.is_alive() or c.map_data.get_distance(center, t.cell) > 2:
			continue
		dry += int(not BattleCombatConditions.on_water(c, t.cell))
		wounded += int(t.get_current_health() < t.get_max_health())
		score += mini(5, t.get_max_health() - t.get_current_health())
	return 100 * int(dry > 0 or wounded > 1) + dry * 5 + score


static func tide_center(c: BattleController, u: BattleUnitState, centers: Array) -> Vector2i:
	var best := BattleHexGrid.INVALID_CELL
	var highest := -1
	for center in centers:
		var value := _rain(c, u, center)
		if value > highest:
			best = center
			highest = value
	return best


static func spray(c: BattleController, u: BattleUnitState, origin: Vector2i) -> Dictionary:
	var best := {"score": -INF, "relief": false, "area": []}
	for direction in 6:
		var area := BattleHexLines.sector(c, origin, direction, 4)
		var hits := BattleHexLines.opponents(c, u, area)
		var value := hits.size()
		var relief := false
		for t in hits:
			var dest := BattleForcedMovement.projected_push(c, t, origin, 1, u)
			if dest == t.cell:
				continue
			for ally in c.enemy_units:
				if not ally.is_alive() or not ally.is_deployed:
					continue
				var before := c.map_data.get_distance(t.cell, origin if ally == u else ally.cell)
				var after := c.map_data.get_distance(dest, origin if ally == u else ally.cell)
				if after == 1 and before > 1:
					value -= 20
				if after > 1 and before == 1 and priority(c, ally) >= 10:
					value += priority(c, ally)
					relief = true
		if value > best.score:
			best = {"score": value, "relief": relief, "area": area}
	return best


static func positioning(c: BattleController, u: BattleUnitState, id: StringName, cell: Vector2i, targets: Array) -> float:
	match id:
		&"priest_strike":
			return 15.0 * FishPriestStrikeEffect.victims(c, u, cell).size()
		&"guard_bash":
			return float(spray(c, u, cell).score)
		&"guard_stab", &"champion_double", &"guard_brace":
			var score := 0.0
			if id != &"guard_brace" and not targets.is_empty():
				score = -3.0 * absi(3 - c.map_data.get_distance(cell, targets[0].cell))
			if id != &"champion_double":
				for ally in c.enemy_units:
					if ally != u and ally.is_alive() and ally.is_deployed and c.map_data.get_distance(cell, ally.cell) == 1:
						score += 4 + priority(c, ally)
			return score
	return 0.0


static func adjust_weight(c: BattleController, u: BattleUnitState, move: EnemyMoveDefinition, targets: Array, base: int, costs: EnemyMovementCosts, reach: Dictionary) -> int:
	var id := move.move_id
	if u.enemy_state.enemy_data.archetype_id == &"fish_champion":
		return FishChampionRules.weight(c, u, id, targets, reach.get("spear_edge", false))
	match id:
		&"guard_cover":
			return 28 if priority(c, cover_target(c, targets)) >= 10 else 8
		&"guard_bash":
			var useful := false
			for cell in EnemyMovePosition.origins(c, u, move, u.get_max_ap(c.config), costs, true):
				var wave := spray(c, u, cell)
				if wave.relief:
					return 24
				useful = useful or wave.score > 0
			return 8 if useful else 0
		&"guard_stab":
			return 12
		&"guard_brace":
			var adjacent := 0
			var danger := false
			for t in c.enemy_units:
				if t != u and t.is_deployed and t.is_alive() and t.cell_distance_to(u) == 1:
					adjacent += 1
					danger = danger or priority(c, t) >= 10
			var guard := u.get_status("guard") as GuardStatus
			var used := guard != null and guard.used_round >= 0 and guard.used_round >= c.battle_round - 1
			return 6 + 12 * int(danger or adjacent >= 2) + 6 * int(used or EnemyTendencyRules.health_ratio(u) <= 0.5)
		&"priest_heal":
			for t in targets:
				if blessing_score(t) > 10.0:
					return 20
			return 10
		&"priest_tide":
			return 20 if _rain(c, u, tide_center(c, u, targets)) >= 100 else 10
		&"priest_strike":
			var useful := false
			for cell in EnemyMovePosition.origins(c, u, move, u.get_max_ap(c.config), costs, true):
				var count := FishPriestStrikeEffect.victims(c, u, cell).size()
				if count >= 2:
					return 20
				useful = useful or count > 0
			return 10 if useful else 0
	return base
