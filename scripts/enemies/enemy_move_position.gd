extends RefCounted
class_name EnemyMovePosition

## 制定时只证明存在合法出手位置。执行时重新取实时 AP、地形和目标，不复用上回合的路径。
static func reserve(c: BattleController, u: BattleUnitState, move: EnemyMoveDefinition, total: int) -> int:
	var cost := 0
	var abyss_reserved := false
	for id in move.action_ids:
		# 单目标战斗没有可点名的第二人，折返不会占用走位预算。
		if StringName(id) == CardIds.ENEMY_ABYSS_RETURN and not AbyssScaleRules.can_pair(c, u):
			break
		var card := CardRegistry.get_card(StringName(id))
		var next := c.get_card_ap_cost(u, card)
		# 预留同一回合的组合费用时深渊只计一次，真正发动每步仍读取当时地形。
		if c._is_abyss_card_surcharge_pending(u, card):
			if abyss_reserved:
				next -= 1
			abyss_reserved = true
		if cost + next > total:
			break
		cost += next
	return cost


static func origins(c: BattleController, u: BattleUnitState, move: EnemyMoveDefinition, budget: int, costs: EnemyMovementCosts) -> Array[Vector2i]:
	var cells: Array[Vector2i] = [u.cell]
	if move.allow_opening and u.can_start_voluntary_movement() and u.can_use_action_category(CardEnums.ActionCategory.MOVE, {"controller": c}):
		for cell in costs.reachable_cells(budget):
			if cell != u.cell and BattlePathfinder.can_land(c, u, cell):
				cells.append(cell)
	return cells


static func options(c: BattleController, u: BattleUnitState, card: CardData, origin: Vector2i, d: EnemyIntentDeclaration = null) -> Array[Dictionary]:
	var context := {"targeting_origin": origin, "planning_move": d == null}
	if d != null:
		context["declaration"] = d
	return EnemyIntentPlanner.get_target_configurations(c, u, card, context)


static func opening_options(c: BattleController, u: BattleUnitState, move: EnemyMoveDefinition, card: CardData, cell: Vector2i, d: EnemyIntentDeclaration = null) -> Array[Dictionary]:
	if move.move_id in [&"god_blades", &"paladin_press"] and CathedralMoves.coverage(c, u, move.move_id, cell) == 0:
		return []
	var result := options(c, u, card, cell, d)
	if move.move_id in [&"hunter_cut", &"hunter_net"]:
		var projected := result.filter(func(choice): return SunkenHuntCoordination.permits(c, u, move.move_id, cell, choice.targets[0]))
		# 切割只在制定时要求连招可行。执行时仍能出钩，第二步重验原目标。
		if move.move_id == &"hunter_net" or d == null or not projected.is_empty():
			return projected
	elif move.move_id == &"harpoon_hide":
		result = result.filter(func(choice): return FishMoveRules.can_hide(c, u, cell, choice.targets[0]))
	elif move.move_id == &"fish_pounce":
		result = result.filter(func(choice): return FishMoveRules.can_bite(c, u, cell, choice.targets[0]))
	return result


static func opening(c: BattleController, u: BattleUnitState, move: EnemyMoveDefinition) -> EnemyIntentAction:
	if move.move_id in [&"siege_brace", &"siege_cover"] and u.enemy_state.intent_plan.order != null:
		return SiegeOrders.opening(c, u, u.enemy_state.intent_plan)
	if not move.allow_opening or move.action_ids.is_empty():
		return null
	var card := CardRegistry.get_card(StringName(move.action_ids[0]))
	if c.get_card_ap_cost(u, card) > u.current_ap:
		return null
	var free := u.current_ap - reserve(c, u, move, u.current_ap)
	var costs := EnemyMovementCosts.new(c, u)
	var best := u.cell
	var best_score := -INF
	var d := u.enemy_state.intent_plan.declarations[0]
	for cell in origins(c, u, move, free, costs):
		for option in opening_options(c, u, move, card, cell, d):
			# 起点能打到同一目标时优先省下步数，位移牌自行决定其落点。
			var score := -0.1 * c.map_data.get_distance(u.cell, cell) - 3.0 * EnemyOpeningMovementPlanner.landing_damage(c, u, cell)
			if option.targets.size() == 1 and EnemyTargetSelectionService.is_hostile(u, option.targets[0]):
				score += EnemyTargetSelectionService.score(c, u, option.targets[0])
				if move.move_id == &"hunter_cut" and SunkenHuntCoordination.permits(c, u, move.move_id, cell, option.targets[0]):
					score += 1000.0
				if card.card_id == CardIds.MONSTER_SEWAGE_SPIT:
					# 只以主目标定朝向，能够命中时不为多喷人或规避落点代价而额外走位。
					score = EnemyTargetSelectionService.score(c, u, option.targets[0]) - 0.01 * c.map_data.get_distance(u.cell, cell)
			if card.card_id in [CardIds.ENEMY_LAKE_SPRING, CardIds.ENEMY_PRIEST_HEAL, CardIds.ENEMY_CHAMPION_CLEAVE]:
				score += EnemyCardPositionRules.score(c, u, card, option.targets, option.context, cell)
			if move.move_id in [&"god_blades", &"paladin_press", &"paladin_guard"]:
				score += CathedralMoves.positioning(c, u, move.move_id, cell)
			if move.move_id == &"siege_watch":
				score += 10.0 * BastionInfantry.adjacent_count(c, u, cell)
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
	var target: Variant = EnemyTargetSelectionService.select(c, u, c.get_hostile_target_candidates(u))
	if target == null:
		return null
	if u.enemy_state.intent_plan.move.move_id == &"guard_cover" and BattleCombatConditions.has_adjacent_ally(c, u, u):
		return null
	if u.enemy_state.intent_plan.move.move_id == &"harpoon_hide" and BattleCombatConditions.on_water(c, u.cell):
		return null
	var ranged := EnemyTendencyRules.distance_style(u) == &"ranged"
	var ideal := u.get_attack_range() if ranged else 1
	if u.enemy_state.intent_plan.move.move_id == &"spectral_rank":
		ideal = 3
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
		if ranged and distance <= ideal:
			var shot := CardRegistry.get_card(CardIds.ENEMY_STRIKE_RANGED)
			if not c._targets_are_valid(u, shot, [target], false, "", CardEnums.CardPlayMode.NORMAL, {"targeting_origin": cell}):
				score -= 5.0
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
