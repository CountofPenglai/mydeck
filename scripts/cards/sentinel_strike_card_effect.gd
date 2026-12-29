extends CardEffect
class_name SentinelStrikeCardEffect

@export var damage_bonus := 4
@export var slow_stacks := 3


func _init() -> void:
	uses_strike = true


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	# 缓慢跟随实际承受者。护甲吸收不影响命中，双持共用一次打击后回调。
	var receiver := GuardStatus.receiver(c, u, targets[0], true)
	c.perform_unit_strike_with_options_and_after_effects(u, targets[0], context.card, damage_bonus,
		1.0, "穿心投掷", context.equipment_slot, {}, func():
			if receiver.is_alive() and not c.is_hostile_action_cancelled(u, receiver):
				receiver.add_status(SlowStatus.new(slow_stacks)))


func play_on_object(context: Dictionary = {}, target: BattleObjectState = null) -> void:
	var c := context.controller as BattleController
	c.perform_object_strike_with_modifier(context.user, target, context.card, damage_bonus, "穿心投掷", context.equipment_slot)
