extends EnemyBasicStrikeEffect
class_name FishChampionParryEffect

## 佯攻后的护甲与架势不依赖实际生命损失。
func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	strike_target(context, targets[0], -2)
	c.enqueue_effect(func():
		if u.is_alive():
			u.gain_armor(4, context)
			WarriorStanceService.enter_stance(c, u, context), [], 0, "沉剑收身", context)
