extends RefCounted
class_name SiegeGeometry

## 军令只读空间判断。计算连枷清路时仅替代寻路的占格查询，不临时搬动玩家。
const NONE := BattleHexGrid.INVALID_CELL


static func players(c: BattleController, u: BattleUnitState) -> Array[BattleUnitState]:
	var result: Array[BattleUnitState] = []
	for t in c.get_opposing_units(u):
		if t.is_alive() and t.is_deployed and not c.is_unit_concealed(t):
			result.append(t)
	result.sort_custom(func(a, b): return EnemyTargetSelectionService.precedes(c, u, a, b))
	return result


static func target(c: BattleController, id: int) -> BattleUnitState:
	for t in c.units:
		if t.unit_id == id and t.is_deployed and t.is_alive():
			return t
	return null


static func closest(c: BattleController, u: BattleUnitState, goal: Vector2i, steps: int, total_ap: int = -1, next_turn := false, move: EnemyMoveDefinition = null) -> Array[Vector2i]:
	var reserves := {}
	var best := -INF
	var path: Array[Vector2i] = [u.cell]
	for cell in c.map_data.get_cells_in_range(u.cell, steps):
		var candidate := BattleCardPathMovement.query_path(c, u, u.cell, cell, steps)
		if candidate.is_empty():
			continue
		# 只有普通走位检查步行预算。掩护撤退按行动牌自己的距离执行。
		if total_ap >= 0:
			var cost := u.required_dash_ap(c._get_path_movement_cost(u, candidate), c.config, next_turn)
			if cost < 0 or cost > EnemyMovePosition.walk_budget(c, u, move, total_ap, cell, next_turn, reserves):
				continue
		var value := -float(c.map_data.get_distance(cell, goal)) - 0.01 * candidate.size()
		if value > best:
			best = value
			path = candidate
	return path


static func prepare_jump(c: BattleController, o: SiegeOrder, s: BattleUnitState, h: BattleUnitState, t: BattleUnitState) -> bool:
	if not h.can_start_voluntary_movement():
		return false
	var brace := o.move_for(s) if s != null else null
	var reserves := {}
	var best := -INF
	for cell in c.map_data.get_cells_in_range(h.cell, 2):
		var occupant := c.get_unit_at_cell(cell)
		if cell == h.cell or (occupant != null and occupant != t and occupant != s):
			continue
		if occupant == null and not BattlePathfinder.can_land(c, h, cell):
			continue
		if s != null:
			if occupant == t:
				if BattleApproachPath.adjacent(c, s, s.cell, cell, 3).is_empty():
					continue
			else:
				var path := BattleCardPathMovement.query_path(c, s, s.cell, cell, 3)
				if path.is_empty():
					continue
				var dash := s.required_dash_ap(c._get_path_movement_cost(s, path), c.config, true)
				if dash < 0 or dash > EnemyMovePosition.walk_budget(c, s, brace, s.get_max_ap(c.config), cell, true, reserves):
					continue
		var distance := c.map_data.get_distance(cell, t.cell)
		if s == null and (distance != 1 or occupant != null):
			continue
		var score := 100.0 * int(occupant == t) - distance - 0.1 * c.map_data.get_distance(cell, h.cell)
		if score > best:
			o.shield = cell
			best = score
	if o.shield == NONE:
		return false
	o.target = t.unit_id
	o.small_hit = t.cell
	if t.cell != o.shield:
		o.small_hit = BattleForcedMovement.next_cell(o.shield, BattleForcedMovement.direction_to(o.shield, t.cell, false))
	best = -INF
	for cell in c.map_data.get_cells_in_range(o.shield, 3 if s != null else 0):
		if cell == t.cell or (s != null and (cell == o.shield or not BattlePathfinder.can_land(c, h, cell))):
			continue
		var dir := BattleHexGrid.direction_index(cell, t.cell)
		var hits := BattleHexLines.cells(c.map_data, cell, dir, 1, 3)
		var score := 100.0 * int(hits.has(t.cell)) + 10.0 * BattleHexLines.opponents(c, h, hits).size() - c.map_data.get_distance(cell, t.cell)
		if score > best:
			o.landing = cell
			o.smash = hits
			best = score
	return o.landing != NONE or s != null


