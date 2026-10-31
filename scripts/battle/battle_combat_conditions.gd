extends RefCounted
class_name BattleCombatConditions

## 卡牌结算与决策评分共享的只读战场条件，不包含AI偏好。

static func on_water(c: BattleController, cell: Vector2i) -> bool:
	return c.surface_state.get_readable_elements(cell).has(BattleSurfaceState.Element.WATER)

static func has_adjacent_ally(c: BattleController, u: BattleUnitState, target: Variant) -> bool:
	for ally in c.units:
		if ally != u and ally.is_alive() and ally.is_deployed and ally.faction == u.faction and c.map_data.get_distance(ally.cell, target.cell) <= 1:
			return true
	return false
