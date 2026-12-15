extends CardEffect
class_name FishGuardCoverEffect

## 只承诺受保护者，开步前重算相邻落点。已相邻时零步举盾。
static func landing(c: BattleController, u: BattleUnitState, ally: BattleUnitState, origin: Vector2i) -> Vector2i:
	if c.map_data.get_distance(origin, ally.cell) == 1:
		return origin
	var best := BattleHexGrid.INVALID_CELL
	var best_cost := INF
	for cell in BattleHexGrid.neighbors(ally.cell):
		var path := BattleCardPathMovement.query_path(c, u, origin, cell, 2)
		if path.is_empty():
			continue
		var cost := float(path.size()) + 3.0 * EnemyOpeningMovementPlanner.landing_damage(c, u, cell)
		if cost < best_cost:
			best_cost = cost
			best = cell
	return best


func is_unit_target_allowed(context: Dictionary = {}, target: BattleUnitState = null) -> bool:
	var u := context.user as BattleUnitState
	return target != null and target != u and target.is_deployed and u.faction == target.faction


func are_targets_valid(context: Dictionary = {}, targets: Array = [], _write_log: bool = true) -> bool:
	var u := context.user as BattleUnitState
	return targets.size() == 1 and targets[0] is BattleUnitState and landing(context.controller, u, targets[0], context.get("targeting_origin", u.cell)) != BattleHexGrid.INVALID_CELL


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	var ally := targets[0] as BattleUnitState
	var destination := landing(c, u, ally, u.cell)
	if destination == BattleHexGrid.INVALID_CELL:
		return
	if destination != u.cell:
		BattleCardPathMovement.move_to_committed_cell(c, u, destination, 2, "并肩举盾")
	c.enqueue_effect(func():
		if u.is_alive() and ally.is_alive() and u.cell_distance_to(ally) == 1:
			u.gain_armor(5, context), [], 0, "举盾", context)
