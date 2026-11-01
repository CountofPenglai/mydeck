extends RefCounted
class_name EnemyOpeningMovementPlanner

# 执行回合临场规划一次基础移动。按整套独立预算评估行动机会，不预设某张位移牌必出。
static func choose(c: BattleController, u: BattleUnitState, p: EnemyIntentPlan, diagnostics: Dictionary = {}) -> EnemyIntentAction:
	return BattlePlanningQueries.evaluate(c, func() -> EnemyIntentAction: return _choose(c, u, p, diagnostics))


static func _choose(c: BattleController, u: BattleUnitState, p: EnemyIntentPlan, diagnostics: Dictionary) -> EnemyIntentAction:
	var special := ChapterOneIntentSchemeCatalog.find(p.scheme_id)
	if special != null:
		return _choose_special(c, u, p, special, diagnostics)
	var needed := 0
	for d in p.declarations + [p.fallback_declaration]:
		if d != null and d.mode != EnemyIntentDeclaration.Mode.WAIT:
			needed += 1
	# 全部观望也可以接敌：当回合没有合法攻击不等于后续回合也应原地等待。
	if not u.can_start_voluntary_movement() or not u.can_use_action_category(CardEnums.ActionCategory.MOVE, {"controller": c}):
		return null
	var profile := EnemyIntentPlanner._get_profile(u)
	var search := EnemyPositionSearch.new(c, u, u.enemy_state.intent_serial, profile, p)
	if needed == 0 and not EnemyEngagementRules.enabled(u, p, search.reference_distance(u.cell)):
		diagnostics.merge(search.stats(), true)
		diagnostics["reason"] = &"wait_in_position"
		return null # 观望只在需要接敌时移动；进入射程后不能误用受阻前压贴脸。
	var baseline := _score(c, u, p, u.cell, 0, search)
	var baseline_attack := bool(search.evaluation.attack)
	var reserve_ap := int(search.evaluation.reserve_ap)
	var baseline_complete := int(search.stats().skipped_checks) == 0
	if baseline_complete and search.evaluation.completed == needed and search.reference_distance(u.cell) == maxi(1, u.get_attack_range()):
		diagnostics.merge(search.stats(), true)
		diagnostics["reason"] = &"current_satisfactory"
		return null
	var best := {"cell": u.cell, "cost": 0, "score": baseline, "attack": bool(search.evaluation.attack), "complete": baseline_complete}
	var attack_candidate: Dictionary = best.duplicate() if baseline_complete and best.attack else {}
	var candidates: Array[Vector2i] = []
	if baseline_complete and not search.stats().budget_exhausted:
		candidates = search.candidate_origins(u.current_ap)
	for cell in candidates:
		if cell == u.cell:
			continue
		var cost := search.ensure_cost(cell)
		if search.stats().budget_exhausted:
			break
		if cost < 0 or cost > u.current_ap:
			continue
		var skipped := int(search.stats().skipped_checks)
		var score := _score(c, u, p, cell, cost, search)
		var complete := skipped == int(search.stats().skipped_checks)
		if complete and score > float(best.score):
			best = {"cell": cell, "cost": cost, "score": score, "attack": bool(search.evaluation.attack), "complete": true}
		if complete and search.evaluation.attack and (attack_candidate.is_empty() or score > float(attack_candidate.score)):
			attack_candidate = {"cell": cell, "cost": cost, "score": score}
		if baseline_complete and complete and search.evaluation.attack and score >= baseline + profile.good_position_gain:
			diagnostics.merge(search.stats(), true)
			diagnostics.merge({"reason": &"good_position", "good": true, "score": score}, true)
			return _move(cell, cost, search.path_to(cell))
		if not complete or search.stats().budget_exhausted:
			break
	best["attack_candidate"] = attack_candidate
	best["reserve_ap"] = reserve_ap
	best["may_approach"] = baseline_complete and not baseline_attack and EnemyEngagementRules.enabled(u, p, search.reference_distance(u.cell))
	var fallback := _choose_simple_fallback(c, u, p, search, best)
	diagnostics.merge(search.stats(), true)
	diagnostics.merge({"good": false, "score": best.score, "fallback_strategy": fallback.strategy}, true)
	return _move(fallback.cell, fallback.move_ap, fallback.path) if fallback.found else null

