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
	if context.card.card_id == CardIds.ENEMY_ABYSS_MAW:
		return targets.size() == 1 and targets[0] == context.user
	return targets.size() == 1 and targets[0] is Vector2i and AbyssScaleRules.is_deck(context.controller, targets[0]) and not _path(context, targets[0]).is_empty()


func get_target_declaration(context: Dictionary = {}, targets: Array = []) -> Array[BattleUnitState]:
	if targets.size() != 1 or not targets[0] is Vector2i:
		return []
	return BattleHexLines.opponents(context.controller, context.user, context.controller.map_data.get_cells_in_range(targets[0], AbyssScaleRules.SINK_RADIUS))


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	var center: Vector2i
	if context.card.card_id == CardIds.ENEMY_ABYSS_MAW:
		var t := AbyssScaleRules.maw_target(c, u, u.enemy_state.intent_plan.pending_declaration)
		if t == null:
			return
		center = t.cell
	else:
		center = targets[0]
	var movement := BattleCardPathMovement.execute(c, u, _path(context, center), context.card.card_name)
	c.consume_ranger_stealth_for_attack(u)
	c.enqueue_effect(func():
		if not movement.reached or not u.is_alive():
			return
		# 先记录冲击范围。中心空置时依然产生冲击并摧毁甲板。
		var victims := get_target_declaration(context, [center])
		for t in victims:
			if t.get_occupied_cells().has(center):
				c.enqueue_effect(c.perform_strike_with_options.bind(u, t, context.card, 0, 1.0, context.card.card_name, "weapon", {"area_strike": true}), [], 0, "船体撞击", context)
		for t in victims:
			c.enqueue_effect(_slow, [c, u, t], 0, "船体震荡", context)
		c.enqueue_effect(AbyssScaleRules.sink.bind(c, u, c.map_data.get_cells_in_range(center, 1)), [], 0, "甲板沉没", context), [], 0, context.card.card_name, context)


func _slow(c: BattleController, u: BattleUnitState, t: BattleUnitState) -> void:
	if t.is_alive() and not c.should_cancel_hostile_effect(u, t, "船体震荡"):
		t.add_status(SlowStatus.new(2))
