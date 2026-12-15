extends EnemyBasicStrikeEffect
class_name FishPriestStrikeEffect

## 后续护甲与伤害量无关，包括打击物件。
func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	c.resolution_runner.begin_attack_scope()
	strike_target(context, targets[0])
	c.resolution_runner.end_attack_scope()
	c.enqueue_effect(func():
		if u.is_alive():
			u.gain_armor(3, context), [], 0, "苍翠打击·护甲", context)
