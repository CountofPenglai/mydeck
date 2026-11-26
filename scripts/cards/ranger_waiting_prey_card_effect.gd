extends CardEffect
class_name RangerWaitingPreyCardEffect

func requires_preplay_cell(context: Dictionary = {}) -> bool:
	return not context.has("selected_cell")

func can_play(context: Dictionary = {}) -> bool:
	var user := context.get("user") as BattleUnitState
	return user != null and user.is_ranger()

func provides_area_target_cells() -> bool:
	return true

func get_area_target_cells(context: Dictionary = {}) -> Array[Vector2i]:
	var c := context.get("controller") as BattleController
	var user := context.get("user") as BattleUnitState
	var result: Array[Vector2i] = []
	if c == null or user == null:
		return result
	var first: Vector2i = context.get("selected_cell", BattleHexGrid.INVALID_CELL)
	for cell in c.map_data.get_all_cells():
		if not c.trap_controller.can_place_trap(user, cell):
			continue
		if first == BattleHexGrid.INVALID_CELL:
			if c.map_data.get_distance(user.cell, cell) <= 3:
				result.append(cell)
		elif cell != first and c.map_data.get_distance(first, cell) <= 2:
			result.append(cell)
	return result

func are_targets_valid(context: Dictionary = {}, targets: Array = [], _write_log: bool = true) -> bool:
	var c := context.get("controller") as BattleController
	var user := context.get("user") as BattleUnitState
	var first: Vector2i = context.get("selected_cell", BattleHexGrid.INVALID_CELL)
	return c != null and user != null and c.trap_controller.can_place_trap(user, first) \
		and c.map_data.get_distance(user.cell, first) <= 3 and targets.size() == 1 \
		and targets[0] is Vector2i and get_area_target_cells(context).has(targets[0])

func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.get("controller") as BattleController
	var user := context.get("user") as BattleUnitState
	if are_targets_valid(context, targets):
		c.trap_controller.place_movement_trap(user, context.selected_cell, targets[0], BattleObjectDefinition.Kind.TRIPWIRE_TRAP)
