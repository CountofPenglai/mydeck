extends RefCounted
class_name EnemyOpeningMovementPlanner

# 执行回合临场规划一次基础移动。按整套独立预算评估行动机会，不预设某张位移牌必出。
static func choose(c: BattleController, u: BattleUnitState, p: EnemyIntentPlan) -> EnemyIntentAction:
	var has_action := false
	for d in p.declarations + [p.fallback_declaration]:
		has_action = has_action or (d != null and d.mode != EnemyIntentDeclaration.Mode.WAIT)
	if not has_action:
		return null # 全部观望没有行动目的，不因距离评分擅自消耗 AP。
	if not u.can_start_voluntary_movement() or not u.can_use_action_category(CardEnums.ActionCategory.MOVE, {"controller": c}):
		return null
	var best_cell := u.cell
	var best_cost := 0
	var best_score := _score(c, u, p, u.cell, 0)
	for cell in c.get_reachable_cells_for_ap(u, u.current_ap):
		if cell == u.cell:
			continue
		var path := c.get_movement_path(u, cell)
		if path.is_empty():
			continue
		var cost := u.get_move_ap_cost(c._get_path_movement_cost(u, path), c.config)
		var score := _score(c, u, p, cell, cost)
		if score > best_score:
			best_cell = cell
			best_score = score
			best_cost = cost
	if best_cell == u.cell:
		return null
	var a := EnemyIntentAction.new()
	a.kind = EnemyIntentAction.Kind.MOVE
	a.label = "开场移动"
	a.cell = best_cell
	a.ap_cost = best_cost
	return a

static func _score(c: BattleController, u: BattleUnitState, p: EnemyIntentPlan, cell: Vector2i, cost: int) -> float:
	var distance := EnemyTendencyRules.nearest_distance(c, u, cell)
	var preferred := maxi(1, u.get_attack_range())
	var score := -float(cost) * 1.5 - 4.0 * maxi(0, distance - preferred)
	var ranged := EnemyTendencyRules.distance_style(u) == &"ranged"
	if ranged:
		score -= 3.0 * maxi(0, preferred - distance)
	# 避近是额外的贴身反应，而非再次叠加一整份远程距离惩罚。
	if EnemyTendencyRules.tags(u).has("keep_distance") and distance <= 1:
		score -= 5.0
	var remaining := maxi(0, u.current_ap - cost)
	var used := {}
	var tags := PackedStringArray()
	for i in range(p.declarations.size()):
		var d := p.declarations[i]
		var reduction := p.primary_ap_reductions[i] if i < p.primary_ap_reductions.size() else 0
		var cap := mini(remaining, maxi(0, p.get_slot_cap(i) - reduction))
		remaining -= cap
		if d.mode == EnemyIntentDeclaration.Mode.WAIT:
			continue
		var options := EnemyGenericIntentRules.actions(c, u, d, cap, cell, {"virtual_used_entities": used, "combo_tags": tags})
		if d.mode == EnemyIntentDeclaration.Mode.CORE:
			options = options.filter(func(a: EnemyIntentAction) -> bool: return a.card != null and a.card.card_id == d.card_id)
		if options.is_empty():
			continue
		var action := EnemyTargetSelectionService.select_action(c, u, options)
		score += 30.0 + minf(10.0, maxf(0.0, action.score) * 0.1)
		if action.card != null:
			EnemyGenericIntentRules.reserve_hand_cost(u, action.card, used)
		for tag in action.provided_tags:
			if not tags.has(tag):
				tags.append(tag)
	return score
