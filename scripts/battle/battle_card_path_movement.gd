extends RefCounted
class_name BattleCardPathMovement

## 承诺的是落点而不是旧路线：攻击派生可能改变位置、占格和障碍。
## 重验失败不另选目的地，也不撤销之前已经完成的攻击。
static func move_to_committed_cell(controller: BattleController, unit: BattleUnitState, destination: Vector2i, max_steps: int, label: String) -> Dictionary:
	var path := query_path(controller, unit, unit.cell if unit != null else BattleHexGrid.INVALID_CELL, destination, max_steps)
	if path.is_empty():
		return {"started": false, "reached": false, "steps": 0, "failure_reason": &"no_legal_path"}
	var result := execute(controller, unit, path, label)
	result["failure_reason"] = &"" if result.reached else &"movement_interrupted"
	return result

## 规划与交互共用的只读路径查询，支持假想开场移动后的起点。
static func query_path(controller: BattleController, unit: BattleUnitState, origin: Vector2i, destination: Vector2i, max_steps: int) -> Array[Vector2i]:
	if controller != null and unit != null and controller.planning_queries != null:
		return controller.planning_queries.path(controller, unit, origin, destination, max_steps)
	return _query_path_uncached(controller, unit, origin, destination, max_steps)


static func _query_path_uncached(controller: BattleController, unit: BattleUnitState, origin: Vector2i, destination: Vector2i, max_steps: int) -> Array[Vector2i]:
	if controller == null or unit == null or not BattlePathfinder.can_land(controller, unit, destination):
		return []
	if origin != destination and not unit.can_start_voluntary_movement():
		return []
	var path := BattlePathfinder.find_path(controller.map_data, controller.surface_state, origin, destination,
		func(cell: Vector2i) -> bool: return BattlePathfinder.can_traverse(controller, unit, cell),
		controller.druid_element_rules.is_surface_protected(unit), true, unit.is_flying())
	if not path.is_empty() and path.size() - 1 <= max_steps:
		return path
	return []

# Callers retain payment and completion notifications; physical progression is
# shared so no unit can persist on an airborne-only tile, even on interruption.
static func execute(controller: BattleController, unit: BattleUnitState, path: Array[Vector2i], label: String) -> Dictionary:
	var start := unit.cell if unit != null else BattleHexGrid.INVALID_CELL
	var result := advance_path(controller, unit, path)
	if result.steps > 0:
		controller._complete_card_movement(unit, start, label, result.steps)
	return result


static func is_path_valid(controller: BattleController, unit: BattleUnitState, path: Array[Vector2i]) -> bool:
	if controller == null or unit == null or path.is_empty() or path[0] != unit.cell \
			or not BattlePathfinder.can_land(controller, unit, path.back()):
		return false
	for index in range(1, path.size()):
		if controller.map_data.get_distance(path[index - 1], path[index]) != 1 \
				or not BattlePathfinder.can_traverse(controller, unit, path[index]):
			return false
	return true


static func advance_path(controller: BattleController, unit: BattleUnitState, path: Array[Vector2i]) -> Dictionary:
	var result := {"started": false, "reached": false, "steps": 0}
	if not is_path_valid(controller, unit, path) or controller.phase != BattleController.Phase.BATTLE \
			or not unit.is_alive() or not unit.is_deployed or (path.size() > 1 and not unit.can_start_voluntary_movement()):
		return result
	result.started = true
	var index := 1
	while index < path.size():
		if not unit.is_alive() or not unit.is_deployed or not unit.can_start_voluntary_movement():
			break
		var end := index
		while end < path.size() and not BattlePathfinder.can_land(controller, unit, path[end]):
			end += 1
		if end >= path.size():
			break
		for step in range(index, end + 1):
			if not BattlePathfinder.can_traverse(controller, unit, path[step]):
				result.reached = false
				return result
		# Atomic logical crossing to the next landing. Costs include every edge;
		# intermediate gaps/occupied tiles never trigger standing/surface effects.
		unit.set_hex_cell(path[end], controller.map_data)
		result.steps += end - index + 1
		index = end + 1
		if controller.process_surface_entry(unit, unit.cell) or not unit.is_alive():
			break
	result.reached = unit.is_alive() and unit.cell == path.back()
	return result
