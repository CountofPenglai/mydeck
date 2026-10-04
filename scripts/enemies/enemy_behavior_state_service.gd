extends RefCounted
class_name EnemyBehaviorStateService

# 按配置选择战术状态，并提供类别许可与状态修正；不重建牌组，也不执行行动。
# 状态表按顺序首个命中生效；调用方仅在正常制定意图时更新当前状态。

static func choose_state(controller: BattleController, unit: BattleUnitState) -> StringName:
	for state in unit.enemy_state.enemy_data.behavior_states:
		if state.has("weapon_index") and int(state.weapon_index) != unit.enemy_state.active_weapon_index:
			continue
		if EnemyTendencyRules.health_ratio(unit) > float(state.get("health_at_most", 1.0)):
			continue
		var partner_tag := str(state.get("partner_tag", ""))
		if not partner_tag.is_empty():
			var found := false
			for ally in controller.units:
				if ally != unit and ally.is_alive() and ally.faction == unit.faction and ally.enemy_state != null \
					and ally.enemy_state.enemy_data.unit_tags.has(partner_tag):
					found = true
			if found != bool(state.get("partner_alive", true)):
				continue
		return StringName(state.get("id", "normal"))
	return &"normal"


static func definition(unit: BattleUnitState) -> Dictionary:
	for state in unit.enemy_state.enemy_data.behavior_states:
		if StringName(state.get("id", "")) == unit.enemy_state.behavior_state_id:
			return state
	return {}


static func allows(unit: BattleUnitState, category: int) -> bool:
	var allowed: Variant = definition(unit).get("allowed_categories", [])
	return allowed.is_empty() or allowed.has(category)


static func modifier(unit: BattleUnitState, category: int) -> float:
	var modifiers: Dictionary = definition(unit).get("modifiers", {})
	return float(modifiers.get(category, 0.0))
