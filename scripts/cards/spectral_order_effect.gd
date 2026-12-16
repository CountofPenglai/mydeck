extends CardEffect
class_name SpectralOrderEffect

## 前一步命令结算完，下一步再看另一件遗兵的存活和本体剩余 AP。
func can_pay_play_cost(context: Dictionary = {}) -> bool:
	if context.get("planning_move", false):
		return true
	var u := context.get("user") as BattleUnitState
	return u != null and SpectralRelics.recipient(context.controller, u) != null


func play(context: Dictionary = {}, _targets: Array = []) -> void:
	var unit := SpectralRelics.recipient(context.controller, context.user)
	if unit != null:
		unit.enemy_state.runtime_state.ordered = true
