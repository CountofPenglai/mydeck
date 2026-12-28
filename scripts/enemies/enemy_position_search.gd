extends RefCounted
class_name EnemyPositionSearch

# Decision-local geometry evidence. Unknown checks and tentative routes never
# become negative evidence; fallbacks can only read already settled landings.
var _c: BattleController
var _u: BattleUnitState
var _profile: EnemyAIProfile
var _serial: int
var _search: BattlePathfinder.Search
var _costs: EnemyMovementCosts
var _cache := {}
var _reference_targets: Array = []
var _reference_ranges: Array[int] = []
var _counts := {"generated_candidates": 0, "legality_checks": 0, "skipped_checks": 0, "path_expansions": 0, "budget_exhausted": false, "exhaustive": false, "reason": &"partial"}
var evaluation := {"completed": 0, "attack": false}

func _init(c: BattleController, u: BattleUnitState, serial: int, profile: EnemyAIProfile, plan: EnemyIntentPlan = null) -> void:
	_c = c
	_u = u
	_serial = serial
	_profile = profile
	var active_plan := plan if plan != null else u.enemy_state.intent_plan
	_reference_targets = _select_reference_targets(active_plan)
	_reference_ranges = _select_reference_ranges(active_plan)
	_costs = EnemyMovementCosts.new(c, u, false)
	_costs.include_settled_costs(u, c.config, {u.cell: 0})
	_search = BattlePathfinder.create_search(c.map_data, c.surface_state, u.cell,
		func(cell: Vector2i) -> bool: return BattlePathfinder.can_traverse(c, u, cell),
		c.druid_element_rules.is_surface_protected(u), false, u.is_flying(), u.is_aquatic(), u)

