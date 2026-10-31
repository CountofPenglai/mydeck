extends RefCounted
class_name EnemySchemeWeightRules

## 首版动态权重只读取同一条可行行动链，避免把不同敌人的条件拼成虚假连携。
static func modifier(c: BattleController, u: BattleUnitState, definition: EnemySchemeDefinition, proof: Dictionary) -> float:
	var actions: Array = proof.get("actions", [])
	if actions.is_empty():
		return 0.0
	var first := actions[0] as EnemyIntentAction
	var target: BattleUnitState = first.targets[0] as BattleUnitState if first.targets.size() == 1 and first.targets[0] is BattleUnitState else null
	var result := 0.0
	for rule in definition.weight_rule_ids:
		match rule:
			"charge_reach":
				if target != null and u.cell_distance_to(target) > u.get_attack_range() and u.cell_distance_to(target) <= 3:
					result += 10.0
			"wounded_target":
				if target != null:
					var ratio := EnemyTendencyRules.health_ratio(target)
					result += 20.0 if ratio <= 0.25 else (10.0 if ratio <= 0.5 else 0.0)
			"near_threat":
				if EnemyTendencyRules.nearest_distance(c, u, u.cell) <= 2:
					result += 10.0
			"ally_adjacent":
				if target != null and BattleCombatConditions.has_adjacent_ally(c, u, target):
					result += 10.0
			"dry_target":
				if target != null and not BattleCombatConditions.on_water(c, target.cell):
					result += 10.0
			"pounce_same_target":
				if target != null:
					var projected := {"origin": first.evaluation_origin if first.evaluation_origin != BattleHexGrid.INVALID_CELL else u.cell}
					EnemySchemeProjection.advance(c, u, first, projected)
					if u.cell_distance_to(target) > u.get_attack_range() and c.map_data.get_distance(projected.origin, target.cell) <= u.get_attack_range():
						result += 10.0
					if BattleCombatConditions.on_water(c, target.cell) and actions.size() > 1 and actions[1].card.card_id == CardIds.ENEMY_HUNGRY_BITE:
						result += 10.0
			"hide_water":
				if not BattleCombatConditions.on_water(c, u.cell):
					result += 10.0
				if actions.size() > 1 and actions[1].targets.size() == 1 and actions[1].targets[0] is Vector2i:
					var cell: Vector2i = actions[1].targets[0]
					if EnemyTendencyRules.nearest_distance(c, u, u.cell) <= 1 and EnemyTendencyRules.nearest_distance(c, u, cell) > 1 and EnemyOpeningMovementPlanner.landing_damage(c, u, cell) == 0:
						result += 10.0
	return result
