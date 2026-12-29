extends CardEffect
class_name MercilessSlaughterCardEffect

const THRESHOLD_MULTIPLIER := 3
const HEAL := 15


func _init() -> void:
	uses_strike = true


func is_object_target_allowed(_context: Dictionary = {}, _target: BattleObjectState = null) -> bool:
	return false


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c: BattleController = context.controller
	var u: BattleUnitState = context.user
	var t: BattleUnitState = targets[0]
	var slot: String = context.get("equipment_slot", "weapon")
	var threshold := u.build_strike_profile_object(slot, context).primary_base_damage * THRESHOLD_MULTIPLIER
	# 等首击和死亡保护结算完，坚韧救回的目标仍需接受后续斩杀。
	c.perform_unit_strike_with_after_effects(u, t, context.card, "无情屠杀", slot,
		_execute.bind(c, u, t, context.card, threshold))


func _execute(c: BattleController, u: BattleUnitState, t: BattleUnitState, card: CardData, threshold: int) -> void:
	if t.is_alive() and t.get_current_health() <= threshold:
		BattleDeathService.request_execution(c, u, t, {"controller": c, "source_card": card,
			"reason": "execution", "action_id": c.get_current_action_id()})


## 直接击杀和斩杀统一等死亡确认，坚韧拦截时不会触发。
func on_confirmed_kill(c: BattleController, user: BattleUnitState, _target: BattleUnitState) -> void:
	c.heal_unit(user, user, HEAL, "无情屠杀")
