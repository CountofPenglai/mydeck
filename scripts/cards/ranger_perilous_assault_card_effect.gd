extends RangerWeaponCardEffect
class_name RangerPerilousAssaultCardEffect


func get_fixed_equipment_slot(_context: Dictionary = {}) -> String:
	return "weapon"


func requires_weapon_choice(_context: Dictionary = {}) -> bool:
	return false


func can_play(context: Dictionary = {}) -> bool:
	var user := context.get("user") as BattleUnitState
	return user != null and _is_dagger_slot(user, "weapon") and user.can_use_attack_mode("weapon", context)


func play(context: Dictionary = {}, targets: Array = []) -> void:
	if targets.size() != 1 or not (targets[0] is BattleUnitState):
		return
	var user := context.get("user") as BattleUnitState
	var bonus := _damage_bonus(user, context)
	_enqueue_weapon_strike(context, targets[0] as BattleUnitState, "险步突袭", bonus, 1.0, {}, effect_priority)
	_enqueue_combo_completion(context)


func play_on_object(context: Dictionary = {}, target: BattleObjectState = null) -> void:
	var user := context.get("user") as BattleUnitState
	var controller := context.get("controller") as BattleController
	var card := context.get("card") as CardData
	if user == null or controller == null or card == null or target == null:
		return
	var bonus := _damage_bonus(user, context)
	controller.perform_object_strike_with_modifier(user, target, card, bonus, "险步突袭", "weapon")


func _damage_bonus(user: BattleUnitState, context: Dictionary) -> int:
	var high_combo := int(context.get("ranger_preplay_combo", user.ranger_state.combo_points)) >= 5
	var small_hand := int(context.get("ranger_preplay_hand_size", user.hand.size())) <= 3
	return (2 if high_combo else 0) + (2 if small_hand else 0)


func uses_queued_resolution_steps(_context: Dictionary = {}, _targets: Array = []) -> bool:
	return true
