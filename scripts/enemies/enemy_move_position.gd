extends RefCounted
class_name EnemyMovePosition

## 制定时只证明存在合法出手位置。执行时重新取实时 AP、地形和目标，不复用上回合的路径。
static func reserve(c: BattleController, u: BattleUnitState, move: EnemyMoveDefinition, total: int, origin := BattleHexGrid.INVALID_CELL, next_turn := false) -> int:
	var cost := 0
	var abyss_reserved := false
	var first := true
	for id in move.action_ids:
		var card := CardRegistry.get_card(StringName(id))
		var next := c.card_cost_before_terrain(u, card)
		if not abyss_reserved and c._is_abyss_card_surcharge_pending(u, card, origin, next_turn):
			next += 1
			abyss_reserved = true
		# 后续动作可因 AP 不足跳过，但不能把连第一招都付不起的落点当成零费用。
		if cost + next > total:
			return next if first else cost
		cost += next
		first = false
	return cost


## 普通招式和军令共用落点预算。缓存只在同一次、同一招式的查询中复用。
static func walk_budget(c: BattleController, u: BattleUnitState, move: EnemyMoveDefinition, total: int, cell: Vector2i, next_turn: bool, reserves: Dictionary) -> int:
	if move == null:
		return total
	var abyss := c.surface_state.is_water(cell)
	if not reserves.has(abyss):
		reserves[abyss] = reserve(c, u, move, total, cell, next_turn)
	return total - int(reserves[abyss])


static func origins(c: BattleController, u: BattleUnitState, move: EnemyMoveDefinition, total: int, costs: EnemyMovementCosts, next_turn := false) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var reserves := {}
	if walk_budget(c, u, move, total, u.cell, next_turn, reserves) >= 0:
		cells.append(u.cell)
	if (move.allow_opening or (move.move_id == &"anchor_recall" and SunkenHuntCoordination.anchor(c, u) == null)) and u.can_start_voluntary_movement() and u.can_use_action_category(CardEnums.ActionCategory.MOVE, {"controller": c}):
		for cell in costs.reachable_cells(total, move.opening_limit):
			if cell == u.cell or not BattlePathfinder.can_land(c, u, cell):
				continue
			if costs.get_ap_cost(cell) <= walk_budget(c, u, move, total, cell, next_turn, reserves):
				cells.append(cell)
	return cells


static func options(c: BattleController, u: BattleUnitState, card: CardData, origin: Vector2i, d: EnemyIntentDeclaration = null) -> Array[Dictionary]:
	var context := {"targeting_origin": origin, "planning_move": d == null}
	if d != null:
		context["declaration"] = d
	return EnemyIntentPlanner.get_target_configurations(c, u, card, context)


static func opening_options(c: BattleController, u: BattleUnitState, move: EnemyMoveDefinition, card: CardData, cell: Vector2i, d: EnemyIntentDeclaration = null) -> Array[Dictionary]:
	if move.move_id == &"paladin_press" and CathedralMoves.press_target(c, u, cell, d != null) == null:
		return []
	if card.effect is FortressSnipeEffect:
		var barrel := FortressSnipeEffect.barrel(c, u, cell, card)
		if barrel != null:
			var shot: Array[Dictionary] = [{"targets": [barrel], "context": {}}]
			return shot
	var result := options(c, u, card, cell, d)
	if move.move_id == &"banner_signal":
		var supported := result.filter(func(choice): return BattleStandard.support(c, u, choice.targets[0]))
		if not supported.is_empty():
			return supported
	if move.move_id == &"harpoon_hide":
		result = result.filter(func(choice): return FishMoveRules.can_hide(c, u, cell, choice.targets[0]))
	elif move.move_id == &"fish_pounce":
		result = result.filter(func(choice): return FishMoveRules.can_bite(c, u, cell, choice.targets[0]))
	return result


