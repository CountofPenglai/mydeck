extends RefCounted
class_name EnemyIntentPlanner

# 意图规划入口：统一交给方案规划器，随后补充既有敌人的专属预备步骤。
# 共用的卡牌候选与收益评估仍在此维护；新系统的敌对目标偏好统一交给目标选择服务。


static func build_plan(controller: BattleController, unit: BattleUnitState, round_number: int) -> EnemyIntentPlan:
	var plan := EnemyIntentPlan.new()
	if controller == null or unit == null or unit.enemy_state == null:
		return plan
	if not unit.enemy_state.enemy_data.moves.is_empty():
		return EnemyMovePlanner.declare(controller, unit, round_number)
	# 所有敌人统一制定方案；缺失配置由新规划器诊断并观望，不回退旧类别 AI。
	plan = EnemyDeclarationPlanner.build(controller, unit, round_number)
	if unit.enemy_state.enemy_data.archetype_id == &"fish_champion" and unit.enemy_state.active_weapon_index == 0:
		var switch_target := controller.get_nearest_opponent(unit)
		var switch_preview := FishChampionRules.preview_switch(controller, unit, switch_target, true)
		plan.forced_steps.push_front({
			"type": "switch",
			"label": "切换长枪",
			"target_id": switch_target.unit_id if switch_target != null else -1,
			"ap": 0,
			"projected_bonus": switch_preview.damage_bonus,
		})
	ChapterTwoEnemyRules.decorate_intent_plan(controller, unit, plan)
	_plan_manifestations(unit, plan)
	return plan


static func _get_profile(unit: BattleUnitState) -> EnemyAIProfile:
	if unit != null and unit.enemy_state != null and unit.enemy_state.enemy_data != null \
			and unit.enemy_state.enemy_data.ai_profile != null:
		return unit.enemy_state.enemy_data.ai_profile
	return EnemyAIProfile.create_preset(EnemyAIProfile.Preset.BALANCED)


static func _plan_manifestations(unit: BattleUnitState, plan: EnemyIntentPlan) -> void:
	plan.expected_decay_life = unit.distortion_state.manifested_cards.size()
	var candidates: Array[CardData] = []
	for card in unit.hand:
		if card != null and card.has_mutation_fields():
			candidates.append(card)
	var projected_draw_count := unit.preview_distortion_draw_count()
	var available_draws := mini(projected_draw_count, unit.draw_pile.size())
	for index in range(available_draws):
		var draw_index := unit.draw_pile.size() - 1 - index
		var drawn_card: CardData = unit.draw_pile[draw_index]
		if drawn_card != null and drawn_card.has_mutation_fields():
			candidates.append(drawn_card)
	var planned_fields := unit.get_active_distortion_fields()
	for card in candidates:
		var adds_field := false
		for field_id in card.mutation_fields:
			if not planned_fields.has(field_id):
				planned_fields.append(field_id)
				plan.planned_manifest_fields.append(DistortionCatalog.get_display_name(field_id))
				adds_field = true
		if adds_field:
			plan.planned_manifest_card_ids.append(card.get_instance_id())
		if plan.planned_manifest_card_ids.size() >= 2:
			break


static func choose_action(controller: BattleController, unit: BattleUnitState, category: int, ap_budget: int, combo_tags: PackedStringArray = PackedStringArray()) -> EnemyIntentAction:
	# 兼容调用接口也必须走新类别筛选，不再从 APPROACH/RETREAT 发起基础移动。
	if controller == null or unit == null or unit.enemy_state == null or category not in [1, 2, 3, 4, 6]:
		return null
	var d := EnemyIntentDeclaration.new()
	d.mode = EnemyIntentDeclaration.Mode.NORMAL
	d.category = category
	return BattlePlanningQueries.evaluate(controller, func() -> EnemyIntentAction:
		return EnemyTargetSelectionService.select_action(controller, unit, EnemyGenericIntentRules.actions(controller, unit, d, mini(unit.current_ap, ap_budget), unit.cell, {"combo_tags": combo_tags})))


static func has_legal_action(
	controller: BattleController,
	unit: BattleUnitState,
	category: int,
	ap_budget: int,
	combo_tags: PackedStringArray = PackedStringArray()
) -> bool:
	return choose_action(controller, unit, category, ap_budget, combo_tags) != null


## 将同一目标的不同落点展开为真实可提交行动，不提前支付或移动单位。
static func get_target_configurations(controller: BattleController, unit: BattleUnitState, card: CardData, extra_context: Dictionary = {}) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var context := extra_context.merged({"controller": controller, "user": unit, "card": card}, true)
	for targets in _get_target_options(controller, unit, card, extra_context):
		var choices: Array[Dictionary] = [{}]
		if card.effect != null and card.effect.requires_landing_choice(context):
			choices.clear()
			for cell in card.effect.get_landing_target_cells(context, targets):
				choices.append({"landing_cell": cell})
		for choice in choices:
			var resolved := context.merged(choice, true)
			if card.can_pay_play_cost(resolved) and controller._targets_are_valid(unit, card, targets, false, "", CardEnums.CardPlayMode.NORMAL, resolved):
				result.append({"targets": targets, "context": choice})
	return result

