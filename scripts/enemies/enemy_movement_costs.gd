extends RefCounted
class_name EnemyMovementCosts

# 单次只读决策的移动代价快照。只保存数值，不持有控制器／单位引用。
# RefCounted 让虚拟资源上下文 duplicate(true) 时共享表；决策返回后随局部引用释放。
# 不保存到意图计划、单位或静态缓存；开场移动必须创建新快照。
var _ap_costs: Dictionary = {}
var _distances: Dictionary = {}

func _init(controller: BattleController, unit: BattleUnitState, populate: bool = true, next_turn: bool = false) -> void:
	if not populate:
		return
	var limit := -1
	if unit.enemy_state != null and unit.enemy_state.enemy_data.voluntary_step_limit >= 0:
		limit = maxi(0, unit.enemy_state.enemy_data.voluntary_step_limit - (0 if next_turn else unit.voluntary_steps))
	include_settled_costs(unit, controller.config, controller._get_movement_path_costs(unit, limit), next_turn)


func include_settled_costs(unit: BattleUnitState, config: BattleConfig, path_costs: Dictionary, next_turn: bool = false) -> void:
	var budget := unit.walk_budget(config, next_turn)
	for cell in path_costs:
		var ap := budget.required_ap(int(path_costs[cell]))
		if ap >= 0:
			_ap_costs[cell] = ap
			_distances[cell] = path_costs[cell]

## 部分招式限制起手走位。直接使用含地形代价的同一份距离，避免逐个落点重新寻路。
func reachable_cells(ap_budget: int, distance_limit := -1) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var available_ap := maxi(0, ap_budget)
	# 沿用控制器代价场的地图顺序，保持同分候选的选择顺序。
	for cell in _ap_costs:
		if int(_ap_costs[cell]) <= available_ap and (distance_limit < 0 or _distances[cell] <= distance_limit):
			result.append(cell)
	return result

func get_ap_cost(cell: Vector2i) -> int:
	return int(_ap_costs.get(cell, -1))
