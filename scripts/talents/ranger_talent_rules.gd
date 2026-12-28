extends RefCounted
class_name RangerTalentRules

const TRAPS := [CardIds.RANGER_EXOTIC_SAMPLING, CardIds.RANGER_WAITING_PREY, CardIds.RANGER_HUNTING_GROUND_LOCKDOWN]


static func draw_traps(u: BattleUnitState) -> void:
	var remaining := 2
	# 从牌库顶向下逐张定向抽取，保留其余牌的次序。抽牌可派生效果。
	var cards := u.draw_pile.duplicate()
	cards.reverse()
	for card in cards:
		if card.card_id in TRAPS and u.draw_specific_card(card, {"controller": u.battle_controller, "reason": "trap_master"}):
			remaining -= 1
			if remaining == 0:
				break


static func free_combo(u: BattleUnitState, card: CardData, mode: int) -> bool:
	return mode == CardEnums.CardPlayMode.COMBO and card != null and card.has_combo and BattleTalentRules.has(u, "chameleon")


static func can_hunt(c: BattleController, u: BattleUnitState, resolving := false) -> bool:
	return BattleTalentRules.has(u, "endless_hunt") and c._can_submit_turn_action(u, "无尽狩猎", false, resolving) \
		and u.get_current_health() > 1 and u.battle_action_flags.get("endless_round", -1) != c.battle_round


static func hunt(c: BattleController, u: BattleUnitState) -> bool:
	if not can_hunt(c, u):
		return false
	return c.push_action_frame(BattleActionFrame.create(Callable(RangerTalentRules, "_pay"), [c, u], 0, "无尽狩猎"))


static func _pay(c: BattleController, u: BattleUnitState) -> void:
	if not can_hunt(c, u, true):
		return
	var price := floori(u.get_current_health() / 2.0)
	if c.lose_life(u, u, price, "无尽狩猎") == price:
		u.battle_action_flags["endless_round"] = c.battle_round
		u.battle_action_flags["extra_turn"] = true
		c.state_changed.emit()


## 在正常回合推进前消费一次。保留本轮原顺位和轮次，复用完整的开始与抽牌阶段。
static func begin_extra_turn(c: BattleController, u: BattleUnitState) -> bool:
	if u == null or not u.battle_action_flags.erase("extra_turn") or not u.is_alive():
		return false
	c.turn_flow_state = BattleController.TurnFlowState.START_PENDING
	if BattleTurnPhaseService.begin_turn(c, u):
		return true
	c.turn_flow_state = BattleController.TurnFlowState.IDLE
	return false


static func melee_lifesteal(u: BattleUnitState, data: Dictionary) -> bool:
	return data.get("strike", false) and data.get("range_type", -1) == EquipmentData.WeaponRangeType.MELEE \
		and BattleTalentRules.has(u, "hunt_goddess")


static func after_strike(u: BattleUnitState, context: Dictionary) -> void:
	if not BattleTalentRules.has(u, "hunt_goddess") or u.battle_controller == null:
		return
	var c := u.battle_controller
	if c.current_unit != u or u.turn_serial < 1 or context.get("goddess_followup", false):
		return
	var slot := str(context.get("equipment_slot", "weapon"))
	var weapon := context.get("strike_equipment") as EquipmentData
	if weapon == null:
		return
	var key := "goddess_%d_%s" % [weapon.get_instance_id(), slot]
	if u.battle_action_flags.get(key, -1) == u.turn_serial:
		return
	u.battle_action_flags[key] = u.turn_serial
	var target: Variant = context.get("original_target", context.get("target_object", context.get("target")))
	c.enqueue_trigger(Callable(RangerTalentRules, "_follow"), [u, weapon, slot, target],
		BattleEffectPriority.BENEFIT, "狩猎女神", context)


static func _follow(u: BattleUnitState, weapon: EquipmentData, slot: String, target: Variant) -> void:
	var c := u.battle_controller
	if c == null or u.character_state.weapon_equipment != weapon:
		return
	# 仅在这次追击的同步选点与打击内绕过弹药和冷却。派生效果从打击快照读取标记。
	u.ranger_state.followup_slot = slot
	if c.can_basic_attack_target(u, target, u.cell, slot):
		if target is BattleUnitState:
			c.perform_strike_with_options(u, target, null, 0, 1.0, "狩猎女神", slot, {"goddess_followup": true, "skip_ranger_ambush": true})
		elif target is BattleObjectState:
			c.perform_object_strike_with_modifier(u, target, null, 0, "狩猎女神", slot)
	u.ranger_state.followup_slot = ""