func candidate_origins(_move_ap_budget: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = [_u.cell]
	_counts.generated_candidates = 1
	# Only target-centered rings are generated, never every map cell.
	var rings: Array[Array] = []
	for target in _reference_targets:
		for radius in _reference_ranges:
			var ring: Array[Vector2i] = []
			var center := BattleHexGrid.offset_to_axial(_target_cell(target))
			var axial := center + BattleHexGrid.AXIAL_DIRECTIONS[4] * radius
			for direction in BattleHexGrid.AXIAL_DIRECTIONS:
				for step in range(radius):
					ring.append(BattleHexGrid.axial_to_offset(axial))
					axial += direction
			var nearest := 0
			for i in range(1, ring.size()):
				if BattleHexGrid.distance(ring[i], _u.cell) < BattleHexGrid.distance(ring[nearest], _u.cell):
					nearest = i
			var ordered: Array = []
			for i in range(ring.size()):
				var offset := (i + 1) / 2 * (1 if i % 2 == 1 else -1)
				if posmod(_u.unit_id + _serial, 2) == 1:
					offset = -offset
				ordered.append(ring[posmod(nearest + offset, ring.size())])
			rings.append(ordered)
	var cursor := 0
	while not rings.is_empty() and _counts.generated_candidates < maxi(1, _profile.max_generated_candidates):
		var attempted := false
		for ring in rings:
			if cursor >= ring.size():
				continue
			attempted = true
			_counts.generated_candidates += 1 # duplicates/outside/blocked still cost an attempt
			var cell: Vector2i = ring[cursor]
			if not result.has(cell) and BattlePathfinder.can_land(_c, _u, cell):
				result.append(cell)
			if _counts.generated_candidates >= maxi(1, _profile.max_generated_candidates):
				break
		if not attempted:
			break
		cursor += 1
	return result

# Range hints only select geometry to inspect, never prove action legality.
# Cap distinct radii as well as the shared candidate-attempt budget.
func _select_reference_ranges(plan: EnemyIntentPlan) -> Array[int]:
	var result: Array[int] = []
	var basic := false
	var pool := _u.enemy_state.enemy_data.behavior_pool
	if plan != null:
		for d: EnemyIntentDeclaration in plan.declarations + [plan.fallback_declaration]:
			if d == null or d.mode == EnemyIntentDeclaration.Mode.WAIT or d.category not in [2, 6]:
				continue
			basic = basic or (d.mode == EnemyIntentDeclaration.Mode.NORMAL and pool.has("basic_attack"))
			for card in _u.hand:
				if card == null or (pool.has("basic_attack") and pool.size() == 1):
					continue
				if d.mode == EnemyIntentDeclaration.Mode.CORE and card.card_id != d.card_id:
					continue
				if _c.get_card_ap_cost(_u, card) > _u.current_ap:
					continue
				var entry := EnemyIntentPlanner._find_pool_entry(_u, card)
				if entry == null:
					entry = EnemyTacticalCardCatalog.create_entry(card)
				if entry.get_intent_rating(d.category) == null:
					continue
				var slot := card.resolve_equipment_slot({"controller": _c, "user": _u, "card": card})
				var radius := clampi(card.get_effective_range(_u, slot), 1, 24)
				if not result.has(radius):
					result.append(radius)
				if result.size() == 3:
					return result
	var weapon_range := clampi(_u.get_attack_range(), 1, 24)
	if result.is_empty() or (basic and not result.has(weapon_range)):
		result.append(weapon_range)
	return result

func _select_reference_targets(plan: EnemyIntentPlan) -> Array:
	var hostiles: Array = _c.get_hostile_target_candidates(_u)
	hostiles.sort_custom(func(a: Variant, b: Variant) -> bool:
		var da := BattleHexGrid.distance(_u.cell, a.cell)
		var db := BattleHexGrid.distance(_u.cell, b.cell)
		return da < db if da != db else _target_key(a) < _target_key(b))
	var result: Array = []
	var constrained := false
	var free_target := false
	if plan != null:
		for d: EnemyIntentDeclaration in plan.declarations + [plan.fallback_declaration]:
			if d == null or d.mode == EnemyIntentDeclaration.Mode.WAIT or d.category not in [2, 6]:
				continue
			if d.target_visibility != EnemyIntentDeclaration.TargetVisibility.EXPLICIT and d.target_source != EnemyIntentDeclaration.TargetSource.PREVIOUS_ACTUAL:
				free_target = true
				continue
			constrained = true
			var ids := d.target_ids
			var cells := d.target_cells
			if d.target_source == EnemyIntentDeclaration.TargetSource.PREVIOUS_ACTUAL:
				if d.inherit_slot < 0 or d.inherit_slot >= plan.declarations.size():
					continue
				var previous := plan.declarations[d.inherit_slot]
				if previous.completed_action_count == 0:
					continue
				ids = previous.actual_target_ids
				cells = previous.actual_target_cells
			var committed: Array = []
			if d.target_kind == EnemyIntentDeclaration.TargetKind.AREA:
				committed.assign(cells)
			else:
				for id in ids:
					for target in hostiles:
						if (target.unit_id if target is BattleUnitState else target.object_id) == id:
							committed.append(target)
							break
			if EnemyIntentTargetRules.matches(d, committed, plan):
				for target in committed:
					if not result.has(target):
						result.append(target)
	# Promises get the limited reference slots first; unrestricted declarations
	# may use remaining slots. An unresolved promise never substitutes a decoy.
	if free_target or not constrained:
		for target in hostiles:
			if not result.has(target):
				result.append(target)
	return result.slice(0, maxi(0, _profile.max_reference_targets))

func reference_distance(cell: Vector2i) -> int:
	var result := 999
	for target in _reference_targets:
		result = mini(result, BattleHexGrid.distance(cell, _target_cell(target)))
	return result

func _target_cell(target: Variant) -> Vector2i:
	return target if target is Vector2i else target.cell

func ensure_cost(cell: Vector2i) -> int:
	if _costs.get_ap_cost(cell) >= 0:
		return _costs.get_ap_cost(cell)
	var remaining := maxi(0, _profile.max_path_expansions - int(_counts.path_expansions))
	_counts.path_expansions += _search.advance(remaining, -1, cell)
	var settled := {}
	for known in _search.settled_cells():
		if BattlePathfinder.can_land(_c, _u, known):
			settled[known] = _search.cost_to(known)
	_costs.include_settled_costs(_u, _c.config, settled)
	if not _search.is_exhausted() and _counts.path_expansions >= _profile.max_path_expansions:
		_counts.budget_exhausted = true
		_counts.reason = &"path_budget"
	return _costs.get_ap_cost(cell)

func known_landings(move_ap_budget: int) -> Array[Vector2i]:
	return _costs.reachable_cells(move_ap_budget)

func known_cost(cell: Vector2i) -> int:
	return _costs.get_ap_cost(cell)

func path_to(cell: Vector2i) -> Array[Vector2i]:
	return [_u.cell] if cell == _u.cell else _search.path_to(cell)

func stats() -> Dictionary:
	return _counts.duplicate()

func check_basic(target: Variant, origin: Vector2i) -> Dictionary:
	# Projection handles multi-body targets, range modifiers and hypothetical origin.
	if target is BattleUnitState and BattleTargetProjection.distance(_c, _u, target, origin, {"controller": _c, "equipment_slot": ""}) > BattleTargetProjection.attack_range(_c, _u, target.cell, "", origin, target):
		return {"checked": true, "legal": false}
	var key := "basic:normal:primary:%s:%s" % [origin, _target_key(target)]
	return _checked(key, func() -> bool: return _c.can_basic_attack_target(_u, target, origin))

func check_card(card: CardData, targets: Array, origin: Vector2i) -> Dictionary:
	var context := {"controller": _c, "user": _u, "card": card, "targeting_origin": origin, "play_mode": CardEnums.CardPlayMode.NORMAL}
	var slot := card.resolve_equipment_slot(context)
	context["equipment_slot"] = slot
	context["druid_orientation"] = _c._get_druid_orientation_for_card(_u, card)
	for target in targets:
		if not target is BattleUnitState:
			continue # Area and object effects keep their specialized geometry.
		if not card.is_unit_target_allowed(context, target):
			return {"checked": true, "legal": false}
		if card.effect != null and (card.effect.validates_target_geometry(context) or card.effect is RangerHuntMomentCardEffect):
			continue
		var limit := card.get_effective_range(_u, slot)
		if card.effect != null and card.effect.uses_weapon_target_geometry(context):
			limit += BattleTargetProjection.attack_range(_c, _u, target.cell, slot, origin, target) - _u.get_attack_range(slot, {"controller": _c})
		if BattleTargetProjection.distance(_c, _u, target, origin, {"controller": _c, "equipment_slot": slot, "card": card}) > limit:
			return {"checked": true, "legal": false}
	var keys: Array[String] = []
	for target in targets:
		keys.append(_target_key(target))
	var key := "card:%d:normal:default:%s:%s" % [card.get_instance_id(), origin, keys]
	return _checked(key, func() -> bool: return _c._targets_are_valid(_u, card, targets, false, "", CardEnums.CardPlayMode.NORMAL, {"targeting_origin": origin}))

func _checked(key: String, predicate: Callable) -> Dictionary:
	if _cache.has(key):
		return {"checked": true, "legal": _cache[key]}
	if _counts.legality_checks >= maxi(0, _profile.max_legality_checks):
		_counts.skipped_checks += 1
		_counts.budget_exhausted = true
		_counts.reason = &"legality_budget"
		return {"checked": false, "legal": false}
	_counts.legality_checks += 1
	_cache[key] = bool(predicate.call())
	if _counts.legality_checks >= maxi(0, _profile.max_legality_checks):
		_counts.budget_exhausted = true
		_counts.reason = &"legality_budget"
	return {"checked": true, "legal": _cache[key]}

func _target_key(target: Variant) -> String:
	if target is BattleUnitState:
		return "unit:%d" % target.unit_id
	if target is BattleObjectState:
		return "object:%d" % target.object_id
	return "cell:%s" % str(target)
