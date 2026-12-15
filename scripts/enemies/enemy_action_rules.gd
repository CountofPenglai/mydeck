extends RefCounted
class_name EnemyActionRules

## 敌人行动提交前的费用闸门。真实AP只存于单位，意图预算仅限制可支出额度。
## 这里只读重算费用；实际扣费与行动完成效果由战斗公共入口和结算栈负责。
static func current_cost(c: BattleController, u: BattleUnitState, action: EnemyIntentAction) -> int:
	if c == null or u == null or action == null or not action.is_valid():
		return -1
	match action.kind:
		EnemyIntentAction.Kind.CARD:
			if not u.hand.has(action.card) and not EnemyMoveAuthority.authorized(u, action.card, action.play_context):
				return -1
			var context := action.play_context.duplicate()
			context["equipment_slot"] = action.card.resolve_equipment_slot(context.merged({"controller": c, "user": u, "card": action.card}, true))
			context["play_mode"] = CardEnums.CardPlayMode.NORMAL
			return maxi(0, int(context["ap_cost_override"])) if context.has("ap_cost_override") else c.get_card_ap_cost(u, action.card, context)
		EnemyIntentAction.Kind.BASIC_ATTACK:
			return c.config.basic_attack_ap_cost
		EnemyIntentAction.Kind.MOVE:
			if not BattleCardPathMovement.is_path_valid(c, u, action.path):
				return -1
			var movement_cost := c._get_path_movement_cost(u, action.path)
			return u.get_move_ap_cost(movement_cost, c.config) if movement_cost > 0 else 0
	return -1


static func prepare(c: BattleController, u: BattleUnitState, action: EnemyIntentAction, budget: int = -1) -> bool:
	var cost := current_cost(c, u, action)
	if cost < 0 or cost > u.current_ap or (budget >= 0 and cost > budget):
		return false
	# 刷新旧候选的报价，供意图记账；绝不能通过补足单位AP来满足预算。
	action.ap_cost = cost
	return true