## 组合移动按整套真实手牌证明，保留已公布中心，不把后续冲锋/回撤当普通步行。
static func _choose_special(c: BattleController, u: BattleUnitState, plan: EnemyIntentPlan, definition: EnemySchemeDefinition, diagnostics: Dictionary) -> EnemyIntentAction:
	if not u.can_start_voluntary_movement() or not u.can_use_action_category(CardEnums.ActionCategory.MOVE, {"controller": c}):
		return null
	var movement := EnemyMovementCosts.new(c, u)
	for i in range(definition.steps.size()):
		definition.steps[i].budget = maxi(0, plan.get_slot_cap(i) - (plan.primary_ap_reductions[i] if i < plan.primary_ap_reductions.size() else 0))
	var best_cell := u.cell
	var best_cost := 0
	var best_score := -INF
	var origins: Array[Vector2i] = [u.cell]
	origins.append_array(movement.reachable_cells(u.current_ap))
	for origin in origins:
		var cost := 0 if origin == u.cell else movement.get_ap_cost(origin)
		if definition.scheme_id == &"hunter_pull_followup" and not SunkenHuntCoordination.get_pending_area(c, u).is_empty():
			var actions := EnemyGenericIntentRules.actions(c, u, plan.declarations[0], mini(definition.steps[0].budget, u.current_ap - cost), origin)
			for action in actions:
				var score := action.score - cost * 10.0 - landing_damage(c, u, origin) * 3.0
				if score > best_score:
					best_cell = origin
					best_cost = cost
					best_score = score
			continue
		var proof := EnemySpecialSchemeProof.prove(c, u, definition, u.current_ap - cost, movement, origin, plan.declarations)
		# 回合中资源／手牌变化不应让可执行的前段也被放弃；只评估，不改公开声明。
		var quality := EnemySpecialSchemeProof.partial_score(c, u, plan, u.current_ap - cost, origin) if proof.is_empty() else 100000.0 + float(proof.quality)
		var score := quality - cost * 10.0 - landing_damage(c, u, origin) * 3.0
		if score > best_score:
			best_cell = origin
			best_cost = cost
			best_score = score
	diagnostics["reason"] = &"special_scheme"
	if best_score == -INF and EnemyEngagementRules.enabled(u, plan, EnemyTendencyRules.nearest_distance(c, u, u.cell)):
		var approach := EnemyEngagementRules.choose(c, u, movement.reachable_cells(EnemyEngagementRules.MAX_APPROACH_AP), movement.get_ap_cost,
			func(cell: Vector2i) -> int: return EnemyTendencyRules.nearest_distance(c, u, cell))
		if not approach.is_empty():
			diagnostics["reason"] = &"approach"
			return _move(approach.cell, approach.cost, c.get_movement_path(u, approach.cell))
	if best_cell == u.cell:
		return null
	return _move(best_cell, best_cost, c.get_movement_path(u, best_cell))

static func _move(cell: Vector2i, cost: int, path: Array[Vector2i]) -> EnemyIntentAction:
	if path.size() < 2:
		return null
	var a := EnemyIntentAction.new()
	a.kind = EnemyIntentAction.Kind.MOVE
	a.label = "开场移动"
	a.cell = cell
	a.ap_cost = cost
	a.path = path
	return a

static func _score(c: BattleController, u: BattleUnitState, p: EnemyIntentPlan, cell: Vector2i, cost: int, position_search: EnemyPositionSearch = null) -> float:
	if position_search != null:
		position_search.evaluation = {"completed": 0, "attack": false, "reserve_ap": 0}
	var distance := position_search.reference_distance(cell) if position_search != null else EnemyTendencyRules.nearest_distance(c, u, cell)
	var preferred := maxi(1, u.get_attack_range())
	var score := -float(cost) * 1.5 - 4.0 * maxi(0, distance - preferred)
	var ranged := EnemyTendencyRules.distance_style(u) == &"ranged"
	if ranged:
		score -= 3.0 * maxi(0, preferred - distance)
	# 避近是额外的贴身反应，而非再次叠加一整份远程距离惩罚。
	if EnemyTendencyRules.tags(u).has("keep_distance") and distance <= 1:
		score -= 5.0
	score -= landing_damage(c, u, cell)
	var available := maxi(0, u.current_ap - cost)
	var remaining := available
	var spent := 0
	var used := {}
	var tags := PackedStringArray()
	for i in range(p.declarations.size() + 1):
		var is_fallback := i == p.declarations.size()
		var d := p.fallback_declaration if is_fallback else p.declarations[i]
		var cap: int
		var allocated_before: int
		if is_fallback:
			# Unused primary allocations return to the residual pool. Only actual
			# virtual spending prevents a fallback action from using those AP.
			allocated_before = spent
			cap = mini(maxi(0, available - spent), maxi(0, EnemyIntentPlan.MAX_AP_PER_SLOT - p.fallback_ap_reduction))
		else:
			var reduction := p.primary_ap_reductions[i] if i < p.primary_ap_reductions.size() else 0
			cap = mini(remaining, maxi(0, p.get_slot_cap(i) - reduction))
			allocated_before = available - remaining
			remaining -= cap
		if d == null or d.mode == EnemyIntentDeclaration.Mode.WAIT:
			continue
		var skipped := int(position_search.stats().skipped_checks) if position_search != null else 0
		var options := EnemyGenericIntentRules.actions(c, u, d, cap, cell, {"virtual_used_entities": used, "combo_tags": tags, "position_search": position_search})
		if options.is_empty():
			if position_search != null and int(position_search.stats().skipped_checks) > skipped:
				position_search.evaluation.reserve_ap = maxi(position_search.evaluation.reserve_ap, allocated_before + cap)
				spent += cap
			continue
		var action := EnemyTargetSelectionService.select_action(c, u, options)
		spent += action.ap_cost
		if position_search != null:
			position_search.evaluation.completed += 1
			position_search.evaluation.attack = position_search.evaluation.attack or d.category in [2, 6]
			position_search.evaluation.reserve_ap = maxi(position_search.evaluation.reserve_ap, allocated_before + action.ap_cost)
		score += 30.0 + minf(10.0, maxf(0.0, action.score) * 0.1)
		if action.card != null:
			EnemyGenericIntentRules.reserve_hand_cost(u, action.card, used)
		for tag in action.provided_tags:
			if not tags.has(tag):
				tags.append(tag)
	return score

