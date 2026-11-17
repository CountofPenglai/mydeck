extends StatusEffect
class_name DruidDelayedDamageStatus


func _init() -> void:
	trigger_priorities = {"on_turn_start": BattleEffectPriority.PENALTY, "on_turn_end": BattleEffectPriority.PENALTY}
	status_id = "druid_anomaly"
	is_corruptible_counter = true
	display_name = "异常"


func on_turn_start(unit: BattleUnitState, context: Dictionary = {}) -> void:
	if unit == null or stacks <= 0:
		return
	var controller := context.get("controller") as BattleController
	if controller == null:
		return
	var amount := stacks
	stacks = 0
	controller.lose_life(unit, unit, amount, "异常爆发")
