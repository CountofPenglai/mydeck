extends RefCounted
class_name BattlePathfinder

# One search owns both exact settled costs and their paths. Pausing never turns
# a tentative cost into evidence of reachability or an executable route.
class Search extends RefCounted:
	var _start: Vector2i
	var _neighbors: Callable
	var _step_cost: Callable
	var _may_expand: Callable
	var walker: BattleUnitState
	var _slides: Dictionary = {}
	var _segments: Dictionary = {}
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
					var landing := neighbor
					var slides := int(_slides.get(current, 0))
					var segment: Array[Vector2i] = [neighbor]
					if walker != null and slides < BattleSurfaceState.SLIDES_PER_MOVE and BattleForcedMovement.enters_ice(walker.battle_controller, walker, neighbor):
						slides += 1
						segment.append_array(BattleForcedMovement.slide_cells(walker.battle_controller, walker, current, neighbor))
						landing = segment.back()
					if _settled.has(landing):
						continue
					var cost := int(_costs[current]) + maxi(1, int(_step_cost.call(current, neighbor)))
					if not _costs.has(landing) or cost < int(_costs[landing]):
						_costs[landing] = cost
						_previous[landing] = current
						_slides[landing] = slides
						_segments[landing] = segment
						if not _frontier.has(landing):
							_frontier.append(landing)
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
		while cell != _start:
			var segment: Array[Vector2i] = _segments[cell]
			for i in range(segment.size() - 1, -1, -1):
				result.push_front(segment[i])
			cell = _previous[cell]
		result.push_front(_start)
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
	if kind == BattleMapData.CellKind.GAP and unit.has_status("enemy_curse_ascension"):
		return true
	if unit.is_flying():
		var object := controller.get_battle_object_at_cell(cell)
		return object == null or not object.blocks_flying()
	return kind == BattleMapData.CellKind.FLOOR and (cell == unit.cell or controller.targeting.is_unit_cell_clear(unit, cell))


static func can_land(controller: BattleController, unit: BattleUnitState, cell: Vector2i) -> bool:
	return controller != null and controller.map_data != null and unit != null \
		and controller.map_data.is_valid_cell(cell) and controller.targeting.is_unit_cell_clear(unit, cell)


static func create_search(map_data: BattleMapData, surfaces: BattleSurfaceState, start: Vector2i, is_clear: Callable, ignore_elemental_surface_penalties: bool = false, count_steps_only: bool = false, flying: bool = false, walker: BattleUnitState = null) -> Search:
	var search := Search.new()
	if map_data == null or not map_data.is_valid_cell(start):
		return search
	if walker != null and walker.battle_controller != null and not flying and not ignore_elemental_surface_penalties:
		search.walker = walker
	# 升天只解锁缺口通行。落脚、占格、地表和登高仍按步行裁定。
	var crosses_gaps := flying or (walker != null and walker.has_status("enemy_curse_ascension"))
	search.setup(start,
		func(cell: Vector2i) -> Array[Vector2i]:
			var result: Array[Vector2i] = []
			for neighbor in BattleHexGrid.neighbors(cell):
				var kind := map_data.get_cell_kind(neighbor)
				if kind != BattleMapData.CellKind.FLOOR and not (crosses_gaps and kind == BattleMapData.CellKind.GAP):
					continue
				if is_clear.is_valid() and not bool(is_clear.call(neighbor)):
					continue
				result.append(neighbor)
			return result,
		func(previous: Vector2i, cell: Vector2i) -> int:
			return 1 if flying or count_steps_only or surfaces == null else surfaces.get_movement_cost(cell, previous, ignore_elemental_surface_penalties),
		Callable())
	return search


static func find_path(map_data: BattleMapData, surfaces: BattleSurfaceState, start: Vector2i, goal: Vector2i, is_clear: Callable, ignore_elemental_surface_penalties: bool = false, count_steps_only: bool = false, flying: bool = false, walker: BattleUnitState = null) -> Array[Vector2i]:
	if map_data == null or not map_data.is_valid_cell(goal):
		return []
	var search := create_search(map_data, surfaces, start, is_clear, ignore_elemental_surface_penalties, count_steps_only, flying, walker)
	search.advance(map_data.grid_columns * map_data.grid_rows, -1, goal)
	return search.path_to(goal)


static func get_path_cost(path: Array[Vector2i], surfaces: BattleSurfaceState, ignore_elemental_surface_penalties: bool = false, flying: bool = false, walker: BattleUnitState = null) -> int:
	var cost := 0
	var free := free_steps(walker, path)
	for index in range(1, path.size()):
		if free.has(index):
			continue
		cost += 1 if flying or surfaces == null else surfaces.get_movement_cost(path[index], path[index - 1], ignore_elemental_surface_penalties)
	return cost


static func find_reachable_costs(map_data: BattleMapData, surfaces: BattleSurfaceState, start: Vector2i, is_clear: Callable, ignore_elemental_surface_penalties: bool = false, flying: bool = false, step_limit: int = -1, walker: BattleUnitState = null) -> Dictionary:
	var costs: Dictionary = {}
	if map_data == null:
		return costs
	var search := create_search(map_data, surfaces, start, is_clear, ignore_elemental_surface_penalties, false, flying, walker)
	search.advance(map_data.grid_columns * map_data.grid_rows)
	# Preserve the controller's deterministic map order for equal-score choices.
	for cell in map_data.get_all_cells():
		if not search.has_settled(cell):
			continue
		# 有步数上限时读取同一棵最短路树，保留绕障、地表代价和等价路径的选择顺序。
		if step_limit >= 0 and paid_steps(walker, search.path_to(cell)) > step_limit:
			continue
		costs[cell] = search.cost_to(cell)
	return costs

## 路径保留滑行时的真实经过格。主动步数、移动预算和实际执行跳过同一段。
static func free_steps(walker: BattleUnitState, path: Array[Vector2i]) -> Dictionary:
	var result := {}
	if walker == null or walker.battle_controller == null or walker.is_flying():
		return result
	var c := walker.battle_controller
	var slides := 0
	for i in range(1, path.size()):
		if result.has(i) or not BattleForcedMovement.enters_ice(c, walker, path[i]):
			continue
		var segment := BattleForcedMovement.slide_cells(c, walker, path[i - 1], path[i])
		for j in segment.size():
			if i + j + 1 >= path.size() or segment[j] != path[i + j + 1]:
				break
			result[i + j + 1] = true
		slides += 1
		if slides >= BattleSurfaceState.SLIDES_PER_MOVE:
			break
	return result


static func paid_steps(unit: BattleUnitState, path: Array[Vector2i]) -> int:
	return maxi(0, path.size() - 1 - free_steps(unit, path).size())
