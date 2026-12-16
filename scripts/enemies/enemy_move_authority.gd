extends RefCounted
class_name EnemyMoveAuthority

## 招式只授权当前正在提交的那一张行动牌。单凭卡牌 ID 或传入标记不能绕过手牌、费用和步骤检查。
static func available(unit: BattleUnitState, id: StringName) -> bool:
	var state := unit.enemy_state
	var limit := int(state.enemy_data.action_limits.get(id, 0))
	return limit == -1 or int(state.action_uses.get(id, 0)) < limit


static func authorized(unit: BattleUnitState, card: CardData, context: Dictionary) -> bool:
	if unit.enemy_state == null or unit.enemy_state.enemy_data.moves.is_empty():
		return false
	var plan := unit.enemy_state.intent_plan
	if plan == null or plan.move == null or not plan.move.permits_weapon(unit.enemy_state) or plan.is_finished() or plan.move_paid or not plan.turn_started:
		return false
	if plan.pending_action == null or plan.pending_action.card != card or context.has("ap_cost_override"):
		return false
	if plan.move_step >= plan.declarations.size() or plan.pending_declaration != plan.declarations[plan.move_step]:
		return false
	var step := plan.pending_declaration
	return step.status == &"executing" and step.card_id == card.card_id and available(unit, card.card_id) \
		and card.ap_cost <= plan.get_slot_cap(plan.move_step) and unit.enemy_state.enemy_data.moves.has(plan.move)


## 付款事务所有可回滚检查完成后才消耗次数。付款后被闪避或目标消失均不退还。
static func paid(unit: BattleUnitState, card: CardData) -> void:
	var state := unit.enemy_state
	state.intent_plan.move_paid = true
	if state.intent_plan.move == state.curse_move and unit.has_status("last_order"):
		unit.remove_status("last_order")
	state.action_uses[card.card_id] = int(state.action_uses.get(card.card_id, 0)) + 1


static func is_paid_source(unit: BattleUnitState, card: CardData) -> bool:
	var plan := unit.enemy_state.intent_plan if unit.enemy_state != null else null
	return plan != null and plan.move_paid and plan.pending_action != null and plan.pending_action.card == card
