extends CardEffect
class_name FishPriestTideEffect

## 以公开地格为中心，允许结算时范围内没有角色。
func provides_area_target_cells() -> bool:
	return true


func get_area_target_cells(context: Dictionary = {}) -> Array[Vector2i]:
	var c := context.controller as BattleController
	var cells: Array[Vector2i] = []
	for cell in c.map_data.get_all_cells():
		if _can_aim(context, cell):
			cells.append(cell)
	return cells


func _can_aim(context: Dictionary, cell: Vector2i) -> bool:
	var origin: Vector2i = context.get("targeting_origin", context.user.cell)
	return AttackComponentRules.can_aim(context.controller, context.user, origin, cell, context.card.card_range, context.card.attack_mode)


func are_targets_valid(context: Dictionary = {}, targets: Array = [], _write_log: bool = true) -> bool:
	return targets.size() == 1 and targets[0] is Vector2i and _can_aim(context, targets[0])


static func flood(context: Dictionary, cells: Array[Vector2i]) -> void:
	var c := context.controller as BattleController
	for cell in cells:
		c.enqueue_effect(c.apply_base_surface_element, [cell, BattleSurfaceState.Element.WATER, {"source": context.user}], 0, "施水", context, 0.0)


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	var area := c.map_data.get_cells_in_range(targets[0], 2)
	flood(context, area)
	c.enqueue_effect(func():
		for t in c.units:
			if t.is_deployed and t.is_alive() and t.faction == u.faction and area.has(t.cell):
				c.heal_unit(u, t, 5, "唤雨祷歌"), [], 0, "唤雨祷歌", context)
