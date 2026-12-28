extends CardEffect
class_name FishGuardCoverEffect

## 驰援使用护卫的共用落点，主动转移不占用代受记录。
func is_unit_target_allowed(context: Dictionary = {}, target: BattleUnitState = null) -> bool:
	var u := context.user as BattleUnitState
	return target != null and target != u and target.is_deployed and u.faction == target.faction and u.cell_distance_to(target) > 1


func are_targets_valid(context: Dictionary = {}, targets: Array = [], _write_log: bool = true) -> bool:
	return targets.size() == 1 and targets[0] is BattleUnitState and GuardStatus.rescue_cell(context.controller, context.user, targets[0]) != BattleHexGrid.INVALID_CELL


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	var primary := EnemyTargetSelectionService.select(c, u, c.get_opposing_units(u)) as BattleUnitState
	var cell := GuardStatus.rescue_cell(c, u, targets[0], primary)
	if cell != BattleHexGrid.INVALID_CELL and c.apply_transfer_to_cell(u, cell, "潜流驰援"):
		c.enqueue_effect(_strike, [c, u, context.card], 0, "驰援打击", context)


func _strike(c: BattleController, u: BattleUnitState, card: CardData) -> void:
	if not u.is_alive():
		return
	var options := c.get_opposing_units(u).filter(func(t): return t.is_deployed and c.can_basic_attack_target(u, t, u.cell))
	var target := EnemyTargetSelectionService.select(c, u, options) as BattleUnitState
	if target != null:
		c.perform_strike(u, target, card, "驰援打击")
