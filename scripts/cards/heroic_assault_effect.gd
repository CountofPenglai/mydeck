extends ChargeCardEffect
class_name HeroicAssaultEffect

const SWEEP_BONUS := 4

## 鱼人冠军与玩家共用冲锋路径和侧向撞开。玩家的两段共用出牌行动，落地后按实际位置回旋。
func has_finisher(_context: Dictionary = {}) -> bool:
	return true


func modify_effective_range(_user, _slot: String, _current: int) -> int:
	return 5


func preview_charge(context: Dictionary, cell: Vector2i) -> Dictionary:
	var u := context.user as BattleUnitState
	var origin: Vector2i = context.get("targeting_origin", u.cell)
	var line := BattleHexCharge.trace(context.controller, u, BattleHexGrid.direction_index(origin, cell), 5, origin,
		{"bonus": 2, "push": 1, "push_enemies_only": true, "piercing": true, "card": context.card})
	if context.get("finisher_active", false) or WarriorStanceService.has_stance(u):
		line.sweep_bonus = SWEEP_BONUS
		line.sweep = context.controller.map_data.get_cells_in_range(line.path.back(), 2)
	return line


func preview_affected_cells(context: Dictionary, cell: Vector2i) -> Array[Vector2i]:
	var line := preview_charge(context, cell)
	var result: Array[Vector2i] = line.cells.duplicate()
	for point in line.get("sweep", []):
		if not result.has(point):
			result.append(point)
	return result


func play(context: Dictionary = {}, targets: Array = []) -> void:
	if not are_targets_valid(context, targets, false):
		return
	var after := _sweep.bind(context) if context.get("finisher_active", false) else Callable()
	BattleHexCharge.resolve(context, preview_charge(context, targets[0]), after)


func _sweep(_cells: Array, _reef: bool, context: Dictionary) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	var targets := BattleHexLines.opponents(c, u, c.map_data.get_cells_in_range(u.cell, 2))
	BattleHexCharge.area_strike(context, targets, SWEEP_BONUS, "英雄突击·回旋")