static func landing_damage(c: BattleController, u: BattleUnitState, cell: Vector2i) -> int:
	if u.is_flying():
		return 0
	var damage := 3 if c.surface_state.is_terrain_effective(cell, BattleSurfaceState.Terrain.MAGMA_FISSURE) else 0
	if c.surface_state.get_ground_effect(cell) == BattleSurfaceState.Element.LAVA and not c.druid_element_rules.is_surface_protected(u):
		damage += 3
	return damage

static func _choose_simple_fallback(c: BattleController, u: BattleUnitState, _p: EnemyIntentPlan, search: EnemyPositionSearch, best_checked: Dictionary) -> Dictionary:
	var current := {"found": false, "cell": u.cell, "move_ap": 0, "path": [u.cell], "strategy": &"stay"}
	# 射程外优先采用已证明“移动后付得起攻击”的位置，不再为原地防御锁住全部AP。
	# 没有这样的证据才作最多2 AP的接敌；均复用已确定路径，不扩张搜索或消费随机。
	if best_checked.get("may_approach", false):
		var attack: Dictionary = best_checked.get("attack_candidate", {})
		if not attack.is_empty() and attack.cell != u.cell and attack.cost <= u.current_ap and BattlePathfinder.can_land(c, u, attack.cell):
			return {"found": true, "cell": attack.cell, "move_ap": attack.cost, "path": search.path_to(attack.cell), "strategy": &"engage_attack"}
		var approach := EnemyEngagementRules.choose(c, u, search.known_landings(EnemyEngagementRules.MAX_APPROACH_AP), search.known_cost, search.reference_distance)
		if not approach.is_empty():
			return {"found": true, "cell": approach.cell, "move_ap": approach.cost, "path": search.path_to(approach.cell), "strategy": &"approach"}
		# 无可支付攻击时，接敌分支到此结束；不能再落入旧前压逻辑花完剩余AP。
		return current
	var tags := EnemyTendencyRules.tags(u)
	var ranged := EnemyTendencyRules.distance_style(u) == &"ranged"
	var press := ranged and tags.has("ranged_press")
	var hold := ranged and tags.has("ranged_hold")
	var move_budget := maxi(0, u.current_ap - int(best_checked.get("reserve_ap", 0)))
	var known: Dictionary = best_checked.get("attack_candidate", {}) if press or hold else best_checked
	if not known.is_empty():
		var cell: Vector2i = known.cell
		if cell == u.cell:
			if press or hold:
				return current
		elif int(known.cost) <= move_budget and BattlePathfinder.can_land(c, u, cell):
			return {"found": true, "cell": cell, "move_ap": known.cost, "path": search.path_to(cell), "strategy": &"best_checked"}
	var cells := search.known_landings(move_budget)
	if press:
		var ranked: Array[Dictionary] = []
		var distance := search.reference_distance(u.cell)
		for cell in cells:
			var next_distance := search.reference_distance(cell)
			if next_distance < distance and BattlePathfinder.can_land(c, u, cell):
				ranked.append({"cell": cell, "distance": next_distance, "cost": search.known_cost(cell), "damage": landing_damage(c, u, cell)})
		ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			for key in ["distance", "cost", "damage"]:
				if a[key] != b[key]:
					return a[key] < b[key]
			return a.cell.y < b.cell.y if a.cell.y != b.cell.y else a.cell.x < b.cell.x)
		if not ranked.is_empty():
			var pick := ranked[0]
			return {"found": true, "cell": pick.cell, "move_ap": pick.cost, "path": search.path_to(pick.cell), "strategy": &"press"}
	elif hold:
		var anchors := c.map_data.hold_positions.duplicate()
		for anchor in anchors:
			if anchor.cell == u.cell:
				current.strategy = &"hold"
				return current
		anchors.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var da := BattleHexGrid.distance(u.cell, a.cell)
			var db := BattleHexGrid.distance(u.cell, b.cell)
			return da < db if da != db else str(a.id) < str(b.id))
		var available: Array[Dictionary] = []
		for anchor in anchors.slice(0, maxi(0, EnemyIntentPlanner._get_profile(u).hold_candidate_limit)):
			if cells.has(anchor.cell) and BattlePathfinder.can_land(c, u, anchor.cell):
				available.append(anchor)
		available.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var ca := search.known_cost(a.cell)
			var cb := search.known_cost(b.cell)
			return ca < cb if ca != cb else str(a.id) < str(b.id))
		if not available.is_empty():
			var cell: Vector2i = available[0].cell
			return {"found": true, "cell": cell, "move_ap": search.known_cost(cell), "path": search.path_to(cell), "strategy": &"hold"}
	return current
