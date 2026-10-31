extends RefCounted
class_name EnemyCoreIntentResolver

# 执行时将核心声明绑定到当前真实手牌和合法目标；只返回行动或失败原因，不支付或结算效果。

static func resolve(controller: BattleController, unit: BattleUnitState, declaration: EnemyIntentDeclaration, ap_budget: int) -> Dictionary:
	# 仅在真正尝试该行动时读取一次同种手牌；规划和 UI 不能借此提前判缺牌失败。
	ap_budget = mini(ap_budget, unit.current_ap)
	var cards := EnemyIntentCardMatcher.find_in_hand(unit, declaration.card_id)
	if cards.is_empty():
		return {"action": null, "failure_reason": &"missing_card"}
	if not EnemyCoordinationService.requirement_met(controller, unit, declaration):
		return {"action": null, "failure_reason": &"coordination_unmet"}
	var actions: Array[EnemyIntentAction] = []
	var affordable := false
	for card in cards:
		var context := {"controller": controller, "user": unit, "card": card}
		var cost := controller.get_card_ap_cost(unit, card)
		if cost > ap_budget or not unit.can_use_action_category(CardEnums.action_category_for_card(card.card_type), context) \
			or not card.can_play(context):
			continue
		affordable = true
		var entry := EnemyIntentPlanner._find_pool_entry(unit, card)
		if entry == null:
			entry = EnemyTacticalCardCatalog.create_entry(card)
		var rating := entry.get_intent_rating(declaration.category)
		if rating == null:
			continue
		var plan := unit.enemy_state.intent_plan
		# 规划时预计产生的连携不算成功，执行只认本回合已经完整结算的标签。
		var combo_tags := plan.settled_combo_tags if plan != null else PackedStringArray()
		if not EnemyIntentPlanner._has_required_tags(rating.required_tags, combo_tags):
			continue
		for choice in EnemyIntentPlanner.get_target_configurations(controller, unit, card):
			var targets: Array = choice.targets
			if not matches_locked_targets(declaration, targets) or not EnemyIntentTargetRules.matches(declaration, targets, plan):
				continue
			var preference := rating.target_preference if rating.target_preference >= 0 else entry.target_preference
			if targets.size() == 1 and targets[0] is BattleUnitState:
				var friendly: bool = targets[0].faction == unit.faction
				if (preference == EnemyCardPoolEntry.TargetPreference.ALLY and not friendly) or (preference == EnemyCardPoolEntry.TargetPreference.OPPONENT and friendly):
					continue
			var action := EnemyIntentAction.new()
			action.kind = EnemyIntentAction.Kind.CARD
			action.card = card
			action.label = card.card_name
			action.targets = targets
			action.play_context = choice.context
			action.evaluation_origin = unit.cell
			action.ap_cost = cost
			action.provided_tags = rating.provided_tags.duplicate()
			action.score = EnemyIntentPlanner._score_card_action(controller, unit, entry, rating, targets, declaration.category, combo_tags)
			action.score += EnemyCardPositionRules.score(controller, unit, card, targets, choice.context, unit.cell)
			action.score += SunkenHuntCoordination.action_score(controller, unit, action, unit.cell)
			actions.append(action)
	var selected := EnemyTargetSelectionService.select_action(controller, unit, actions)
	return {"action": selected, "failure_reason": &"" if selected != null else (&"no_legal_target" if affordable else &"unpayable")}


static func matches_locked_targets(declaration: EnemyIntentDeclaration, targets: Array) -> bool:
	match declaration.target_selection_timing:
		EnemyIntentDeclaration.TargetTiming.DECLARATION_UNIT:
			return targets.size() == 1 and targets[0] is BattleUnitState and declaration.target_ids.has(targets[0].unit_id)
		EnemyIntentDeclaration.TargetTiming.DECLARATION_AREA:
			return targets.size() == 1 and targets[0] is Vector2i and declaration.target_cells.has(targets[0])
	return true