static func breach(c: BattleController, s: BattleUnitState, k: BattleUnitState, h: BattleUnitState) -> SiegeOrder:
	if not k.can_start_voluntary_movement() or (h != null and not h.can_start_voluntary_movement()):
		return null
	var o := SiegeOrder.new(&"flank", 0, {&"siege_shield": &"siege_watch", &"holy_bastion_commander": &"siege_charge", &"siege_hammer": &"siege_crush"})
	var context := {"controller": c, "user": k, "card": CardRegistry.get_card(CardIds.ENEMY_SIEGE_CHARGE)}
	var candidates := players(c, k)
	if h != null:
		candidates.sort_custom(func(a,b): return h.cell_distance_to(a) < h.cell_distance_to(b) if h.cell_distance_to(a) != h.cell_distance_to(b) else EnemyTargetSelectionService.precedes(c,k,a,b))
	for t in candidates:
		if k.cell_distance_to(t) > 4 or (h != null and BattleApproachPath.adjacent(c, h, h.cell, t.cell, 2).is_empty()):
			continue
		var landings := ChargeMovementRules.get_legal_landings(context, t, 4)
		if not landings.is_empty():
			o.target = t.unit_id
			o.landing = landings[0]
			return o
		if s == null:
			continue
		for x in players(c, s):
			if x == t or s.cell_distance_to(x) > 2:
				continue
			var end := BattleForcedMovement.projected_pull(c, x, s.cell, 1, s)
			if end == x.cell:
				continue
			for cell in BattleHexGrid.neighbors(t.cell):
				var free := func(point: Vector2i) -> bool:
					if point == end:
						return false
					return point == x.cell or BattlePathfinder.can_traverse(c, k, point)
				if not free.call(cell):
					continue
				var path := BattlePathfinder.find_path(c.map_data, c.surface_state, k.cell, cell, free, false, true)
				if not path.is_empty() and path.size() <= 6:
					o.target = t.unit_id
					o.landing = cell
					o.blocker = x.unit_id
					o.pull_end = end
					o.moves[&"siege_shield"] = &"siege_flail"
					return o
	return null


static func recall(c: BattleController, o: SiegeOrder, s: BattleUnitState, k: BattleUnitState, h: BattleUnitState) -> bool:
	o.gather = k.cell if s == null else closest(c, s, h.cell, 3, s.get_max_ap(c.config), true, o.move_for(s)).back()
	o.route = [h.cell]
	var value := -INF
	for cell in c.map_data.get_cells_in_range(h.cell, 2):
		if cell == o.gather:
			continue
		var path := c.map_data.get_line(h.cell, cell)
		var valid := true
		for step in range(1, path.size()):
			var other := c.get_unit_at_cell(path[step])
			if other == null:
				valid = BattlePathfinder.can_land(c, h, path[step])
			else:
				valid = other.faction != h.faction and BattleShoulderAside.landing(c, path[step - 1], path[step], o.gather) != NONE
			if not valid:
				break
		if not valid:
			continue
		var score := -10.0 * c.map_data.get_distance(cell, o.gather) - path.size() - 3 * BastionInfantry.adjacent_count(c, h, cell)
		if score > value:
			o.route = path
			value = score
	for i in range(1, o.route.size()):
		if c.get_unit_at_cell(o.route[i]) != null:
			o.arrows[o.route[i]] = BattleShoulderAside.landing(c, o.route[i-1], o.route[i], o.gather)
	return (o.route.size() > 1 and c.map_data.get_distance(h.cell, o.gather) > 1) or (s != null and k.cell_distance_to(s) > 1) or (s != null and s.cell_distance_to(h) > 1) or BastionInfantry.adjacent_count(c, h, h.cell) > 0 or BastionInfantry.adjacent_count(c, k, k.cell) > 0