static func _get_target_options(controller: BattleController, unit: BattleUnitState, card: CardData, extra_context: Dictionary = {}) -> Array:
	var result: Array = []
	if card.is_movement_blocked_for(unit):
		return result
	var context := {"controller": controller, "user": unit, "card": card}
	context.merge(extra_context, true)
	var target_type := card.get_target_type_for_mode(CardEnums.CardPlayMode.NORMAL, context)
	if target_type in [CardEnums.TargetType.NONE, CardEnums.TargetType.ALL]:
		var empty: Array = []
		if controller._targets_are_valid(unit, card, empty, false, "", CardEnums.CardPlayMode.NORMAL, extra_context):
			result.append(empty)
		return result
	if target_type == CardEnums.TargetType.SELF:
		var self_targets: Array = [unit]
		if controller._targets_are_valid(unit, card, self_targets, false, "", CardEnums.CardPlayMode.NORMAL, extra_context):
			result.append(self_targets)
		return result
	if target_type == CardEnums.TargetType.AREA and card.effect != null and card.effect.provides_area_target_cells():
		var cells: Array[Vector2i] = card.effect.get_area_target_cells(context)
		for cell in cells:
			var cell_targets: Array = [cell]
			if _position_targets_valid(controller, unit, card, cell_targets, extra_context):
				result.append(cell_targets)
		return result
	for target in controller.units:
		if target != null and target.is_alive() and _position_targets_valid(controller, unit, card, [target], extra_context):
			result.append([target])
	for target in controller.get_hostile_target_candidates(unit):
		if target is BattleObjectState and _position_targets_valid(controller, unit, card, [target], extra_context):
			result.append([target])
	return result


static func _find_pool_entry(unit: BattleUnitState, card: CardData) -> EnemyCardPoolEntry:
	var rule := unit.enemy_state.enemy_data.deck_rule if unit.enemy_state != null and unit.enemy_state.enemy_data != null else null
	return rule.find_tactical_entry(card) if rule != null else null


static func _score_card_action(
	controller: BattleController,
	unit: BattleUnitState,
	entry: EnemyCardPoolEntry,
	rating: EnemyCardIntentRating,
	targets: Array,
	category: int,
	combo_tags: PackedStringArray
) -> float:
	var score := float(rating.base_score)
	if not rating.preferred_tags.is_empty() and _has_required_tags(rating.preferred_tags, combo_tags):
		score += rating.combo_bonus
	score += rating.damage_value
	score += rating.defense_value * (1.0 + _missing_health_ratio(unit))
	score += mini(rating.healing_value, unit.get_max_health() - unit.get_current_health()) * 1.5
	score += rating.draw_value * 2.5
	score += rating.movement_value * 2.0
	score += rating.control_value * 3.0
	score += rating.curse_value * 2.5
	score += rating.utility_value * 2.0
	var target := targets[0] as BattleUnitState if targets.size() == 1 and targets[0] is BattleUnitState else null
	# 新系统不叠加旧敌对残血偏置，以免覆盖统一目标公式；友方治疗等评分仍保留。
	if target != null and (target.faction == unit.faction or not EnemyBehaviorRules.enabled(unit)):
		var target_preference := rating.target_preference if rating.target_preference >= 0 else entry.target_preference
		score += _score_target_preference(unit, target, target_preference)
		if target_preference == EnemyCardPoolEntry.TargetPreference.ALLY and target.faction == unit.faction:
			score += mini(rating.healing_value, target.get_max_health() - target.get_current_health()) * 1.5
		if target.faction != unit.faction and rating.damage_value > 0:
			var projected := rating.damage_value + unit.get_damage_bonus({"controller": controller, "target": target})
			if projected >= target.get_current_health():
				score += 30.0 if category == EnemyIntentCategory.Type.HARVEST else 14.0
	return score


static func _score_target_preference(unit: BattleUnitState, target: BattleUnitState, preference: int) -> float:
	match preference:
		EnemyCardPoolEntry.TargetPreference.LOWEST_HEALTH:
			return -float(target.get_current_health()) * 0.25
		EnemyCardPoolEntry.TargetPreference.HIGHEST_HEALTH:
			return float(target.get_current_health()) * 0.1
		EnemyCardPoolEntry.TargetPreference.SELF:
			return 5.0 if target == unit else -5.0
		EnemyCardPoolEntry.TargetPreference.ALLY:
			return 5.0 if target.faction == unit.faction else -5.0
		EnemyCardPoolEntry.TargetPreference.OPPONENT:
			return 5.0 if target.faction != unit.faction else -5.0
		_:
			return -float(unit.cell_distance_to(target)) * 0.5


static func _has_required_tags(required: PackedStringArray, available: PackedStringArray) -> bool:
	for tag in required:
		if not available.has(tag):
			return false
	return true


static func _missing_health_ratio(unit: BattleUnitState) -> float:
	return 1.0 - float(unit.get_current_health()) / float(maxi(1, unit.get_max_health()))


static func _position_targets_valid(c: BattleController, u: BattleUnitState, card: CardData, targets: Array, context: Dictionary) -> bool:
	var declaration := context.get("declaration") as EnemyIntentDeclaration
	if declaration != null and not EnemyIntentTargetRules.matches(declaration, targets, u.enemy_state.intent_plan):
		return false
	var search := context.get("position_search") as EnemyPositionSearch
	if search != null:
		var result := search.check_card(card, targets, context.get("targeting_origin", u.cell))
		return result.checked and result.legal
	return c._targets_are_valid(u, card, targets, false, "", CardEnums.CardPlayMode.NORMAL, context)
