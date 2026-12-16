extends RefCounted
class_name DruidTalentRules

## 每一种检索词条独立计次，检索成功才占用本回合的机会。
static func retrieved(u: BattleUnitState, card: CardData, kind: int) -> void:
	if not BattleTalentRules.has(u, "orbit") or u.battle_controller.current_unit != u:
		return
	var key := "orbit_%d" % kind
	if int(u.battle_action_flags.get(key, -1)) == u.turn_serial:
		return
	u.battle_action_flags[key] = u.turn_serial
	u.get_card_runtime_state(card)["orbit"] = u.turn_serial


static func orbit_free(u: BattleUnitState, card: CardData) -> bool:
	return BattleTalentRules.has(u, "orbit") and u.battle_controller != null and u.battle_controller.current_unit == u \
		and int(u.get_card_runtime_state(card, false).get("orbit", -1)) == u.turn_serial


static func paid(c: BattleController, u: BattleUnitState, card: CardData) -> void:
	if orbit_free(u, card):
		u.get_card_runtime_state(card).erase("orbit")
		c.enqueue_trigger(Callable(c, "lose_life"), [u, u, 2, "日月轮转"], BattleEffectPriority.PENALTY, "日月轮转")


## 开场仅播种一次，光环在取值时读取当前根系，涵盖后来获得根系的单位。
static func seed_roots(u: BattleUnitState) -> void:
	for ally in u.battle_controller.units:
		if ally != u and ally.faction == u.faction and ally.is_deployed and ally.is_alive() and not ally.has_status("druid_root"):
			ally.add_status(DruidRootStatus.new())


static func tree_bonus(u: BattleUnitState) -> int:
	if u == null or u.battle_controller == null or not u.has_status("druid_root"):
		return 0
	var bonus := 0
	for source in u.battle_controller.units:
		if source.faction == u.faction and source.is_alive() and source.is_deployed and BattleTalentRules.has(source, "world_tree"):
			bonus += 2
	return bonus


static func choose_face(u: BattleUnitState, card: CardData) -> bool:
	return card.is_druid_dual_card and BattleTalentRules.has(u, "unity")


static func valid_face(u: BattleUnitState, card: CardData, orientation: int) -> bool:
	return orientation == u.get_druid_card_orientation(card) or (choose_face(u, card) and orientation in [
		CardEnums.DruidOrientation.UPRIGHT, CardEnums.DruidOrientation.INVERTED])


static func sacrifices(u: BattleUnitState, card: CardData) -> Array[CardData]:
	var result: Array[CardData] = []
	if not BattleTalentRules.has(u, "burn_forest") or not u.hand.has(card) or orbit_free(u, card):
		return result
	for source in u.mana_zone:
		if source != card and not source.is_curse_card():
			result.append(source)
	return result


## 只代付正常手牌的 AP。选牌、目标和共鸣校验时保留原区域，提交才真正放逐。
static func valid_payment(u: BattleUnitState, card: CardData, mode: int, context: Dictionary, cost: int) -> bool:
	if not context.has("burn_card"):
		return true
	return cost > 0 and mode == CardEnums.CardPlayMode.NORMAL and sacrifices(u, card).has(context.burn_card)


static func pay(u: BattleUnitState, context: Dictionary) -> bool:
	if not context.has("burn_card"):
		return true
	var card := context.get("burn_card") as CardData
	return card != null and u.mana_zone.has(card) and u.move_card_to_exile(card)


static func choices(c: BattleController, u: BattleUnitState, card: CardData) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if choose_face(u, card):
		for face in [CardEnums.DruidOrientation.UPRIGHT, CardEnums.DruidOrientation.INVERTED]:
			result.append({"druid_orientation": face})
	elif not sacrifices(u, card).is_empty() and c.get_card_ap_cost(u, card) > 0:
		result.append({})
		for source in sacrifices(u, card):
			result.append({"burn_card": source})
	return result
