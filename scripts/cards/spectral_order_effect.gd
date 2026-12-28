extends CardEffect
class_name SpectralOrderEffect

## 前一步命令结算完，下一步再看另一件遗兵的存活和本体剩余 AP。
func can_pay_play_cost(context: Dictionary = {}) -> bool:
	if context.get("planning_move", false):
		return true
	var u := context.get("user") as BattleUnitState
	return u != null and SpectralRelics.recipient(context.controller, u) != null


func play(context: Dictionary = {}, _targets: Array = []) -> void:
	var recipients := SpectralRelics.recipients(context.controller, context.user)
	if not recipients.is_empty():
		EnemyActionCue.show(context.controller, context.user, CardIds.ENEMY_SPECTRAL_ORDER, recipients[0].cell, EnemyActionCue.positions(recipients))
	for unit in recipients:
		unit.enemy_state.runtime_state.ordered = true
