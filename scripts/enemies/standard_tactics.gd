extends RefCounted
class_name StandardTactics

## 进身能穿过友军，终点仍须为空；所有可行性查询与执行共用同一条路径规则。
static func approach(c: BattleController, u: BattleUnitState, origin: Vector2i, target: BattleUnitState) -> Array[Vector2i]:
	if BattleHexGrid.distance(origin, target.cell) == 1:
		return [origin]
	var best: Array[Vector2i] = []
	var clear := func(cell: Vector2i) -> bool:
		var occupant := c.get_unit_at_cell(cell)
		return (occupant != null and occupant.faction == u.faction) or BattlePathfinder.can_traverse(c, u, cell)
	for cell in BattleHexGrid.neighbors(target.cell):
		if BattleHexGrid.distance(origin, cell) > 3 or not BattlePathfinder.can_land(c, u, cell):
			continue
		var path := BattlePathfinder.find_path(c.map_data, c.surface_state, origin, cell, clear,
			c.druid_element_rules.is_surface_protected(u), false, u.is_flying(), u.is_aquatic(), u)
		if not path.is_empty() and c._get_path_movement_cost(u, path) <= 3 and (best.is_empty() or path.size() < best.size()):
			best = path
	return best


## 任意方向的直刺沿用冲锋的宽度与接触几何，不带位移、借机截停或冰面延长。
static func thrust(c: BattleController, u: BattleUnitState, target: BattleUnitState) -> Array[BattleUnitState]:
	var cells: Array[Vector2i] = []
	for step in BattleHexCharge.sweep_steps(u.cell, target.cell, 4, 1.0):
		for cell in step.contacts:
			if BattleHexCharge.fixed_obstacle(c, cell, c.get_battle_object_at_cell(cell)):
				return BattleHexLines.opponents(c, u, cells)
			cells.append(cell)
	return BattleHexLines.opponents(c, u, cells)


static func mark(c: BattleController, u: BattleUnitState, t: BattleUnitState, slow: int) -> void:
	if not t.is_alive() or c.is_hostile_action_cancelled(u, t):
		return
	t.add_status(SlowStatus.new(slow))
	t.standard_mark_turn = c.active_turn_serial
	u.enemy_state.runtime_state.get_or_add("marked", []).append(t.unit_id)
	u.enemy_state.runtime_state.mark_turn = c.active_turn_serial


static func shout(c: BattleController, u: BattleUnitState, weak: bool) -> void:
	var radius := 2 if weak else 3
	for t in c.units:
		if not t.is_alive() or not t.is_deployed or u.cell_distance_to(t) > radius:
			continue
		if t.faction != u.faction and c.should_cancel_hostile_effect(u, t, "执旗呐喊"):
			continue
		var status := t.get_status("standard_shout") as StandardShoutStatus
		if status == null:
			status = StandardShoutStatus.new()
			t.add_status(status)
		status.stacks = 1 if weak else 3
		status.signum = 1 if t.faction == u.faction else -1
		status.end_turn = t.turn_serial + 1
