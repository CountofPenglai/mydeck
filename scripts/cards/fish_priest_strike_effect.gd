extends CardEffect
class_name FishPriestStrikeEffect

## 全部水格与岸上目标在施法开始时冻结，之后的牵引不能二次命中。
static func victims(c: BattleController, u: BattleUnitState, origin: Vector2i) -> Dictionary:
	var water: Array[Vector2i] = []
	for cell in c.map_data.get_cells_in_range(origin, 4):
		if BattleCombatConditions.on_water(c, cell):
			water.append(cell)
	var result := {}
	for t in c.get_opposing_units(u):
		if not t.is_deployed or not t.is_alive():
			continue
		if water.has(t.cell):
			result[t] = t.cell
			continue
		if BattleCombatConditions.on_water(c, t.cell):
			continue
		for cell in BattleHexGrid.neighbors(t.cell):
			if water.has(cell):
				result[t] = cell
				# 多个水格相邻时优先选择能真正牵引入水的位置。
				if BattlePathfinder.can_land(c, t, cell) and not BattleElevation.blocks_push(c, t.cell, cell):
					break
	return result


func play(context: Dictionary = {}, _targets: Array = []) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	var snapshot := victims(c, u, u.cell)
	var targets: Array[BattleUnitState] = []
	targets.assign(snapshot.keys())
	LakeWaveEffect.damage(context, targets, 5)
	for t in targets:
		c.enqueue_effect(_drown, [c, u, t, snapshot[t], snapshot[t] == t.cell], 0, "溺水咒", context)


func _drown(c: BattleController, u: BattleUnitState, t: BattleUnitState, cell: Vector2i, rooted: bool) -> void:
	if not t.is_alive() or c.is_hostile_action_cancelled(u, t):
		return
	if rooted:
		RangerRootedStatus.apply(c, t)
	else:
		c.force_move_toward(t, cell, 1, u)
