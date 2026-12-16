extends CardEffect
class_name SkyStrikeEffect


func provides_area_target_cells() -> bool:
	return true


func requires_weapon_choice(_context: Dictionary = {}) -> bool:
	return true


func get_area_target_cells(context: Dictionary = {}) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var c := context.get("controller") as BattleController
	var u := context.get("user") as BattleUnitState
	if c == null or u == null or not u.can_start_voluntary_movement():
		return cells
	for cell in c.map_data.get_all_cells():
		if cell != u.cell and BattleHexGrid.distance(u.cell, cell) <= 4 and c.targeting.is_unit_cell_clear(u, cell, false):
			cells.append(cell)
	return cells


func are_targets_valid(context: Dictionary = {}, targets: Array = [], _log := true) -> bool:
	return targets.size() == 1 and targets[0] is Vector2i and get_area_target_cells(context).has(targets[0])


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c: BattleController = context.controller
	if are_targets_valid(context, targets) and c.apply_transfer_to_cell(context.user, targets[0], "掠空袭击"):
		# 等落点陷阱及其派生效果结算完毕，再按实际位置提供可放弃的目标选择。
		c.resolution_runner.enqueue_after_current_effect_queue(_offer.bind(context), [], "掠空袭击：选择目标")


func _offer(context: Dictionary) -> void:
	var c: BattleController = context.controller
	var u: BattleUnitState = context.user
	if not u.is_alive() or not u.is_deployed:
		return
	c.resolution_runner.request_unit_target_choice(u, context.card, "掠空袭击：选择1名敌人或结束",
		_strike.bind(context), c.get_opposing_units(u), _valid.bind(context))


func _valid(target: BattleUnitState, context: Dictionary) -> bool:
	return target != null and context.controller.can_basic_attack_target(context.user, target, context.user.cell, context.get("equipment_slot", ""))


func _strike(target: BattleUnitState, context: Dictionary) -> void:
	if _valid(target, context):
		context.controller.perform_unit_strike_with_after_effects(context.user, target, context.card, "掠空袭击", context.get("equipment_slot", ""), Callable())
