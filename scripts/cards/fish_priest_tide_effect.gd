extends CardEffect
class_name FishPriestTideEffect

## 以公开地格为中心，允许结算时范围内没有角色。
func provides_area_target_cells() -> bool:
	return true


func get_area_target_cells(context: Dictionary = {}) -> Array[Vector2i]:
	var c := context.controller as BattleController
	return c.map_data.get_cells_in_range(context.get("targeting_origin", context.user.cell), context.card.card_range)


func are_targets_valid(context: Dictionary = {}, targets: Array = [], _write_log: bool = true) -> bool:
	return targets.size() == 1 and targets[0] is Vector2i and get_area_target_cells(context).has(targets[0])


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.controller as BattleController
	for cell in c.map_data.get_cells_in_range(targets[0], 1):
		c.enqueue_effect(c.apply_base_surface_element.bind(cell, BattleSurfaceState.Element.WATER), [], 0, context.card.card_name, context)
