extends CardEffect
class_name FishPriestHealEffect

## 只向受伤友军提供合法选项，治疗量与优先级使用同一个阈值。
const AMOUNT := 4


func is_unit_target_allowed(context: Dictionary = {}, target: BattleUnitState = null) -> bool:
	return target != null and target.is_deployed and target.faction == context.user.faction and target.get_current_health() < target.get_max_health()


func play(context: Dictionary = {}, targets: Array = []) -> void:
	if targets[0].is_alive():
		context.controller.heal_unit(context.user, targets[0], AMOUNT, "月光祈愈")
