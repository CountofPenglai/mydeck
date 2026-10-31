extends RefCounted
class_name EnemyCardRetentionRules

## 健康状态在正常制定时快照；留牌是评分偏好，不改合法性或中途重写意图。
const SINGLE_CORE_PENALTY := 6.0

static func score_modifier(unit: BattleUnitState, card: CardData, context: Dictionary = {}) -> float:
	if unit == null or card == null or unit.enemy_state == null or context.get("committed_step", false):
		return 0.0
	if not bool(unit.enemy_state.runtime_state.get("retain_core_cards", false)):
		return 0.0
	if EnemyIntentCardMatcher.find_in_hand(unit, card.card_id).size() != 1:
		return 0.0
	for definition in ChapterOneIntentSchemeCatalog.for_archetype(unit.enemy_state.enemy_data.archetype_id):
		for step in definition.steps:
			if step.card_id == card.card_id:
				return -SINGLE_CORE_PENALTY
	return 0.0

## 方案前步的任意牌不能消耗后步唯一指定实体；有多余副本则可以使用。
static func reserved_for_later(unit: BattleUnitState, card: CardData, declaration: EnemyIntentDeclaration, context: Dictionary) -> bool:
	if context.get("planning_scheme", false):
		return false # 规划回溯已经逐实体证明全部步骤。
	var plan := unit.enemy_state.intent_plan
	if plan == null or plan.scheme_id.is_empty() or declaration.mode == EnemyIntentDeclaration.Mode.CORE:
		return false
	var index := plan.declarations.find(declaration)
	if index < 0:
		return false
	for later in plan.declarations.slice(index + 1):
		if later.status == &"pending" and later.card_id == card.card_id and EnemyIntentCardMatcher.find_in_hand(unit, card.card_id).size() <= 1:
			return true
	return false
