extends EnemyBasicStrikeEffect
class_name FishChampionSpearEffect

## 枪击的两个后续分支都等待首击和派生效果结束。追击不能改选目标。
@export var recall := false


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	var target: Variant = targets[0]
	c.resolution_runner.begin_attack_scope()
	strike_target(context, target, int(recall))
	c.resolution_runner.end_attack_scope()
	c.enqueue_effect(func():
		if not u.is_alive():
			return
		if recall:
			FishChampionRules.switch_weapon(c, u, null)
		elif target is BattleUnitState and target.is_alive() and EnemyTendencyRules.health_ratio(target) <= 0.5 and u.cell_distance_to(target) <= u.get_attack_range():
			strike_target(context, target, 3), [], 0, "枪击后续", context)
