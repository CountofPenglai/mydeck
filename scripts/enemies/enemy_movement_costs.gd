extends RefCounted
class_name EnemyMovementCosts

# 单次只读决策的移动代价快照。只保存数值，不持有控制器／单位引用。
# RefCounted 让虚拟资源上下文 duplicate(true) 时共享表；决策返回后随局部引用释放。
# 不保存到意图计划、单位或静态缓存；开场移动必须创建新快照。
var _ap_costs: Dictionary = {}

func _init(controller: BattleController, unit: BattleUnitState, populate: bool = true, next_turn: bool = false) -> void:
	if populate:
		include_settled_costs(unit, controller.config, controller._get_movement_path_costs(unit), next_turn)
		if unit.enemy_state != null and unit.enemy_state.enemy_data.voluntary_step_limit >= 0:
			for cell in _ap_costs.keys():
				var distance := controller.map_data.get_distance(unit.cell, cell)
				if not unit.permits_steps(distance, next_turn):
					_ap_costs.erase(cell)
					continue
				var path := controller.get_movement_path(unit, cell)
				if cell != unit.cell and (path.is_empty() or not unit.permits_steps(path.size() - 1, next_turn)):
					_ap_costs.erase(cell)

func include_settled_costs(unit: BattleUnitState, config: BattleConfig, path_costs: Dictionary, next_turn: bool = false) -> void:
	for cell in path_costs:
		_ap_costs[cell] = unit.get_move_ap_cost(int(path_costs[cell]), config, true, next_turn)

func reachable_cells(ap_budget: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var available_ap := maxi(0, ap_budget)
	# 沿用控制器代价场的地图顺序，保持同分候选的选择顺序。
	for cell in _ap_costs:
		if int(_ap_costs[cell]) <= available_ap:
			result.append(cell)
	return result

func get_ap_cost(cell: Vector2i) -> int:
	return int(_ap_costs.get(cell, -1))
