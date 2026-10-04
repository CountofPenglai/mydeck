extends RefCounted
class_name EnemyIntentCandidateFilter

# 制定阶段的只读可用性门槛：检查状态、实体牌、费用及可执行机会；不标记运行时失败。

static func evaluate(controller: BattleController, unit: BattleUnitState, candidate: EnemyIntentDeclaration, context: Dictionary) -> Dictionary:
	if not candidate.required_coordination_tag.is_empty() and candidate.partner_id < 0:
		return {"available": false, "cost": 0, "reason": &"coordination_unmet"}
	return EnemyGenericIntentRules.evaluate(controller, unit, candidate, context)


static func has_possible_target(controller: BattleController, unit: BattleUnitState, card: CardData, move_budget: int, context: Dictionary = {}) -> bool:
	if not EnemyIntentPlanner._get_target_options(controller, unit, card).is_empty():
		return true
	# 当前够不到时，只保守检查移动后是否存在机会，不承诺落点，也不修改真实坐标。
	var card_context := {"controller": controller, "user": unit, "card": card}
	if card.get_target_type_for_mode(CardEnums.CardPlayMode.NORMAL, card_context) != CardEnums.TargetType.SINGLE:
		return false
	if move_budget <= 0 or not unit.can_start_voluntary_movement() \
		or not unit.can_use_action_category(CardEnums.ActionCategory.MOVE, card_context):
		return false
	var cache: Dictionary = context.get("reachable", {})
	if not cache.has(move_budget):
		cache[move_budget] = controller.get_reachable_cells_for_ap(unit, move_budget)
	var possible: Array = controller.units.duplicate()
	for target in controller.get_hostile_target_candidates(unit):
		if target is BattleObjectState and card.can_target_objects():
			possible.append(target)
	for cell in cache[move_budget]:
		for target in possible:
			# 假想起点仍走完整目标校验，不能只检查距离而绕过潜行、视线或卡牌限制。
			if controller._targets_are_valid(unit, card, [target], false, "", CardEnums.CardPlayMode.NORMAL, {"targeting_origin": cell}):
				return true
	return false


static func has_possible_basic_target(controller: BattleController, unit: BattleUnitState, move_budget: int, context: Dictionary) -> bool:
	var targets := controller.get_hostile_target_candidates(unit)
	for target in targets:
		if controller.can_basic_attack_target(unit, target):
			return true
	if move_budget <= 0 or not unit.can_start_voluntary_movement() \
		or not unit.can_use_action_category(CardEnums.ActionCategory.MOVE, {"controller": controller}):
		return false
	var cache: Dictionary = context.get("reachable", {})
	if not cache.has(move_budget):
		cache[move_budget] = controller.get_reachable_cells_for_ap(unit, move_budget)
	for cell in cache[move_budget]:
		for target in targets:
			if controller.can_basic_attack_target(unit, target, cell):
				return true
	return false
