extends CardEffect
class_name FishPriestHealEffect

## 本场持续的赐福只能赋予其他友军。
func is_unit_target_allowed(context: Dictionary = {}, target: BattleUnitState = null) -> bool:
	return target != null and target.is_deployed and target != context.user and target.faction == context.user.faction


func play(context: Dictionary = {}, targets: Array = []) -> void:
	if targets[0].is_alive():
		TideBlessingStatus.grant(context.user, targets[0], false)
