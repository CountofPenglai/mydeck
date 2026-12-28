extends CardEffect
class_name LakeHealEffect

const AMOUNT := 12


## 缺血门槛只用于选人，公布后不因友军获得治疗而换人或降低代价。
func is_unit_target_allowed(context: Dictionary = {}, target: BattleUnitState = null) -> bool:
	var u := context.user as BattleUnitState
	return u.get_current_health() > AMOUNT and target != null and target != u and target.is_deployed and target.is_alive() and target.faction == u.faction


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var u := context.user as BattleUnitState
	if is_unit_target_allowed(context, targets[0]):
		context.controller.lose_life(u, u, AMOUNT, "舍身祈愿")
		context.controller.heal_unit(u, targets[0], AMOUNT, "舍身祈愿")
		TideBlessingStatus.grant(u, targets[0], true)
