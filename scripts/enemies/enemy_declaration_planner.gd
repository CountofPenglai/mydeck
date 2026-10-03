extends RefCounted
class_name EnemyDeclarationPlanner

# 制定公开声明：编排状态、候选过滤和虚拟资源记账，不提前移动、出牌或选择通常目标。
# 当前仍是最高分选择及旧高费合并模型；两层随机和方案预算仅已记入设计文档，尚未接入。

static func build(controller: BattleController, unit: BattleUnitState, round_number: int) -> EnemyIntentPlan:
	unit.enemy_state.behavior_state_id = EnemyBehaviorStateService.choose_state(controller, unit)
	unit.enemy_state.intent_serial += 1
	var count := clampi(EnemyIntentPlanner._get_profile(unit).primary_intent_count, 1, 6)
	var candidates := EnemyBehaviorRules.candidates(controller, unit)
	var config_errors := EnemyTendencyRules.validate(EnemyTendencyRules.tags(unit))
	unit.enemy_state.runtime_state["intent_configuration_errors"] = config_errors
	if not config_errors.is_empty():
		controller._emit_log("%s 意图配置无效：%s" % [unit.get_display_name(), "；".join(config_errors)])
		candidates.clear()
	var declarations: Array[EnemyIntentDeclaration] = []
	var primary := PackedInt32Array()
	var counts := {}
	var occurrences := {}
	var projected_tags := PackedStringArray()
	var projected_ap := unit.get_max_ap(controller.config)
	while primary.size() < count:
		var room := count - primary.size()
		var chosen := _choose(controller, unit, candidates, counts, occurrences, mini(projected_ap, room * 2), projected_tags, false)
		var declaration := chosen.declaration as EnemyIntentDeclaration
		# 旧模型用多个槽供给一次高费行动；续接槽行动次数为 0，避免同一张牌被重复打出。
		var slots := maxi(1, ceili(float(chosen.cost) / 2.0))
		for index in range(slots):
			var copy := declaration.duplicate(true) as EnemyIntentDeclaration
			copy.declaration_serial = unit.enemy_state.intent_serial
			copy.planned_action_count = 1 if index == 0 else 0
			declarations.append(copy)
			primary.append(copy.category)
			occurrences[copy.category] = int(occurrences.get(copy.category, 0)) + 1
		if declaration.mode == EnemyIntentDeclaration.Mode.CORE:
			var card := chosen.card as CardData
			# 虚拟占用实际可用的实体，不改手牌；公开声明仍绑定种类，执行时允许同种替换。
			counts[card.get_instance_id()] = true
			var entry := EnemyIntentPlanner._find_pool_entry(unit, card)
			var rating := entry.get_intent_rating(declaration.category) if entry != null else null
			if rating != null:
				for tag in rating.provided_tags:
					if not projected_tags.has(tag):
						projected_tags.append(tag)
		projected_ap = maxi(0, projected_ap - int(chosen.cost))
	# 备用可使用主意图退回的资源，但不能重复承诺已占用的实体，也不凭空获得 2 AP。
	var fallback := _choose(controller, unit, candidates, counts, occurrences, mini(2, unit.get_max_ap(controller.config)), projected_tags, true)
	var plan := EnemyIntentPlan.new()
	plan.configure(primary, fallback.declaration.category, round_number)
	plan.declarations = declarations
	plan.fallback_declaration = fallback.declaration
	plan.fallback_declaration.declaration_serial = unit.enemy_state.intent_serial
	return plan


static func _choose(controller: BattleController, unit: BattleUnitState, candidates: Array[EnemyIntentDeclaration], counts: Dictionary, occurrences: Dictionary, budget: int, combo_tags: PackedStringArray, fallback: bool) -> Dictionary:
	var best: EnemyIntentDeclaration = EnemyIntentDeclaration.new()
	var best_score := 0.0
	var best_cost := 0
	var best_card: CardData
	var reachable := {}
	for candidate in candidates:
		var availability := EnemyIntentCandidateFilter.evaluate(controller, unit, candidate, {"budget": budget, "virtual_used_entities": counts, "combo_tags": combo_tags, "reachable": reachable})
		if not availability.available:
			# 可用性是硬门槛，后续再高的性格或状态加分也不能激活不可用行动。
			continue
		var score := EnemyBehaviorRules.base_weight(unit, candidate) \
			+ EnemyTendencyRules.intent_modifier(controller, unit, candidate.category) \
			+ EnemyBehaviorStateService.modifier(unit, candidate.category) \
			- (5.0 if fallback else 3.0) * int(occurrences.get(candidate.category, 0))
		if candidate.category == EnemyIntentCategory.Type.UTILITY and occurrences.is_empty():
			score += EnemyIntentPlanner._score_hand_support(unit, candidate.category)
		if score > best_score:
			best = candidate
			best_score = score
			best_cost = availability.cost
			best_card = availability.get("card") as CardData
	return {"declaration": best.duplicate(true), "cost": best_cost, "card": best_card}
