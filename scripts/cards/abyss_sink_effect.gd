extends EnemyBasicStrikeEffect
class_name AbyssSinkEffect

## 预警锁定中心格。执行重算到相邻格的实际路径，空场也能击沉甲板。
func provides_area_target_cells() -> bool:
	return true


func get_area_target_cells(context: Dictionary = {}) -> Array[Vector2i]:
	var c := context.controller as BattleController
	var result: Array[Vector2i] = []
	for cell in c.map_data.get_all_cells():
		if AbyssScaleRules.is_deck(c, cell):
			result.append(cell)
	return result


func _path(context: Dictionary, center: Vector2i) -> Array[Vector2i]:
	var c := context.controller as BattleController
	return BattleApproachPath.adjacent(c, context.user, context.user.cell, center, c.map_data.grid_columns * c.map_data.grid_rows)


func are_targets_valid(context: Dictionary = {}, targets: Array = [], _write_log: bool = true) -> bool:
	return targets.size() == 1 and targets[0] is Vector2i and AbyssScaleRules.is_deck(context.controller, targets[0]) and not _path(context, targets[0]).is_empty()


func get_target_declaration(context: Dictionary = {}, targets: Array = []) -> Array[BattleUnitState]:
	if targets.size() != 1:
		return []
	return BattleHexLines.opponents(context.controller, context.user, context.controller.map_data.get_cells_in_range(targets[0], AbyssScaleRules.SINK_RADIUS))


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	var center: Vector2i = targets[0]
	var movement := BattleCardPathMovement.execute(c, u, _path(context, center), "咬碎船体")
	c.consume_ranger_stealth_for_attack(u)
	c.enqueue_effect(func():
		if not movement.reached or not u.is_alive():
			return
		# 先记录冲击范围。中心空置时依然产生冲击并摧毁甲板。
		var victims := get_target_declaration(context, targets)
		for t in victims:
			if t.get_occupied_cells().has(center):
				c.enqueue_effect(c.perform_strike_with_options.bind(u, t, context.card, 0, 1.0, "咬碎船体", "weapon", {"area_strike": true}), [], 0, "船体撞击", context)
		for t in victims:
			c.enqueue_effect(_stun, [c, u, t], 0, "船体震荡", context)
		c.enqueue_effect(c.surface_state.set_terrain.bind(center, BattleSurfaceState.Terrain.ABYSS), [], 0, "甲板沉没", context), [], 0, "咬碎船体", context)


func _stun(c: BattleController, u: BattleUnitState, t: BattleUnitState) -> void:
	if t.is_alive() and not c.should_cancel_hostile_effect(u, t, "船体震荡"):
		var stun := StunStatus.new()
		stun.stacks = 2
		t.add_status(stun)
