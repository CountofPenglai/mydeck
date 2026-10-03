extends RefCounted
class_name BattleCardPathMovement

# 执行已选定的卡牌路径，集中处理逐格地表与中断，返回真实经过的步数。
# 不支付 AP，不决定目标或打击；旧有付费预算接口仍由主控负责校验。
static func execute(controller: BattleController, unit: BattleUnitState, path: Array[Vector2i], label: String) -> Dictionary:
	var result := {"started": false, "reached": false, "steps": 0}
	if controller == null or unit == null or path.is_empty() or path[0] != unit.cell \
			or controller.phase != BattleController.Phase.BATTLE or not unit.is_alive():
		return result
	if path.size() > 1 and not unit.can_start_voluntary_movement():
		return result
	result.started = true
	var start := unit.cell
	for index in range(1, path.size()):
		if not unit.is_alive() or not unit.is_deployed or not unit.can_start_voluntary_movement() \
				or not controller.map_data.is_valid_cell(path[index]) \
				or controller.map_data.get_distance(unit.cell, path[index]) != 1 \
				or ((not unit.is_flying() or index == path.size() - 1) \
					and not controller.targeting.is_unit_cell_clear(unit, path[index], false)):
			break
		# 飞行沿用既有越格能力；仅最终落点必须为空，避免预览可达而执行被中途单位挡住。
		unit.set_hex_cell(path[index], controller.map_data)
		result.steps += 1
		if controller.process_surface_entry(unit, path[index]) or not unit.is_alive():
			break
	result.reached = unit.is_alive() and unit.cell == path.back()
	if result.steps > 0:
		controller._complete_card_movement(unit, start, label, result.steps)
	return result
