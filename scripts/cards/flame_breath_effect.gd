extends CardEffect
class_name FlameBreathEffect


func provides_area_target_cells() -> bool:
	return true


func get_area_target_cells(context: Dictionary = {}) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var c := context.get("controller") as BattleController
	var u := context.get("user") as BattleUnitState
	if c != null and u != null:
		for direction in 6:
			cells.append_array(BattleHexLines.fan(c.map_data, u.cell, direction, 4))
	return cells


func preview_affected_cells(context: Dictionary, cell: Vector2i) -> Array[Vector2i]:
	var u: BattleUnitState = context.user
	return BattleHexLines.fan(context.controller.map_data, u.cell, BattleHexGrid.direction_index(u.cell, cell), 4)


func are_targets_valid(context: Dictionary = {}, targets: Array = [], _log := true) -> bool:
	return targets.size() == 1 and targets[0] is Vector2i and get_area_target_cells(context).has(targets[0])


func play(context: Dictionary = {}, targets: Array = []) -> void:
	if not are_targets_valid(context, targets):
		return
	var c: BattleController = context.controller
	var u: BattleUnitState = context.user
	var area := preview_affected_cells(context, targets[0])
	# 多格单位只受一次直接伤害。地表变化在整批伤害之后逐格触发。
	for target in c.units:
		if target == null or not target.is_deployed or not target.is_alive():
			continue
		for cell in target.get_occupied_cells():
			if area.has(cell):
				c.apply_damage(u, target, 12, "烈焰吐息", {"fixed_damage": true, "area": true})
				break
	for cell in area:
		c.apply_surface_element(cell, BattleSurfaceState.Element.FIRE)
