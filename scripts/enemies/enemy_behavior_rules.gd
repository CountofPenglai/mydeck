extends RefCounted
class_name EnemyBehaviorRules

# 将敌人配置的行为池展开为候选声明，并分派运行时行动解析；性格加权交给标签模块。
# cards 只枚举真实手牌，不生成或检索牌；approach_card／retreat_card 是卡牌筛选项，非基础移动。
const POOLS := {
	"cards": -1, "attack": EnemyIntentCategory.Type.ATTACK,
	"defend": EnemyIntentCategory.Type.DEFEND, "utility": EnemyIntentCategory.Type.UTILITY,
	"curse": EnemyIntentCategory.Type.CURSE, "harvest": EnemyIntentCategory.Type.HARVEST,
	"approach_card": EnemyIntentCategory.Type.APPROACH, "retreat_card": EnemyIntentCategory.Type.RETREAT,
}
const BASE_WEIGHTS := [8.0, 5.0, 10.0, 7.0, 4.0, 1.0, 3.0]


static func enabled(unit: BattleUnitState) -> bool:
	return unit != null and unit.enemy_state != null and unit.enemy_state.enemy_data != null \
		and not unit.enemy_state.enemy_data.behavior_pool.is_empty()


static func candidates(controller: BattleController, unit: BattleUnitState) -> Array[EnemyIntentDeclaration]:
	var result: Array[EnemyIntentDeclaration] = []
	var seen := {}
	for behavior_id in unit.enemy_state.enemy_data.behavior_pool:
		if behavior_id == "basic_attack":
			if seen.has(behavior_id):
				continue
			var basic := EnemyIntentDeclaration.new()
			basic.mode = EnemyIntentDeclaration.Mode.NORMAL
			basic.category = EnemyIntentCategory.Type.ATTACK
			basic.behavior_id = &"basic_attack"
			result.append(basic)
			seen[behavior_id] = true
			continue
		var specific_key := StringName(behavior_id.trim_prefix("card:")) if behavior_id.begins_with("card:") else &""
		if specific_key.is_empty() and not POOLS.has(behavior_id):
			continue
		for card in unit.hand:
			if card == null or card.intent_card_key.is_empty() or (not specific_key.is_empty() and card.intent_card_key != specific_key):
				continue
			var entry := EnemyIntentPlanner._find_pool_entry(unit, card)
			var ratings: Array[EnemyCardIntentRating] = entry.intent_ratings if entry != null else EnemyTacticalCardCatalog.create_entry(card).intent_ratings
			for rating in ratings:
				if specific_key.is_empty() and int(POOLS[behavior_id]) >= 0 and rating.category != int(POOLS[behavior_id]):
					continue
				var key := "%s:%d" % [card.intent_card_key, rating.category]
				# 同种牌的多个实体只产生一份类别候选；可使用几次由规划器的虚拟实体记账决定。
				if seen.has(key):
					continue
				seen[key] = true
				var declaration := EnemyIntentDeclaration.new()
				declaration.mode = EnemyIntentDeclaration.Mode.CORE
				declaration.category = rating.category
				declaration.card_key = card.intent_card_key
				declaration.card_label = card.card_name
				declaration.behavior_id = &"card"
				_apply_options(controller, unit, card, declaration)
				result.append(declaration)
	result.sort_custom(func(a: EnemyIntentDeclaration, b: EnemyIntentDeclaration) -> bool:
		return a.category < b.category if a.category != b.category else str(a.card_key) < str(b.card_key))
	return result


static func _apply_options(controller: BattleController, unit: BattleUnitState, card: CardData, declaration: EnemyIntentDeclaration) -> void:
	var options: Dictionary = unit.enemy_state.enemy_data.behavior_options.get(card.intent_card_key, {})
	declaration.target_selection_timing = int(options.get("target_timing", EnemyIntentDeclaration.TargetTiming.EXECUTION))
	declaration.coordination_id = StringName(options.get("coordination_id", ""))
	declaration.required_coordination_tag = StringName(options.get("requires", ""))
	declaration.provided_coordination_tag = StringName(options.get("provides", ""))
	declaration.provided_outcome = StringName(options.get("provides_outcome", "target_moved"))
	EnemyCoordinationService.bind_requirement(controller, unit, declaration)
	# 通常目标留到执行时选择；这里只为配置了提前选择时机的声明写入对象。
	if declaration.target_selection_timing == EnemyIntentDeclaration.TargetTiming.EXECUTION:
		return
	var legal_units: Array = []
	for targets in EnemyIntentPlanner._get_target_options(controller, unit, card):
		if targets.size() != 1:
			continue
		if declaration.target_selection_timing == EnemyIntentDeclaration.TargetTiming.DECLARATION_AREA and targets[0] is Vector2i:
			declaration.target_cells = [targets[0]]
			return
		if targets[0] is BattleUnitState:
			legal_units.append(targets[0])
	var target: Variant = EnemyTargetSelectionService.select(controller, unit, legal_units)
	if declaration.target_selection_timing == EnemyIntentDeclaration.TargetTiming.DECLARATION_UNIT and target != null:
		declaration.target_ids = PackedInt64Array([target.unit_id])


static func base_weight(unit: BattleUnitState, declaration: EnemyIntentDeclaration) -> float:
	if not EnemyIntentCategory.is_valid(declaration.category):
		return 0.0
	var weight: float = BASE_WEIGHTS[declaration.category]
	if declaration.mode == EnemyIntentDeclaration.Mode.CORE:
		var cards := EnemyIntentCardMatcher.find_in_hand(unit, declaration.card_key)
		if not cards.is_empty():
			var entry := EnemyIntentPlanner._find_pool_entry(unit, cards[0])
			var rating := entry.get_intent_rating(declaration.category) if entry != null else null
			weight += float(rating.base_score) if rating != null else 5.0
	return weight


static func resolve(controller: BattleController, unit: BattleUnitState, declaration: EnemyIntentDeclaration, budget: int) -> Dictionary:
	if declaration.mode == EnemyIntentDeclaration.Mode.WAIT:
		return {"action": null, "failure_reason": &"wait"}
	if declaration.mode == EnemyIntentDeclaration.Mode.CORE:
		return EnemyCoreIntentResolver.resolve(controller, unit, declaration, budget)
	var actions: Array[EnemyIntentAction] = []
	EnemyIntentPlanner._add_basic_attack_candidates(actions, controller, unit, declaration.category, budget)
	return {"action": EnemyTargetSelectionService.select_action(controller, unit, actions), "failure_reason": &"no_legal_target"}
