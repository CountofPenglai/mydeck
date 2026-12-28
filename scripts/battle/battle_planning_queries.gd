extends RefCounted
class_name BattlePlanningQueries

## 一次同步、只读 AI 计算的几何缓存。不能包住行动提交或结算。
## 不保存到计划／行动；退出作用域后释放，执行入口仍读取真实战场。
var _searches: Dictionary = {}
var _landings: Dictionary = {}


static func evaluate(controller: BattleController, query: Callable) -> Variant:
	if controller.planning_queries != null:
		return query.call() # 同一次计算内的嵌套查询共用快照。
	controller.planning_queries = BattlePlanningQueries.new()
	var result: Variant = query.call()
	controller.planning_queries = null
	return result


func path(controller: BattleController, unit: BattleUnitState, origin: Vector2i, destination: Vector2i, max_steps: int) -> Array[Vector2i]:
	if not BattlePathfinder.can_land(controller, unit, destination) \
			or (origin != destination and not unit.can_start_voluntary_movement()):
		return []
	var protected := controller.druid_element_rules.is_surface_protected(unit)
	var flying := unit.is_flying()
	var key := "%d:%s:%s:%s" % [unit.get_instance_id(), origin, protected, flying]
	if not _searches.has(key):
		_searches[key] = BattlePathfinder.create_search(controller.map_data, controller.surface_state, origin,
			func(cell: Vector2i) -> bool: return BattlePathfinder.can_traverse(controller, unit, cell),
			protected, false, flying, unit.is_aquatic(), unit)
	var search: BattlePathfinder.Search = _searches[key]
	if not search.has_settled(destination) and not search.is_exhausted():
		# 与逐次 find_path 相同的稳定展开顺序；只续算尚未访问的部分。
		search.advance(controller.map_data.grid_columns * controller.map_data.grid_rows, -1, destination)
	var result := search.path_to(destination)
	if not result.is_empty() and search.cost_to(destination) <= max_steps:
		return result
	return []


func landing_cells(kind: StringName, context: Dictionary, targets: Array, parameter: int, collect: Callable) -> Array[Vector2i]:
	var query := context.duplicate()
	# 仅接入冲锋／退射的落点集合查询；两者不读取“已选落点”。
	# 其它上下文（含假想目标位置、武器及虚拟分支）完整保留，不能仅按牌 ID 缓存。
	query.erase("landing_cell")
	var key := var_to_str([kind, _snapshot(query), _snapshot(targets), parameter])
	if not _landings.has(key):
		var result: Array[Vector2i] = collect.call()
		_landings[key] = result.duplicate()
	var cells: Array[Vector2i] = _landings[key]
	return cells.duplicate()


func stats() -> Dictionary:
	return {"path_searches": _searches.size(), "landing_sets": _landings.size()}


func _snapshot(value: Variant) -> Variant:
	# 键只保存值与对象身份；不持有 context 内的 search/controller，避免缓存环。
	if value is Object:
		return [TYPE_OBJECT, value.get_instance_id()]
	if value is Dictionary:
		var keys: Array = value.keys()
		keys.sort_custom(func(a: Variant, b: Variant) -> bool: return var_to_str(a) < var_to_str(b))
		var result: Array = []
		for key in keys:
			result.append([_snapshot(key), _snapshot(value[key])])
		return [TYPE_DICTIONARY, result]
	if value is Array:
		var result: Array = []
		for item in value:
			result.append(_snapshot(item))
		return [TYPE_ARRAY, result]
	return [typeof(value), value]
