extends CardEffect
class_name FishChampionCleaveEffect

## 正面三格由同一六向宽线计算，实际逐人打击仍标为范围攻击。
static func victims(c: BattleController, u: BattleUnitState, origin: Vector2i, cell: Vector2i) -> Array[BattleUnitState]:
	var facing := BattleHexGrid.direction_index(origin, cell)
	return BattleHexLines.opponents(c, u, BattleHexLines.cells(c.map_data, origin, facing, 1, 3))


func provides_area_target_cells() -> bool:
	return true


func get_area_target_cells(context: Dictionary = {}) -> Array[Vector2i]:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	var origin: Vector2i = context.get("targeting_origin", u.cell)
	var result: Array[Vector2i] = []
	for cell in BattleHexGrid.neighbors(origin):
		if c.map_data.is_valid_cell(cell) and not victims(c, u, origin, cell).is_empty():
			result.append(cell)
	return result


func are_targets_valid(context: Dictionary = {}, targets: Array = [], _write_log: bool = true) -> bool:
	return targets.size() == 1 and targets[0] is Vector2i and get_area_target_cells(context).has(targets[0])


func get_target_declaration(context: Dictionary = {}, targets: Array = []) -> Array[BattleUnitState]:
	return victims(context.controller, context.user, context.user.cell, targets[0])


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.controller as BattleController
	for victim in get_target_declaration(context, targets):
		c.enqueue_effect(c.perform_strike_with_options.bind(context.user, victim, context.card, 0, 1.0, "裂潮横斩", "weapon", {"area_strike": true}), [], 0, "裂潮横斩", context)
