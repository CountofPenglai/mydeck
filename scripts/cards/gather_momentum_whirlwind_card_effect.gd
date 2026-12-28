extends CardEffect
class_name GatherMomentumWhirlwindCardEffect

@export_range(0, 99, 1) var armor_gain: int = 4
@export_range(0, 12, 1) var attack_range_bonus: int = 1
@export_range(0, 99, 1) var finisher_damage: int = 3


func get_target_type_for_mode(_context: Dictionary = {}, play_mode: int = CardEnums.CardPlayMode.NORMAL, default_target_type: int = CardEnums.TargetType.NONE) -> int:
	if play_mode == CardEnums.CardPlayMode.MOMENTUM:
		return CardEnums.TargetType.ALL

	return default_target_type


func requires_weapon_choice(context: Dictionary = {}) -> bool:
	return int(context.get("play_mode", CardEnums.CardPlayMode.NORMAL)) == CardEnums.CardPlayMode.MOMENTUM


func are_targets_valid(context: Dictionary = {}, _targets: Array = [], write_log: bool = true) -> bool:
	var play_mode := int(context.get("play_mode", CardEnums.CardPlayMode.NORMAL))
	if play_mode != CardEnums.CardPlayMode.MOMENTUM:
		return true

	var controller: BattleController = context.get("controller") as BattleController
	var user: BattleUnitState = context.get("user") as BattleUnitState
	if controller == null or user == null:
		return false

	var targets: Array[BattleUnitState] = controller.get_units_in_attack_range(
		user,
		attack_range_bonus,
		BattleController.UnitFilter.OPPONENTS,
		str(context.get("equipment_slot", ""))
	)
	var objects := controller.get_battle_objects_in_range(
		user.cell,
		user.get_attack_range(str(context.get("equipment_slot", ""))) + attack_range_bonus
	)
	if targets.is_empty() and objects.is_empty():
		if write_log:
			controller._emit_log("%s 攻击范围 + %.0f 内没有敌人。" % [user.get_display_name(), attack_range_bonus])
		return false

	return true


func play(context: Dictionary = {}, _targets: Array = []) -> void:
	var controller: BattleController = context.get("controller") as BattleController
	var user: BattleUnitState = context.get("user") as BattleUnitState
	var card: CardData = context.get("card") as CardData
	if controller == null or user == null:
		return

	var play_mode := int(context.get("play_mode", CardEnums.CardPlayMode.NORMAL))
	if play_mode == CardEnums.CardPlayMode.MOMENTUM:
		_play_whirlwind(context, controller, user, card)
		return

	WarriorStanceService.enter_stance(controller, user, context)
	user.gain_armor(armor_gain, context)

func has_finisher(context: Dictionary = {}) -> bool:
	return int(context.get("play_mode", CardEnums.CardPlayMode.NORMAL)) == CardEnums.CardPlayMode.MOMENTUM


func _play_whirlwind(context: Dictionary, controller: BattleController, user: BattleUnitState, card: CardData) -> void:
	var equipment_slot := str(context.get("equipment_slot", ""))
	var damage_modifier := finisher_damage if bool(context.get("finisher_active", false)) else 0
	var targets: Array[BattleUnitState] = controller.get_units_in_attack_range(
		user,
		attack_range_bonus,
		BattleController.UnitFilter.OPPONENTS,
		equipment_slot
	)

	var victims: Array = []
	victims.append_array(targets)
	victims.append_array(controller.get_battle_objects_in_range(user.cell, user.get_attack_range(equipment_slot) + attack_range_bonus))
	controller.strike_resolver.perform_area_strike(context, victims, damage_modifier, "回旋斩")


func uses_queued_resolution_steps(_context: Dictionary = {}, _targets: Array = []) -> bool:
	return true
