extends CardEffect
class_name SiegeHammerEffect

## 跳跃只检查实际盾格。借力与小砸击互斥，配合者阵亡也不重新瞄准。
func are_targets_valid(context: Dictionary = {}, targets: Array = [], _write_log: bool = true) -> bool:
	var u := context.user as BattleUnitState
	var c := context.controller as BattleController
	var order := u.enemy_state.intent_plan.order
	if order == null:
		return false
	match context.card.card_id:
		CardIds.ENEMY_SIEGE_CLOSE:
			return targets.size() == 1 and targets[0] is BattleUnitState and u.cell_distance_to(targets[0]) > 1 and not BattleApproachPath.adjacent(c, u, u.cell, targets[0].cell, 2).is_empty()
		CardIds.ENEMY_SIEGE_LEAP, CardIds.ENEMY_SIEGE_FURY:
			return c.map_data.get_distance(u.cell, order.shield) <= 2
		CardIds.ENEMY_SIEGE_RETREAT:
			return not order.route.is_empty() and order.route[0] == u.cell
	return true


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	var o := u.enemy_state.intent_plan.order
	match context.card.card_id:
		CardIds.ENEMY_SIEGE_CLOSE:
			BattleCardPathMovement.execute(c, u, BattleApproachPath.adjacent(c, u, u.cell, targets[0].cell, 2), "短距进身")
		CardIds.ENEMY_SIEGE_RETREAT:
			BattleShoulderAside.follow(c, u, o.route, o.gather, 2)
		CardIds.ENEMY_SIEGE_CIRCLE:
			_smash(context, c.map_data.get_cells_in_range(u.cell, 1), 6, 6)
		_:
			var occupant := c.get_unit_at_cell(o.shield)
			var boosted: bool = occupant != null and occupant.faction == u.faction and occupant.enemy_state != null and occupant.enemy_state.runtime_state.get("braced", -1) == c.battle_round
			var wide: bool = context.card.card_id == CardIds.ENEMY_SIEGE_FURY or boosted
			var land := o.landing if wide else o.shield
			if not BattlePathfinder.can_land(c, u, land):
				land = _fallback(c, u, land)
			if land != u.cell:
				c.apply_transfer_to_cell(u, land, "重锤跃击")
			var cells: Array[Vector2i] = []
			if wide:
				cells.assign(o.smash)
			else:
				cells.append(o.shield if occupant != null and occupant.faction != u.faction else o.small_hit)
			c.enqueue_effect(func():
				if u.is_alive():
					_smash(context, cells, 12 if wide else 4, 6), [], 0, "重锤落地")


func _fallback(c: BattleController, u: BattleUnitState, goal: Vector2i) -> Vector2i:
	var line := c.map_data.get_line(u.cell, goal)
	line.reverse()
	if line.size() > 1 and BattlePathfinder.can_land(c, u, line[1]):
		return line[1]
	for cell in BattleHexGrid.neighbors(goal):
		if BattlePathfinder.can_land(c, u, cell):
			return cell
	for cell in line:
		if BattlePathfinder.can_land(c, u, cell):
			return cell
	return u.cell


func _smash(context: Dictionary, area: Array[Vector2i], main: int, side: int) -> void:
	var u := context.user as BattleUnitState
	var c := context.controller as BattleController
	c.resolution_runner.begin_attack_scope()
	for t in BattleHexLines.opponents(c, u, area):
		c.apply_damage(u, t, main if t.cell == area[0] else side, context.card.card_name, {"attack": true, "source_card": context.card})
	c.resolution_runner.end_attack_scope()
