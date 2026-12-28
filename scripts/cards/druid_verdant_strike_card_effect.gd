extends CardEffect
class_name DruidVerdantStrikeCardEffect

# 此处只结算当前牌面。换形与检索由 DruidGuidance 在打击及护甲结算后统一处理。
@export_range(0, 99, 1) var inverted_damage_bonus: int = 3
@export_range(0, 99, 1) var inverted_armor: int = 4


func _init() -> void:
	uses_strike = true


func can_play(context: Dictionary = {}) -> bool:
	var user: BattleUnitState = context.get("user") as BattleUnitState
	return user != null and (not _is_inverted(context) or user.get_active_weapon_equipment() != null)


func requires_weapon_choice(context: Dictionary = {}) -> bool:
	return _is_inverted(context)


func _is_inverted(context: Dictionary) -> bool:
	return int(context.get("druid_orientation", CardEnums.DruidOrientation.UPRIGHT)) == CardEnums.DruidOrientation.INVERTED


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var controller: BattleController = context.get("controller") as BattleController
	var user: BattleUnitState = context.get("user") as BattleUnitState
	var card: CardData = context.get("card") as CardData
	if controller == null or user == null or card == null:
		return

	if not _is_inverted(context):
		user.gain_temporary_mana(1, context)
		return
	if targets.is_empty() or not (targets[0] is BattleUnitState):
		return
	controller.perform_unit_strike_with_options_and_after_effects(
		user, targets[0] as BattleUnitState, card, inverted_damage_bonus, 1.0,
		"兽形猛击", str(context.get("equipment_slot", "")), {}, _finish_strike.bind(context)
	)


func play_on_object(context: Dictionary = {}, target: BattleObjectState = null) -> void:
	var controller: BattleController = context.controller
	controller.perform_object_strike_with_modifier(
		context.user, target, context.card, inverted_damage_bonus, "兽形猛击", context.get("equipment_slot", "")
	)
	controller.resolution_runner.enqueue_after_current_effect_queue(_finish_strike, [context], "兽形猛击护甲")


func _finish_strike(context: Dictionary) -> void:
	var user := context.get("user") as BattleUnitState
	user.gain_armor(inverted_armor, context)