static func opening(c: BattleController, u: BattleUnitState, move: EnemyMoveDefinition) -> EnemyIntentAction:
	if move.move_id == &"paladin_press":
		var forecast := CathedralMoves.press(c, u, false)
		return _walk(c, u, forecast.landing, forecast.costs)
	if (not move.allow_opening and not u.enemy_state.intent_plan.anchor_sweep) or move.action_ids.is_empty():
		return null
	var card := CardRegistry.get_card(StringName(move.action_ids[0]))
	var costs := EnemyMovementCosts.new(c, u)
	var best := u.cell
	var best_score := -INF
	var d := u.enemy_state.intent_plan.declarations[0]
	if move.move_id == &"penitent_ride":
		var named := EnemyMoveWarning.locked_units(c, d)
		if named.is_empty():
			return null
		var route := PenitentRoutes.best(c, u, named[0], d.berserk, costs, false)
		return null if route.is_empty() else _walk(c, u, route.origin, costs)
	var formation := EnemyFormationPosition.new(c, u)
	for cell in origins(c, u, move, u.current_ap, costs):
		var formation_score := formation.score(cell)
		for option in opening_options(c, u, move, card, cell, d):
			# 起点能打到同一目标时优先省下步数，位移牌自行决定其落点。
			var score := -0.1 * c.map_data.get_distance(u.cell, cell) - 3.0 * EnemyOpeningMovementPlanner.landing_damage(c, u, cell)
			if card.effect is FortressSnipeEffect and option.targets[0] is BattleObjectState:
				score += 1000.0
			elif option.targets.size() == 1 and EnemyTargetSelectionService.is_hostile(u, option.targets[0]):
				score += EnemyTargetSelectionService.score(c, u, option.targets[0])
				if card.card_id == CardIds.MONSTER_SEWAGE_SPIT:
					# 只以主目标定朝向，能够命中时不为多喷人或规避落点代价而额外走位。
					score = EnemyTargetSelectionService.score(c, u, option.targets[0]) - 0.01 * c.map_data.get_distance(u.cell, cell)
			score += formation_score
			score += SunkenHuntCoordination.position(c, u, cell, move.move_id, option.targets)
			score += FishFormationRules.positioning(c, u, move.move_id, cell, option.targets)
			if card.card_id in [CardIds.ENEMY_LAKE_SPRING, CardIds.ENEMY_PRIEST_HEAL]:
				score += EnemyCardPositionRules.score(c, u, card, option.targets, option.context, cell)
			if move.move_id == &"paladin_guard":
				score += CathedralMoves.positioning(c, u, move.move_id, cell)
			if u.enemy_state.intent_plan.order != null:
				score += SiegeGeometry.position_score(c, u, cell, move.move_id, u.enemy_state.intent_plan.order)
			if u.enemy_state.enemy_data.chapter == 2:
				score += BastionInfantry.opening_score(c, u, move.move_id, cell, option.targets)
			if score > best_score:
				best_score = score
				best = cell
	return _walk(c, u, best, costs)


## 游荡与自主收尾共用风格目标。远程单位在射程外会逼近，在射程内优先维持射界。
static func reposition(c: BattleController, u: BattleUnitState) -> EnemyIntentAction:
	if not u.can_start_voluntary_movement() or not u.can_use_action_category(CardEnums.ActionCategory.MOVE, {"controller": c}):
		return null
	var targets := c.get_hostile_target_candidates(u).filter(func(t): return not t is BattleUnitState or t.is_deployed)
	var target: Variant = EnemyTargetSelectionService.select(c, u, targets)
	if target == null:
		return null
	if u.enemy_state.intent_plan.move.move_id == &"guard_cover" and BattleCombatConditions.has_adjacent_ally(c, u, u):
		return null
	if u.enemy_state.intent_plan.move.move_id == &"harpoon_hide" and BattleCombatConditions.on_water(c, u.cell):
		return null
	var ranged := EnemyTendencyRules.distance_style(u) == &"ranged"
	var ideal := u.get_attack_range() if ranged or GuardStatus.is_fish_guard(u) else 1
	var move_id := u.enemy_state.intent_plan.move.move_id
	if move_id == &"sprint_close":
		ideal = 1
		ranged = false
	if move_id == &"spectral_rank":
		ideal = 3
	var formation := EnemyFormationPosition.new(c, u)
	ideal = formation.preferred_distance(move_id, ideal)
	var costs := EnemyMovementCosts.new(c, u)
	var cells := costs.reachable_cells(u.current_ap)
	cells.push_front(u.cell)
	var best := u.cell
	var best_score := -INF
	for cell in cells:
		if cell != u.cell and not BattlePathfinder.can_land(c, u, cell):
			continue
		var distance := c.map_data.get_distance(cell, target.cell)
		var score := -float(absi(distance - ideal)) - 3.0 * EnemyOpeningMovementPlanner.landing_damage(c, u, cell)
		score += formation.score(cell)
		if ranged and distance <= ideal:
			var shot := CardRegistry.get_card(CardIds.ENEMY_STRIKE_RANGED)
			if not c._targets_are_valid(u, shot, [target], false, "", CardEnums.CardPlayMode.NORMAL, {"targeting_origin": cell}):
				score -= 5.0
		if GuardStatus.is_fish_guard(u) and move_id != &"sprint_close":
			score += FishFormationRules.positioning(c, u, &"guard_brace", cell, [])
		if u.enemy_state.enemy_data.chapter == 2:
			score += BastionInfantry.spacing(c, u, cell, distance)
		score -= c.map_data.get_distance(cell, u.cell) * 0.01
		if score > best_score:
			best = cell
			best_score = score
	return _walk(c, u, best, costs)


static func _walk(c: BattleController, u: BattleUnitState, cell: Vector2i, costs: EnemyMovementCosts) -> EnemyIntentAction:
	if cell == u.cell:
		return null
	var path := c.get_movement_path(u, cell)
	if path.is_empty():
		return null
	return EnemyOpeningMovementPlanner._move(cell, costs.get_ap_cost(cell), path)
