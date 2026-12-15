extends RefCounted
class_name FishFormationRules

## 只读的强怪局面权重和友方选点。锁定友军只在声明时选，治疗则在执行时重新比较。
static func cover_target(u: BattleUnitState, targets: Array) -> BattleUnitState:
	var best: BattleUnitState
	for t in targets:
		if best == null or (u.cell_distance_to(t) > 1 and u.cell_distance_to(best) == 1):
			best = t
	return best


static func heal_weight(t: BattleUnitState) -> int:
	if t.get_max_health() - t.get_current_health() < FishPriestHealEffect.AMOUNT:
		return 5
	return 20 if EnemyTendencyRules.health_ratio(t) <= 0.5 else 10


static func heal_score(t: BattleUnitState) -> float:
	return float(heal_weight(t)) + 1.0 - EnemyTendencyRules.health_ratio(t)


static func _water_score(c: BattleController, u: BattleUnitState, center: Vector2i) -> int:
	var dry := 0
	for cell in c.map_data.get_cells_in_range(center, 1):
		dry += int(not BattleCombatConditions.on_water(c, cell))
	for ally in c.units:
		if ally == u or ally.faction != u.faction or not ally.is_deployed or not ally.is_alive():
			continue
		if c.map_data.get_distance(center, ally.cell) <= 1 and not BattleCombatConditions.on_water(c, ally.cell):
			dry += 10
	return dry


static func tide_center(c: BattleController, u: BattleUnitState, centers: Array) -> Vector2i:
	var best := BattleHexGrid.INVALID_CELL
	var score := -1
	for center in centers:
		var value := _water_score(c, u, center)
		if value > score:
			best = center
			score = value
	return best


static func adjust_weight(c: BattleController, u: BattleUnitState, id: StringName, targets: Array, base: int) -> int:
	match id:
		&"guard_cover":
			if u.cell_distance_to(cover_target(u, targets)) > 1:
				return 20
			return 10 if u.get_armor_stacks() == 0 else 5
		&"guard_bash":
			for t in targets:
				if BattleCombatConditions.has_adjacent_ally(c, u, t):
					return 20
		&"guard_stab":
			if BattleCombatConditions.has_adjacent_ally(c, u, u):
				for t in targets:
					if c.map_data.get_distance(u.cell, t.cell) == 2:
						return 20
		&"priest_heal":
			var weight := 0
			for t in targets:
				weight = maxi(weight, heal_weight(t))
			return weight
		&"priest_tide":
			var score := _water_score(c, u, tide_center(c, u, targets))
			if score == 0:
				return 0
			var weight := 20 if score >= 10 else 10
			return floori(weight * 0.5) if u.enemy_state.last_move_id == id else weight
		&"priest_strike", &"champion_parry":
			var limit := 1 if id == &"priest_strike" else 2
			if u.get_armor_stacks() == 0 and EnemyTendencyRules.nearest_distance(c, u, u.cell) <= limit:
				return 15
		&"champion_cleave":
			return 20 if targets.size() >= 2 else 10
		&"champion_thrust":
			var reach := u.get_attack_range("reserve")
			for t in targets:
				if u.cell_distance_to(t) > reach and c.map_data.get_distance(FishChampionRules.preview_switch(c, u, t, true).destination, t.cell) <= reach:
					return 20
		&"champion_charge":
			var selected: Variant = EnemyTargetSelectionService.select(c, u, targets)
			if selected != null and u.cell_distance_to(selected) in [2, 3]:
				return 20
		&"champion_double":
			for t in targets:
				if EnemyTendencyRules.health_ratio(t) <= 0.5:
					return 20
		&"champion_recall":
			if BattleHexLines.opponents(c, u, BattleHexGrid.neighbors(u.cell)).size() >= 2:
				return 20
	return base
