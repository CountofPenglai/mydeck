extends "res://scripts/cards/druid_weapon_spell.gd"
class_name DruidBloodwoodCovenantCardEffect


const ROOT_STATUS := preload("res://scripts/status/druid_root_status.gd")
const TURN_DAMAGE_BONUS_STATUS := preload("res://scripts/status/druid_turn_damage_bonus_status.gd")


func is_unit_target_allowed(context: Dictionary = {}, target: BattleUnitState = null) -> bool:
	var user := context.get("user") as BattleUnitState
	if user == null or target == null:
		return false
	return target != user if _is_upright(context) else target.faction != user.faction


func are_targets_valid(context: Dictionary = {}, targets: Array = [], _write_log: bool = true) -> bool:
	return targets.size() == 1 and targets[0] is BattleUnitState and is_unit_target_allowed(context, targets[0] as BattleUnitState)


func weapon_bonus(context: Dictionary) -> int:
	if _is_upright(context):
		return context.user.get_available_mana()
	return 4 * _count_rooted_in_weapon_range(context.controller, context.user, context.get("equipment_slot", ""))


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var target: BattleUnitState = targets[0]
	if _is_upright(context) and target.faction == context.user.faction:
		var bonus := TURN_DAMAGE_BONUS_STATUS.new() as StatusEffect
		bonus.stacks = weapon_bonus(context)
		target.add_status(bonus)
		target.add_status(ROOT_STATUS.new())
	else:
		super.play(context, targets)


func _after_spell(context: Dictionary, target: BattleUnitState) -> void:
	if _is_upright(context) and target.is_alive():
		target.add_status(ROOT_STATUS.new())


func _count_rooted_in_weapon_range(controller: BattleController, user: BattleUnitState, equipment_slot: String) -> int:
	var count := 0
	for candidate_value in controller.units:
		var candidate := candidate_value as BattleUnitState
		if candidate == null or not candidate.is_alive() or not candidate.has_status("druid_root"):
			continue
		if user.get_range_distance_to(candidate, {"controller": controller, "equipment_slot": equipment_slot}) <= controller.get_effective_attack_range_against(user, candidate, equipment_slot):
			count += 1
	return count


func _is_upright(context: Dictionary) -> bool:
	return not context.card._is_inverted_context(context)
