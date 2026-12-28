extends EnemyBasicStrikeEffect
class_name FishChampionSpearEffect

## 借机攻击只持续到下一自身回合开始。
func play(context: Dictionary = {}, targets: Array = []) -> void:
	strike_target(context, targets[0])
	var u := context.user as BattleUnitState
	if u.is_alive() and not u.has_status("opportunity"):
		u.add_status(OpportunityStatus.new())
