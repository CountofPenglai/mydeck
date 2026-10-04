extends RefCounted
class_name BattleCardPathMovement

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
