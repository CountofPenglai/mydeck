extends EnemyBasicStrikeEffect
class_name FortressSnipeEffect

## 最大射程和射线走远程武器校验。贴身和已失效的点名不允许改选。
func are_targets_valid(context: Dictionary = {}, targets: Array = [], _write_log: bool = true) -> bool:
	return targets.size() == 1 and targets[0] is BattleUnitState and context.user.cell_distance_to(targets[0]) >= 2


func play(context: Dictionary = {}, targets: Array = []) -> void:
	strike_target(context, targets[0], 4)
