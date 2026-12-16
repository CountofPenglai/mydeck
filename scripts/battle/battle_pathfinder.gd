extends RefCounted
class_name BattlePathfinder

# One search owns both exact settled costs and their paths. Pausing never turns
# a tentative cost into evidence of reachability or an executable route.
class Search extends RefCounted:
	var _start: Vector2i
	var _neighbors: Callable
	var _step_cost: Callable
	var _may_expand: Callable
	var _frontier: Array[Vector2i] = []
	var _costs: Dictionary = {}
	var _settled: Dictionary = {}
	var _previous: Dictionary = {}

	func setup(start: Vector2i, neighbors: Callable, step_cost: Callable, may_expand: Callable) -> void:
		_start = start
		_neighbors = neighbors
		_step_cost = step_cost
		_may_expand = may_expand
		_frontier = [start]
		_costs = {start: 0}
		_settled.clear()
		_previous.clear()

	func advance(max_expansions: int, max_cost: int = -1, goal: Vector2i = BattleHexGrid.INVALID_CELL) -> int:
		var expanded := 0
		while not _frontier.is_empty() and expanded < maxi(0, max_expansions):
			var best := 0
			for i in range(1, _frontier.size()):
				var a := _frontier[i]
				var b := _frontier[best]
				if _costs[a] < _costs[b] or (_costs[a] == _costs[b] and (a.y < b.y or (a.y == b.y and a.x < b.x))):
					best = i
			var current := _frontier[best]
			if max_cost >= 0 and int(_costs[current]) > max_cost:
				break
			_frontier.remove_at(best)
			_settled[current] = _costs[current]
			expanded += 1
			# Expand before stopping at the goal so a subsequent resume is complete.
			if current == _start or not _may_expand.is_valid() or bool(_may_expand.call(current)):
				for neighbor: Vector2i in _neighbors.call(current):
					if _settled.has(neighbor):
						continue
					var cost := int(_costs[current]) + maxi(1, int(_step_cost.call(neighbor)))
					if not _costs.has(neighbor) or cost < int(_costs[neighbor]):
						_costs[neighbor] = cost
						_previous[neighbor] = current
						if not _frontier.has(neighbor):
							_frontier.append(neighbor)
			if current == goal:
				break
		return expanded

	func has_settled(cell: Vector2i) -> bool:
		return _settled.has(cell)

	func cost_to(cell: Vector2i) -> int:
		return int(_settled.get(cell, -1))

	func path_to(cell: Vector2i) -> Array[Vector2i]:
		var result: Array[Vector2i] = []
		if not has_settled(cell):
			return result
		result.append(cell)
		while cell != _start:
			cell = _previous[cell]
			result.push_front(cell)
		return result

	func settled_cells() -> Array[Vector2i]:
		var result: Array[Vector2i] = []
		result.assign(_settled.keys())
		return result

	func is_exhausted() -> bool:
		return _frontier.is_empty()


static func can_traverse(controller: BattleController, unit: BattleUnitState, cell: Vector2i) -> bool:
	if controller == null or controller.map_data == null or unit == null:
		return false
	var kind := controller.map_data.get_cell_kind(cell)
	if kind in [BattleMapData.CellKind.SOLID, BattleMapData.CellKind.OUTSIDE]:
		return false
	if unit.is_flying():
		var object := controller.get_battle_object_at_cell(cell)
		return object == null or not object.blocks_flying()
	return kind == BattleMapData.CellKind.FLOOR and (cell == unit.cell or controller.targeting.is_unit_cell_clear(unit, cell))


static func can_land(controller: BattleController, unit: BattleUnitState, cell: Vector2i) -> bool:
	return controller != null and controller.map_data != null and unit != null \
		and controller.map_data.is_valid_cell(cell) and controller.targeting.is_unit_cell_clear(unit, cell)


static func create_search(map_data: BattleMapData, surfaces: BattleSurfaceState, start: Vector2i, is_clear: Callable, ignore_elemental_surface_penalties: bool = false, count_steps_only: bool = false, flying: bool = false) -> Search:
	var search := Search.new()
	if map_data == null or not map_data.is_valid_cell(start):
		return search
	search.setup(start,
		func(cell: Vector2i) -> Array[Vector2i]:
			var result: Array[Vector2i] = []
			for neighbor in BattleHexGrid.neighbors(cell):
				var kind := map_data.get_cell_kind(neighbor)
				if kind != BattleMapData.CellKind.FLOOR and not (flying and kind == BattleMapData.CellKind.GAP):
					continue
				if is_clear.is_valid() and not bool(is_clear.call(neighbor)):
					continue
				result.append(neighbor)
			return result,
		func(cell: Vector2i) -> int:
			return 1 if flying or count_steps_only else _movement_cost(surfaces, cell, ignore_elemental_surface_penalties),
		func(cell: Vector2i) -> bool:
			return flying or ignore_elemental_surface_penalties or surfaces == null or not surfaces.stops_movement_on_entry(cell))
	return search


static func find_path(map_data: BattleMapData, surfaces: BattleSurfaceState, start: Vector2i, goal: Vector2i, is_clear: Callable, ignore_elemental_surface_penalties: bool = false, count_steps_only: bool = false, flying: bool = false) -> Array[Vector2i]:
	if map_data == null or not map_data.is_valid_cell(goal):
		return []
	var search := create_search(map_data, surfaces, start, is_clear, ignore_elemental_surface_penalties, count_steps_only, flying)
	search.advance(map_data.grid_columns * map_data.grid_rows, -1, goal)
	return search.path_to(goal)


static func get_path_cost(path: Array[Vector2i], surfaces: BattleSurfaceState, ignore_elemental_surface_penalties: bool = false, flying: bool = false) -> int:
	var cost := 0
	for index in range(1, path.size()):
		cost += 1 if flying else _movement_cost(surfaces, path[index], ignore_elemental_surface_penalties)
	return cost


static func find_reachable_costs(map_data: BattleMapData, surfaces: BattleSurfaceState, start: Vector2i, is_clear: Callable, ignore_elemental_surface_penalties: bool = false, flying: bool = false, step_limit: int = -1) -> Dictionary:
	var costs: Dictionary = {}
	if map_data == null:
		return costs
	var search := create_search(map_data, surfaces, start, is_clear, ignore_elemental_surface_penalties, false, flying)
	search.advance(map_data.grid_columns * map_data.grid_rows)
	# Preserve the controller's deterministic map order for equal-score choices.
	for cell in map_data.get_all_cells():
		if not search.has_settled(cell):
			continue
		# 有步数上限时读取同一棵最短路树，保留绕障、地表代价和等价路径的选择顺序。
		if step_limit >= 0 and (map_data.get_distance(start, cell) > step_limit or search.path_to(cell).size() - 1 > step_limit):
			continue
		costs[cell] = search.cost_to(cell)
	return costs


static func _movement_cost(surfaces: BattleSurfaceState, cell: Vector2i, ignore_elemental_surface_penalties: bool) -> int:
	if surfaces == null:
		return 1
	if ignore_elemental_surface_penalties and surfaces.get_ground_effect(cell) == BattleSurfaceState.Element.POISON_BOG:
		return 1
	return surfaces.get_movement_cost(cell)
