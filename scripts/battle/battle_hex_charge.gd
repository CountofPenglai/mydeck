extends RefCounted
class_name BattleHexCharge

## 六向冲锋共用的只读轨迹。攻击线可以比可停留路径长，边缘被占的末格仍会受击。
static func trace(c: BattleController, u: BattleUnitState, direction: int, length: int, origin := BattleHexGrid.INVALID_CELL) -> Dictionary:
	if origin == BattleHexGrid.INVALID_CELL:
		origin = u.cell
	var cells: Array[Vector2i] = []
	var path: Array[Vector2i] = [origin]
	var reef := false
	var axial := BattleHexGrid.offset_to_axial(origin)
	for step in length:
		if not u.permits_steps(step + 1):
			break
		axial += BattleHexGrid.AXIAL_DIRECTIONS[direction]
		var cell := BattleHexGrid.axial_to_offset(axial)
		if not c.map_data.is_valid_cell(cell):
			reef = c.map_data.get_cell_kind(cell) == BattleMapData.CellKind.SOLID
			break
		if not BattlePathfinder.can_traverse(c, u, cell) and c.get_unit_at_cell(cell) == null:
			break
		cells.append(cell)
		path.append(cell)
	while path.size() > 1 and not BattlePathfinder.can_land(c, u, path.back()):
		path.pop_back()
	return {"cells": cells, "path": path, "reef": reef}


static func towards(c: BattleController, u: BattleUnitState, target: BattleUnitState, length: int, origin := BattleHexGrid.INVALID_CELL) -> Dictionary:
	if origin == BattleHexGrid.INVALID_CELL:
		origin = u.cell
	return trace(c, u, BattleHexGrid.direction_index(origin, target.cell), length, origin)


## 只让已走过的格子产生攻击。若被陷阱截停，后方的礁石和受击者均不生效。
static func execute(c: BattleController, u: BattleUnitState, line: Dictionary, label: String, on_finish: Callable) -> void:
	var movement := BattleCardPathMovement.execute(c, u, line.path, label, true)
	c.enqueue_effect(func():
		if not u.is_alive() or not movement.started:
			return
		# 最后一个可落脚格也可能触发截停。抵达该格不代表能继续穿过被占的尾段。
		var completed := bool(movement.reached) and not bool(movement.get("stopped", false))
		var traversed: Array[Vector2i] = line.cells if completed else line.cells.slice(0, movement.steps)
		on_finish.call(traversed, completed and line.reef), [], 0, label + "命中")
