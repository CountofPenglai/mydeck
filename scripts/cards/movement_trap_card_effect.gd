extends CardEffect
class_name MovementTrapCardEffect

## 布设只需要选择中心格，攻击区域同时用于悬停预览。
@export var kind: BattleObjectDefinition.Kind = BattleObjectDefinition.Kind.SNARE_TRAP


func can_play(context: Dictionary = {}) -> bool:
	var user := context.get("user") as BattleUnitState
	return user != null and user.is_ranger()


func provides_area_target_cells() -> bool:
	return true


func get_area_target_cells(context: Dictionary = {}) -> Array[Vector2i]:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	var result: Array[Vector2i] = []
	for cell in c.map_data.get_cells_in_range(u.cell, BattleTrapController.placement_range(kind)):
		if c.trap_controller.can_place_trap(u, cell):
			result.append(cell)
	return result


func preview_affected_cells(context: Dictionary, cell: Vector2i) -> Array[Vector2i]:
	return context.controller.map_data.get_cells_in_range(cell, 1)


func are_targets_valid(context: Dictionary = {}, targets: Array = [], _write_log := true) -> bool:
	return targets.size() == 1 and targets[0] is Vector2i and get_area_target_cells(context).has(targets[0])


func play(context: Dictionary = {}, targets: Array = []) -> void:
	context.controller.trap_controller.place_movement_trap(context.user, targets[0], kind)
