extends CardEffect
class_name WarriorFieldRefitCardEffect

@export var damage_bonus := 2


func _init() -> void:
	uses_strike = true


func get_target_type_for_mode(_context: Dictionary = {}, mode: int = CardEnums.CardPlayMode.NORMAL, default_type: int = CardEnums.TargetType.NONE) -> int:
	return CardEnums.TargetType.SELF if mode == CardEnums.CardPlayMode.MOMENTUM else default_type


func requires_weapon_choice(context: Dictionary = {}) -> bool:
	return context.get("play_mode") != CardEnums.CardPlayMode.MOMENTUM


func can_play(context: Dictionary = {}) -> bool:
	return requires_weapon_choice(context) or context.controller.can_switch_prepared_weapon(context.user)


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.controller as BattleController
	if context.play_mode == CardEnums.CardPlayMode.MOMENTUM:
		c.switch_prepared_weapon(context.user)
		return
	# 新架势不能强化本次攻击，须等待双持和打击派生效果结清。
	c.perform_unit_strike_with_options_and_after_effects(context.user, targets[0], context.card,
		damage_bonus, 1.0, "临阵换装", context.equipment_slot, {},
		WarriorStanceService.enter_stance.bind(c, context.user, context))


func play_on_object(context: Dictionary = {}, target: BattleObjectState = null) -> void:
	var c := context.controller as BattleController
	c.perform_object_strike_with_modifier(context.user, target, context.card, damage_bonus, "临阵换装", context.equipment_slot)
	c.enqueue_effect(WarriorStanceService.enter_stance, [c, context.user, context], 0, "进入架势", context)
