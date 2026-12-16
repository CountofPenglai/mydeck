extends RefCounted
class_name DruidTurnRules


static func refresh_card(unit: BattleUnitState, card: CardData, context: Dictionary) -> int:
	var event := context.merged({"controller": unit.battle_controller})
	event["zone_card"] = card
	var amount := 1 if card.effect == null else card.effect.get_mana_production(unit, card, event)
	amount = maxi(0, amount) + int(BattleTalentRules.has(unit, "nature_god"))
	var gained := unit.druid_state.refresh(card, amount)
	if gained > 0:
		event["reason"] = "druid_mana_zone_production"
		unit._notify_mana_gained(gained, event)
	return gained


static func resolve_turn_start(unit: BattleUnitState, context: Dictionary = {}) -> int:
	if unit == null or not unit.is_druid():
		return 0
	if unit.is_druid_transformed() and not BattleTalentRules.has(unit, "nature_god"):
		return 0
	var total := 0
	for card in unit.mana_zone.duplicate():
		if card != null and unit.mana_zone.has(card):
			total += refresh_card(unit, card, context)
	return total


static func resolve_turn_end(_controller: BattleController, unit: BattleUnitState, _context: Dictionary = {}) -> void:
	if unit != null and unit.is_druid():
		unit.druid_state.temporary = 0


static func summary(unit: BattleUnitState) -> String:
	var state := unit.druid_state
	var lines := PackedStringArray(["先使用临时法力，再按入区先后支付。临时法力在自身回合结束时清除。"])
	lines.append("每回合开始刷新法力区。" if BattleTalentRules.has(unit, "nature_god") else "人形回合开始刷新法力区，兽形保留余额。")
	for card in unit.mana_zone:
		lines.append("%s   %d / %d" % [card.card_name, state.remaining(card), state.production(card)])
	return "\n".join(lines)


static func payment_preview(unit: BattleUnitState, cost: int, excluded: CardData = null) -> String:
	var plan := unit.druid_state.payment(cost, excluded)
	if plan.is_empty():
		return "法力不足"
	var parts := PackedStringArray()
	if plan.temporary > 0:
		parts.append("临时法力 %d" % plan.temporary)
	for card in plan.cards:
		parts.append("第%d张 %s %d" % [unit.mana_zone.find(card) + 1, card.card_name, plan.cards[card]])
	return "、".join(parts)
