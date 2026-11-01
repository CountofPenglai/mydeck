extends RefCounted
class_name EnemyBehaviorRules

# 将敌人配置的行为池展开为候选声明，并分派运行时行动解析；性格加权交给标签模块。
# 仅 card:ID 显式配置绑定指定牌；普通类别不声明牌名。基础接近/远离只在开场移动阶段。
const BASE_WEIGHTS := [8.0, 5.0, 10.0, 7.0, 4.0, 1.0, 3.0]


static func enabled(unit: BattleUnitState) -> bool:
	return unit != null and unit.enemy_state != null and unit.enemy_state.enemy_data != null \
		and not unit.enemy_state.enemy_data.behavior_pool.is_empty()


static func candidates(controller: BattleController, unit: BattleUnitState) -> Array[EnemyIntentDeclaration]:
	var result := EnemyGenericIntentRules.candidates(controller, unit)
	var seen := {}
	for behavior_id in unit.enemy_state.enemy_data.behavior_pool:
		# 只有明确的 card: 配置才是绑定指定牌的核心意图。
		if not behavior_id.begins_with("card:"):
			continue
		var specific_key := StringName(behavior_id.trim_prefix("card:"))
		if specific_key.is_empty():
			continue
		for card in unit.hand:
			if card == null or card.card_id.is_empty() or (not specific_key.is_empty() and card.card_id != specific_key):
				continue
			var entry := EnemyIntentPlanner._find_pool_entry(unit, card)
			var ratings: Array[EnemyCardIntentRating] = entry.intent_ratings if entry != null else EnemyTacticalCardCatalog.create_entry(card).intent_ratings
			for rating in ratings:
				var key := "%s:%d" % [card.card_id, rating.category]
				# 同种牌的多个实体只产生一份类别候选；可使用几次由规划器的虚拟实体记账决定。
				if seen.has(key):
					continue
				seen[key] = true
				var declaration := EnemyIntentDeclaration.new()
				declaration.mode = EnemyIntentDeclaration.Mode.CORE
				declaration.category = rating.category
				declaration.card_id = card.card_id
				declaration.card_label = card.card_name
				declaration.behavior_id = &"card"
				_apply_options(controller, unit, card, declaration)
				result.append(declaration)
	result.sort_custom(func(a: EnemyIntentDeclaration, b: EnemyIntentDeclaration) -> bool:
		return a.category < b.category if a.category != b.category else str(a.card_id) < str(b.card_id))
	return result


static func _apply_options(controller: BattleController, unit: BattleUnitState, card: CardData, declaration: EnemyIntentDeclaration) -> void:
	var options: Dictionary = unit.enemy_state.enemy_data.behavior_options.get(card.card_id, {})
	declaration.target_selection_timing = int(options.get("target_timing", EnemyIntentDeclaration.TargetTiming.EXECUTION))
	var legacy_kind := declaration.target_selection_timing
	declaration.target_visibility = int(options.get("target_visibility", 1 if legacy_kind != 0 else 0))
	declaration.target_kind = int(options.get("target_kind", legacy_kind))
	declaration.target_source = int(options.get("target_source", 1 if legacy_kind != 0 else 0))
	declaration.inherit_slot = int(options.get("inherit_slot", -1))
	declaration.coordination_id = StringName(options.get("coordination_id", ""))
	declaration.required_coordination_tag = StringName(options.get("requires", ""))
	declaration.provided_coordination_tag = StringName(options.get("provides", ""))
	declaration.provided_outcome = StringName(options.get("provides_outcome", "target_moved"))
	EnemyCoordinationService.bind_requirement(controller, unit, declaration)
	# 通常目标留到执行时选择；这里只为配置了提前选择时机的声明写入对象。
	if declaration.target_visibility != EnemyIntentDeclaration.TargetVisibility.EXPLICIT:
		return
	var legal_units: Array = []
	for targets in EnemyIntentPlanner._get_target_options(controller, unit, card):
		if targets.size() != 1:
			continue
		if declaration.target_kind == EnemyIntentDeclaration.TargetKind.AREA and targets[0] is Vector2i:
			declaration.target_cells = [targets[0]]
			return
		if targets[0] is BattleUnitState:
			legal_units.append(targets[0])
	var target: Variant = EnemyTargetSelectionService.select(controller, unit, legal_units)
	if declaration.target_kind == EnemyIntentDeclaration.TargetKind.UNIT and target != null:
		declaration.target_ids = PackedInt64Array([target.unit_id])


static func base_weight(unit: BattleUnitState, declaration: EnemyIntentDeclaration) -> float:
	if not EnemyIntentCategory.is_valid(declaration.category):
		return 0.0
	var weight: float = BASE_WEIGHTS[declaration.category]
	if declaration.mode == EnemyIntentDeclaration.Mode.CORE:
		var cards := EnemyIntentCardMatcher.find_in_hand(unit, declaration.card_id)
		if not cards.is_empty():
			var entry := EnemyIntentPlanner._find_pool_entry(unit, cards[0])
			var rating := entry.get_intent_rating(declaration.category) if entry != null else null
			weight += float(rating.base_score) if rating != null else 5.0
	return weight


static func resolve(controller: BattleController, unit: BattleUnitState, declaration: EnemyIntentDeclaration, budget: int) -> Dictionary:
	return BattlePlanningQueries.evaluate(controller, func() -> Dictionary: return _resolve(controller, unit, declaration, budget))


static func _resolve(controller: BattleController, unit: BattleUnitState, declaration: EnemyIntentDeclaration, budget: int) -> Dictionary:
	if declaration.mode == EnemyIntentDeclaration.Mode.WAIT:
		return {"action": null, "failure_reason": &"wait"}
	if declaration.mode == EnemyIntentDeclaration.Mode.CORE:
		return EnemyCoreIntentResolver.resolve(controller, unit, declaration, budget)
	return EnemyGenericIntentRules.resolve(controller, unit, declaration, budget)
