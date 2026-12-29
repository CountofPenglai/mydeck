extends CardEffect
class_name CallWindEffect

## 第二次点击确定三角形的边，另一格总是取下一个六边方向。
func requires_preplay_cell(context: Dictionary = {}) -> bool:
	return not context.has("selected_cell")


func provides_area_target_cells() -> bool:
	return true


func _third(anchor: Vector2i, edge: Vector2i) -> Vector2i:
	var direction := BattleHexGrid.direction_index(anchor, edge)
	return BattleHexGrid.axial_to_offset(BattleHexGrid.offset_to_axial(anchor) + BattleHexGrid.AXIAL_DIRECTIONS[(direction + 1) % 6])


func _edges(map: BattleMapData, anchor: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for edge in BattleHexGrid.neighbors(anchor):
		if map.is_valid_cell(edge) and map.is_valid_cell(_third(anchor, edge)):
			result.append(edge)
	return result


func get_area_target_cells(context: Dictionary = {}) -> Array[Vector2i]:
	var map: BattleMapData = context.controller.map_data
	var u: BattleUnitState = context.user
	if context.has("selected_cell"):
		return _edges(map, context.selected_cell)
	var result: Array[Vector2i] = []
	for cell in map.get_cells_in_range(u.cell, context.card.card_range):
		if not _edges(map, cell).is_empty():
			result.append(cell)
	return result


func are_targets_valid(context: Dictionary = {}, targets: Array = [], _log := true) -> bool:
	if targets.size() != 1 or not context.has("selected_cell"):
		return false
	var map: BattleMapData = context.controller.map_data
	var anchor: Vector2i = context.selected_cell
	return map.is_valid_cell(anchor) and BattleHexGrid.distance(context.user.cell, anchor) <= context.card.card_range \
		and _edges(map, anchor).has(targets[0])


func preview_affected_cells(context: Dictionary, cell: Vector2i) -> Array[Vector2i]:
	if not context.has("selected_cell"):
		return [cell]
	return [context.selected_cell, cell, _third(context.selected_cell, cell)]


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c: BattleController = context.controller
	var u: BattleUnitState = context.user
	for cell in preview_affected_cells(context, targets[0]):
		c.apply_base_surface_element(cell, BattleSurfaceState.Element.AIR, {"source": u, "source_card": context.card, "source_cell": u.cell})
	u.draw_cards(1, c.rng, context)
