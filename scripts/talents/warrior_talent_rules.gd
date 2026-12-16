extends RefCounted
class_name WarriorTalentRules

## 余势的 AP 是牌面条件，普通牌的 AP 是基础费用。二者共用同一个补差规则。
static func veteran(u: BattleUnitState, mode: int) -> bool:
	return mode == CardEnums.CardPlayMode.MOMENTUM and BattleTalentRules.has(u, "veteran") \
		and u.battle_controller != null and u.battle_controller.current_unit == u and u.turn_serial > 0 \
		and u.battle_action_flags.get("talent_veteran", -1) != u.turn_serial


static func life_cost(u: BattleUnitState, amount: int) -> int:
	return maxi(0, amount - maxi(0, u.current_ap)) * 3


static func affordable(u: BattleUnitState, amount: int) -> bool:
	if u == null:
		return false
	if u.current_ap >= amount:
		return true
	return BattleTalentRules.has(u, "blood_throne") and u.get_current_health() > life_cost(u, amount)


static func pay(u: BattleUnitState, amount: int) -> bool:
	if not affordable(u, amount):
		return false
	var hp := life_cost(u, amount)
	if hp > 0:
		if u.battle_controller == null or u.battle_controller.lose_life(u, u, hp, "血铸王座") != hp:
			return false
	u.current_ap -= mini(amount, maxi(0, u.current_ap))
	return true


static func mark_momentum(context: CardPlayContext) -> void:
	if veteran(context.user, context.play_mode) and BattleTalentRules.claim_turn(context.user, "veteran"):
		context.extra["return_momentum"] = true


static func return_momentum(frame: BattleCardFrame) -> void:
	if frame.context.extra.get("return_momentum", false) and frame.user.has_card_in_exile(frame.card):
		frame.user.exiled_pile.erase(frame.card)
		frame.user.hand.append(frame.card)


static func finish(c: BattleController, scope: WarriorFinisherScope) -> void:
	var u := scope.owner
	var retained := BattleTalentRules.claim_turn(u, "immortal")
	if not retained and not BattleTalentRules.has(u, "war_god"):
		WarriorStanceService.end_stance(c, u, scope.context)
	c.resolution_runner.begin_trigger_event(&"finisher_completed")
	BattleTalentRules.collect(u, ["wrath", "blood_finisher"])
	if retained:
		BattleTalentRules.collect(u, ["immortal"])
	c.resolution_runner.end_trigger_event()


static func dual_passives(u: BattleUnitState) -> bool:
	return BattleTalentRules.has(u, "master_arms") and u.character_state.reserve_weapon_equipment != null


## 两把武器各自的切出先于切入。对外仍只广播一次换装，物理交换也只做一次。
static func switch_effects(u: BattleUnitState, before: EquipmentData, after: EquipmentData, context: Dictionary) -> void:
	var result: Dictionary = context.switch_result
	var old_face := int(result.get("old_face", 0))
	var new_face := int(result.get("new_face", 0))
	var both := dual_passives(u) and before != null and after != null and before == u.character_state.reserve_weapon_equipment
	if before != null:
		u.notify_equipment_switched_out(before, old_face, context)
	if both:
		u.notify_equipment_switched_out(after, new_face, context)
	if after != null:
		u.notify_equipment_switched_in(after, new_face, context)
	if both:
		u.notify_equipment_switched_in(before, old_face, context)
