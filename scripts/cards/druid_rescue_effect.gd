extends CardEffect
class_name DruidRescueEffect

## 林间庇护先点友军再选施法者身边空格。巨兽守护直接选自身的转移落点。
func is_unit_target_allowed(context: Dictionary = {}, target: BattleUnitState = null) -> bool:
	return target != null and target != context.user and target.faction == context.user.faction


func requires_landing_choice(context: Dictionary = {}) -> bool:
	return not context.card._is_inverted_context(context)


func provides_landing_target_cells() -> bool:
	return true


func get_landing_target_cells(context: Dictionary = {}, targets: Array = []) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if targets.size() == 1 and targets[0] is BattleUnitState and is_unit_target_allowed(context, targets[0]):
		for cell in BattleHexGrid.neighbors(context.user.cell):
			if targets[0].cell != cell and context.controller.targeting.is_unit_cell_clear(targets[0], cell, false):
				result.append(cell)
	return result


func provides_area_target_cells() -> bool:
	return true


func get_area_target_cells(context: Dictionary = {}) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for cell in context.controller.map_data.get_cells_in_range(context.user.cell, 4):
		if cell != context.user.cell and context.controller.targeting.is_unit_cell_clear(context.user, cell, false):
			result.append(cell)
	return result


func are_targets_valid(context: Dictionary = {}, targets: Array = [], _log := true) -> bool:
	if not requires_landing_choice(context):
		return targets.size() == 1 and get_area_target_cells(context).has(targets[0])
	var cells := get_landing_target_cells(context, targets)
	return not cells.is_empty() and (not context.has("landing_cell") or cells.has(context.landing_cell))


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	if requires_landing_choice(context):
		if c.apply_transfer_to_cell(targets[0], context.landing_cell, "林间庇护", false):
			targets[0].gain_armor(5, context)
	elif c.apply_transfer_to_cell(u, targets[0], "巨兽守护"):
		u.gain_armor(11, context)
		GuardStatus.temporary_layer(u)
