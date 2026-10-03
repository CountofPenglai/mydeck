extends RefCounted
class_name EnemyIntentCandidateFilter

# 制定阶段的只读可用性门槛：检查状态、实体牌、费用及可执行机会；不标记运行时失败。

static func evaluate(controller: BattleController, unit: BattleUnitState, candidate: EnemyIntentDeclaration, context: Dictionary) -> Dictionary:
	var unavailable := {"available": false, "weight": 0.0, "cost": 0, "reason": &"unavailable"}
	if not EnemyBehaviorStateService.allows(unit, candidate.category):
		return unavailable
	if not candidate.required_coordination_tag.is_empty() and candidate.partner_id < 0:
		return unavailable
	if candidate.target_selection_timing == EnemyIntentDeclaration.TargetTiming.DECLARATION_UNIT and candidate.target_ids.is_empty():
		return unavailable
	if candidate.target_selection_timing == EnemyIntentDeclaration.TargetTiming.DECLARATION_AREA and candidate.target_cells.is_empty():
		return unavailable
	var budget := int(context.get("budget", 2))
	if candidate.mode == EnemyIntentDeclaration.Mode.NORMAL:
		if controller.config.basic_attack_ap_cost > budget or not unit.can_use_action_category(CardEnums.ActionCategory.ATTACK_CARD, {"controller": controller}):
			return unavailable
		if not has_possible_basic_target(controller, unit, maxi(0, unit.get_max_ap(controller.config) - controller.config.basic_attack_ap_cost), context):
			return unavailable
		return {"available": true, "weight": 1.0, "cost": controller.config.basic_attack_ap_cost, "reason": &""}
	var used: Dictionary = context.get("virtual_used_entities", {})
	var matching := EnemyIntentCardMatcher.find_in_hand(unit, candidate.card_key)
	for card in matching:
		if used.has(card.get_instance_id()):
			continue
		var cost := controller.get_card_ap_cost(unit, card)
		var card_context := {"controller": controller, "user": unit, "card": card}
		if cost > budget or not unit.can_use_action_category(CardEnums.action_category_for_card(card.card_type), card_context) \
			or not card.can_play(card_context) or not card.can_pay_play_cost(card_context):
			continue
		var entry := EnemyIntentPlanner._find_pool_entry(unit, card)
		var rating := entry.get_intent_rating(candidate.category) if entry != null else null
		if rating != null and not EnemyIntentPlanner._has_required_tags(rating.required_tags, context.get("combo_tags", PackedStringArray())):
			continue
		if has_possible_target(controller, unit, card, maxi(0, unit.get_max_ap(controller.config) - cost), context):
			return {"available": true, "weight": 1.0, "cost": cost, "card": card, "reason": &""}
	return unavailable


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
