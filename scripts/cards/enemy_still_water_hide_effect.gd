extends CardEffect
class_name EnemyStillWaterHideEffect

## 进入水格依实际路径；路线失效只取消移动，存活者仍取得防御。
func provides_area_target_cells() -> bool:
	return true

func get_area_target_cells(context: Dictionary = {}) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var c := context.get("controller") as BattleController
	var u := context.get("user") as BattleUnitState
	if c == null or u == null:
		return result
	var origin: Vector2i = context.get("targeting_origin", u.cell)
	for cell in c.map_data.get_cells_in_range(origin, 4):
		if c.surface_state.get_readable_elements(cell).has(BattleSurfaceState.Element.WATER) and not BattleCardPathMovement.query_path(c, u, origin, cell, 4).is_empty():
			result.append(cell)
	return result

func are_targets_valid(context: Dictionary = {}, targets: Array = [], _write_log: bool = true) -> bool:
	return targets.size() == 1 and targets[0] is Vector2i and get_area_target_cells(context).has(targets[0])

func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.get("controller") as BattleController
	var u := context.get("user") as BattleUnitState
	if c == null or u == null or targets.size() != 1 or not targets[0] is Vector2i:
		return
	BattleCardPathMovement.move_to_committed_cell(c, u, targets[0], 4, "静水潜伏")
	c.enqueue_effect(func():
		if u.is_alive(): u.gain_armor(3, context), [], 0, "静水潜伏防御", context)
