extends CardEffect
class_name AbyssHideEffect

## 只在远离玩家的深渊落脚，转移不经过沿途地表与绊索。
func provides_area_target_cells() -> bool:
	return true


func _legal(c: BattleController, u: BattleUnitState, cell: Vector2i, radius: int) -> bool:
	if cell == u.cell or c.map_data.get_distance(u.cell, cell) > radius or not BattlePathfinder.can_land(c, u, cell):
		return false
	if c.surface_state.get_terrain(cell) != BattleSurfaceState.Terrain.ABYSS:
		return false
	return BattleHexLines.opponents(c, u, c.map_data.get_cells_in_range(cell, 1)).is_empty()


func get_area_target_cells(context: Dictionary = {}) -> Array[Vector2i]:
	var c := context.controller as BattleController
	var result: Array[Vector2i] = []
	for cell in c.map_data.get_cells_in_range(context.user.cell, context.card.card_range):
		if _legal(c, context.user, cell, context.card.card_range):
			result.append(cell)
	return result


func are_targets_valid(context: Dictionary = {}, targets: Array = [], _write_log: bool = true) -> bool:
	return targets.size() == 1 and targets[0] is Vector2i and _legal(context.controller, context.user, targets[0], context.card.card_range)


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.controller as BattleController
	if c.apply_transfer_to_cell(context.user, targets[0], "潜渊"):
		c.enqueue_effect(c.enter_ranger_stealth.bind(context.user, "潜渊"), [], 0, "潜行", context)
