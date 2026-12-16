extends RefCounted
class_name DruidResonance

## 选择强化与实际支付分开。延后支付的连击只有追击合法时才触发法力奔涌。
static func affordable(u: BattleUnitState, card: CardData, context: Dictionary) -> bool:
	if u == null or not u.is_druid():
		return false
	var cost := u.get_card_resonance_cost(card, context)
	return cost > 0 and u.can_pay_mana_excluding_card(cost, context.get("burn_card"))


static func pay(c: BattleController, u: BattleUnitState, card: CardData, context: Dictionary, delayed := false) -> bool:
	context.erase("druid_resonance_paid")
	if not u.is_druid() or not context.get("pay_resonance", false):
		return not delayed
	if not affordable(u, card, context):
		return false
	if card.delayed_resonance and not delayed:
		return true
	var cost := u.get_card_resonance_cost(card, context)
	if not u.pay_mana(cost, {"controller": c, "card": card, "reason": "resonance"}):
		return false
	context["druid_resonance_paid"] = true
	c._emit_log("%s 发动法力共鸣，支付%d点法力。" % [u.get_display_name(), cost])
	if BattleTalentRules.has(u, "mana_surge"):
		c.enqueue_trigger(_surge, [u, cost], BattleEffectPriority.BENEFIT, "法力奔涌")
	return true


static func _surge(u: BattleUnitState, cost: int) -> void:
	if BattleTalentRules.claim_turn(u, "mana_surge"):
		u.current_ap += cost
