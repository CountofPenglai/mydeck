extends CardEffect
class_name DruidMoonlitMendCardEffect

@export_range(0, 99, 1) var base_amount: int = 4
@export_range(0, 99, 1) var inverted_base_amount: int = 6
@export_range(0, 99, 1) var resonance_extra: int = 2


func is_unit_target_allowed(context: Dictionary = {}, target: BattleUnitState = null) -> bool:
	var u := context.get("user") as BattleUnitState
	return target != null and (int(context.get("druid_orientation", 0)) == CardEnums.DruidOrientation.UPRIGHT or (u != null and target.faction != u.faction))


func are_targets_valid(context: Dictionary = {}, targets: Array = [], _log := true) -> bool:
	return targets.size() == 1 and targets[0] is BattleUnitState and is_unit_target_allowed(context, targets[0])


func amount_for(inverted: bool, resonating: bool) -> int:
	if inverted:
		return inverted_base_amount + (4 if resonating else 0)
	return base_amount + (resonance_extra if resonating else 0)


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var controller: BattleController = context.get("controller") as BattleController
	var user: BattleUnitState = context.get("user") as BattleUnitState
	var card: CardData = context.get("card") as CardData
	if controller == null or user == null or card == null:
		return

	var inverted := int(context.get("druid_orientation", CardEnums.DruidOrientation.UPRIGHT)) == CardEnums.DruidOrientation.INVERTED
	var amount := amount_for(inverted, context.get("druid_resonance_paid", false))

	for target in targets:
		if target == null or not (target is BattleUnitState):
			continue
		var target_unit: BattleUnitState = target as BattleUnitState
		if target_unit.faction == user.faction:
			if not inverted:
				controller.heal_unit(user, target_unit, amount, "月光")
		else:
			var damage_context := context.merged({"source_card": card, "damage_type": CardEnums.DamageType.INTELLIGENCE, "attack": true, "range_type": EquipmentData.WeaponRangeType.RANGED})
			controller.apply_damage(user, target_unit, maxi(0, amount + user.get_damage_bonus(damage_context)), "月火", damage_context)
