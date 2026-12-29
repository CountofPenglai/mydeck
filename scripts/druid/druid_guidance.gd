extends RefCounted
class_name DruidGuidance

const SEARCH_ACTIONS := {
	CardData.Guidance.DAWN: "druid_dawn_search",
	CardData.Guidance.MOON: "druid_moon_search",
}


static func _refreshes_each_turn(user: BattleUnitState) -> bool:
	return BattleTalentRules.has(user, "sun_moon")


static func search_period_label(user: BattleUnitState) -> String:
	return "每个自身回合" if _refreshes_each_turn(user) else "每场战斗"


## 同一角色的同词条共享上次成功检索的回合。日月同辉只看自身回合，换形不刷新。
static func search_cost(user: BattleUnitState, kind: int) -> int:
	var last_turn := int(user.battle_action_flags.get(SEARCH_ACTIONS[kind], -1))
	if last_turn < 0 or (_refreshes_each_turn(user) and last_turn != user.turn_serial):
		return 0
	for card in user.enchant_zone:
		if card.card_id == CardIds.DRUID_TWILIGHT_SONG:
			return 2
	return -1


static func can_retrieve(user: BattleUnitState, kind: int) -> bool:
	var cost := search_cost(user, kind)
	return cost == 0 or (cost > 0 and user.can_pay_mana(cost))


## 正文及卡牌去向结算后，从本次出牌锁定的牌面读取词条。
## 检索仍在同一行动中，结束选择才收集“打出后”触发。
static func schedule(c: BattleController, frame: BattleCardFrame, completed: Callable) -> bool:
	if not frame.user.is_druid():
		return false
	var kind := frame.card.guidance(frame.context.extra)
	if kind == CardData.Guidance.NONE:
		return false
	c.resolution_runner.enqueue_after_current_effect_queue(_change, [c, frame, kind, completed], "晨光与月影换形")
	return true


static func _change(c: BattleController, frame: BattleCardFrame, kind: int, completed: Callable) -> void:
	if not frame.user.is_alive():
		completed.call()
		return
	c.request_druid_form_change(frame.user, kind == CardData.Guidance.MOON, {
		"source_card": frame.card, "reason": "guidance", "card_context": frame.context,
	})
	c.resolution_runner.enqueue_after_current_effect_queue(_choose, [c, frame, kind, completed], "对向词条检索")


static func _choose(c: BattleController, frame: BattleCardFrame, kind: int, completed: Callable) -> void:
	var u := frame.user
	# 换形及其派生效果已经结清。次数用尽时跳过选牌，仍要继续出牌后结算。
	if not u.is_alive() or not can_retrieve(u, kind):
		completed.call()
		return
	var opposite := CardData.Guidance.DAWN if kind == CardData.Guidance.MOON else CardData.Guidance.MOON
	var keyword := "晨光指引" if opposite == CardData.Guidance.DAWN else "月影化形"
	var prompt := "可检索1张带【%s】的牌（%s限一次，跳过不消耗）" % [keyword, search_period_label(u)]
	var cost := search_cost(u, kind)
	if cost > 0:
		prompt = "可支付%d点法力检索1张带【%s】的牌（跳过不支付）" % [cost, keyword]
	var search := {"viewed": false, "cost": cost}
	if not c.resolution_runner.request_zone_card_choice(
		u, frame.card, PackedStringArray(["draw", "discard"]), 0, 1, prompt,
		_retrieve.bind(c, u, kind, search, completed), _matches.bind(opposite), true):
		completed.call()
		return
	var choice = c.resolution_runner.get_pending_hand_card_choice()
	if choice != null:
		choice.set_meta("guidance_search", search)


static func _matches(card: CardData, kind: int) -> bool:
	return card != null and card.has_guidance(kind)


static func mark_viewed(choice: BattleCardChoiceState) -> void:
	if choice != null and choice.has_meta("guidance_search"):
		choice.get_meta("guidance_search")["viewed"] = true


static func _retrieve(selected: Array[CardData], c: BattleController, u: BattleUnitState, kind: int, search: Dictionary, completed: Callable) -> void:
	if not selected.is_empty() and (search.cost == 0 or u.can_pay_mana(search.cost)):
		var chosen := selected[0]
		var from_draw := u.draw_pile.has(chosen)
		var moved := u.move_draw_card_to_hand(chosen) if from_draw else u.move_discard_card_to_hand(chosen)
		if moved:
			if search.cost > 0:
				u.pay_mana(search.cost, {"controller": c, "reason": "guidance"})
			u.battle_action_flags[SEARCH_ACTIONS[kind]] = u.turn_serial
			DruidTalentRules.retrieved(u, chosen, kind)
		search.viewed = search.viewed or from_draw
	if search.viewed:
		u.shuffle_draw_pile(c.rng)
	completed.call()
