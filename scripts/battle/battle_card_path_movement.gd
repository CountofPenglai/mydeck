extends RefCounted
class_name BattleCardPathMovement

## 承诺的是落点而不是旧路线：攻击派生可能改变位置、占格和障碍。
## 重验失败不另选目的地，也不撤销之前已经完成的攻击。
static func move_to_committed_cell(controller: BattleController, unit: BattleUnitState, destination: Vector2i, max_steps: int, label: String) -> Dictionary:
	var path := query_path(controller, unit, unit.cell if unit != null else BattleHexGrid.INVALID_CELL, destination, max_steps)
	if path.is_empty():
		return {"started": false, "reached": false, "steps": 0, "failure_reason": &"no_legal_path"}
	var result := execute(controller, unit, path, label)
	var finish := func(): result["failure_reason"] = &"" if result.reached else &"movement_interrupted"
	if controller.resolution_runner.action_active:
		controller.enqueue_effect(finish, [], 0, "移动完成原因", null, 0.0)
	else:
		finish.call()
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
		controller.druid_element_rules.is_surface_protected(unit), false, unit.is_flying(), unit.is_aquatic(), unit)
	if not path.is_empty() and controller._get_path_movement_cost(unit, path) <= max_steps:
		return path
	return []

# Callers retain payment and completion notifications; physical progression is
# shared so no unit can persist on an airborne-only tile, even on interruption.
static func execute(controller: BattleController, unit: BattleUnitState, path: Array[Vector2i], label: String, pass_units := false) -> Dictionary:
	var result := {"started": false, "reached": false, "steps": 0, "visited": [unit.cell]}
	var run := func():
		var start := unit.cell
		_queue_path(controller, unit, path, result, pass_units)
		controller.enqueue_effect(func():
			if result.steps > 0:
				controller._complete_card_movement(unit, start, label, result.steps), [], 0, label + "完成", null, 0.0)
	if controller.resolution_runner.action_active:
		run.call()
	else:
		controller.push_action_frame(BattleActionFrame.create(run, [], 0, label))
	return result


static func is_path_valid(controller: BattleController, unit: BattleUnitState, path: Array[Vector2i], pass_units := false) -> bool:
	if controller == null or unit == null or path.is_empty() or path[0] != unit.cell or not unit.permits_steps(BattlePathfinder.paid_steps(unit, path)) \
			or not BattlePathfinder.can_land(controller, unit, path.back()):
		return false
	var free := BattlePathfinder.free_steps(unit, path)
	for index in range(1, path.size()):
		if free.has(index):
			continue
		if controller.map_data.get_distance(path[index - 1], path[index]) != 1 \
				or not _can_cross(controller, unit, path[index], pass_units):
			return false
	return true


## 返回共享结果；行动内调用者须在下一正文步骤读取最终steps/reached。
## 每个落脚点是独立步骤，完成其地表触发／死亡检查后才继续前进。
static func advance_walk(controller: BattleController, unit: BattleUnitState, path: Array[Vector2i]) -> Dictionary:
	var bonus := unit.get_next_move_distance_bonus({"controller": controller, "config": controller.config})
	var result := {"started": false, "reached": false, "steps": 0, "walk_bonus": bonus}
	_queue_path(controller, unit, path, result)
	return result


static func _queue_path(c: BattleController, unit: BattleUnitState, path: Array[Vector2i], result: Dictionary, pass_units := false) -> void:
	if not is_path_valid(c, unit, path, pass_units) or c.phase != BattleController.Phase.BATTLE \
			or not unit.is_alive() or not unit.is_deployed or (path.size() > 1 and not unit.can_start_voluntary_movement()):
		return
	result.started = true
	var state := {"index": 1, "stopped": false, "pass_units": pass_units, "slides": 0, "free": BattlePathfinder.free_steps(unit, path)}
	for _index in range(1, path.size()):
		c.enqueue_effect(Callable(BattleCardPathMovement, "_advance_one_landing"), [c, unit, path, state, result], 0, "移动落脚", null, 0.0)
	c.enqueue_effect(func(): result.reached = unit.is_alive() and unit.is_deployed and unit.cell == path.back(), [], 0, "移动结果", null, 0.0)

static func _advance_one_landing(c: BattleController, unit: BattleUnitState, path: Array[Vector2i], state: Dictionary, result: Dictionary) -> void:
	var index := int(state.index)
	if state.stopped or index >= path.size():
		return
	if not unit.is_alive() or not unit.is_deployed or not unit.can_start_voluntary_movement() or unit.cell != path[index - 1]:
		state.stopped = true
		return
	var end := index
	while end < path.size() and not BattlePathfinder.can_land(c, unit, path[end]):
		end += 1
	if end >= path.size():
		state.stopped = true
		return
	for step in range(index, end + 1):
		if not _can_cross(c, unit, path[step], state.pass_units):
			state.stopped = true
			return
	# 收费和落点结算分离。中断只拦截本步和后续路径，不退还整次行动的费用。
	var resume := Callable(BattleCardPathMovement, "_advance_one_landing").bind(c, unit, path, state, result)
	if OpportunityStatus.interrupt(c, unit, path[end], state, resume):
		return
	# 只有普通移动携带这份预算。借机攻击截停时尚未迈步，不扣费。
	# 飞越经过的格子一起收费，落脚前重读地形。优先使用仅本次有效的装备加值。
	if result.has("walk_bonus"):
		var cost := c._get_path_movement_cost(unit, path.slice(index - 1, end + 1))
		var bonus := mini(cost, int(result.walk_bonus))
		if cost - bonus > unit.remaining_movement(c.config):
			state.stopped = true
			return
		result.walk_bonus -= bonus
		unit.movement_spent += cost - bonus
	# 飞越不能落脚的格子是一次原子跨越，不在空隙／被占格触发站立地表。
	var previous := unit.cell
	unit.set_hex_cell(path[end], c.map_data)
	if result.has("visited"):
		result.visited.append(unit.cell)
	c.step_presented.emit(unit, previous, false)
	reveal_adjacent(c, unit)
	unit.voluntary_steps += end - index + 1
	result.steps += end - index + 1
	state.index = end + 1
	state.stopped = c.process_surface_entry(unit, unit.cell)
	if c.trap_controller.on_unit_moved(unit, previous, unit.cell):
		state.stopped = true
	if not state.stopped and int(state.slides) < BattleSurfaceState.SLIDES_PER_MOVE and BattleForcedMovement.enters_ice(c, unit, unit.cell):
		state.slides += 1
		while state.free.has(state.index):
			state.index += 1
		BattleForcedMovement.slide(c, unit, previous, state, result)
	result.stopped = state.stopped


## 六向冲锋可以跨越角色，仍不得停在角色身上或穿越障碍。
static func _can_cross(c: BattleController, u: BattleUnitState, cell: Vector2i, pass_units: bool) -> bool:
	if pass_units and c.map_data.is_valid_cell(cell) and c.get_unit_at_cell(cell) != null:
		return true
	return BattlePathfinder.can_traverse(c, u, cell)


## 只检查真实落脚的移动者周围。潜行者自己靠近敌方时不会暴露自己。
static func reveal_adjacent(c: BattleController, mover: BattleUnitState) -> void:
	for other in c.units:
		if other.faction == mover.faction or not other.is_stealthed() or not other.is_alive() or not other.is_deployed:
			continue
		if mover.cell_distance_to(other) == 1 and other.leave_stealth():
			c._emit_log("%s 识破了 %s 的潜行。" % [mover.get_display_name(), other.get_display_name()])
			c.state_changed.emit()
