extends CardEffect
class_name RangerHuntingGroundLockdownCardEffect

func can_play(context: Dictionary = {}) -> bool:
	var user := context.get("user") as BattleUnitState
	return user != null and user.is_ranger()

func provides_area_target_cells() -> bool:
	return true

func get_area_target_cells(context: Dictionary = {}) -> Array[Vector2i]:
	var c := context.get("controller") as BattleController
	var user := context.get("user") as BattleUnitState
	var result: Array[Vector2i] = []
	if c != null and user != null:
		for cell in c.map_data.get_all_cells():
			if c.trap_controller.can_place_trap(user, cell) and c.map_data.get_distance(user.cell, cell) <= 3:
				result.append(cell)
	return result

func are_targets_valid(context: Dictionary = {}, targets: Array = [], _write_log: bool = true) -> bool:
	return targets.size() == 1 and targets[0] is Vector2i and get_area_target_cells(context).has(targets[0])

func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.get("controller") as BattleController
	var user := context.get("user") as BattleUnitState
	if are_targets_valid(context, targets):
		c.trap_controller.place_movement_trap(user, targets[0], BattleHexGrid.INVALID_CELL, BattleObjectDefinition.Kind.SHOCK_TRAP)
