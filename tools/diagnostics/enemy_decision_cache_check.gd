extends Node

## 比较共享算法的缓存／原始查询，并验证作用域不越过执行边界。不做性能抽样。
class RawQueries extends BattlePlanningQueries:
	func path(c: BattleController, u: BattleUnitState, origin: Vector2i, destination: Vector2i, steps: int) -> Array[Vector2i]:
		return BattleCardPathMovement._query_path_uncached(c, u, origin, destination, steps)
	func landing_cells(_kind: StringName, _context: Dictionary, _targets: Array, _parameter: int, collect: Callable) -> Array[Vector2i]:
		return collect.call()

var failures := 0
var checks := 0

func _ready() -> void:
	_test_paths()
	_test_landing_keys_and_lifetime()
	_test_real_landings()
	_test_decisions()
	_test_fresh_execution()
	print("ENEMY_DECISION_CACHE: %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + message)

func _fixture(id: StringName = &"bandit_blade") -> BattleController:
	var c := EnemyReworkFixture.create([id])
	c.player_units.assign([c.player_units[0]])
	c.units.assign([c.player_units[0], c.enemy_units[0]])
	c.map_data.grid_columns = 6
	c.map_data.grid_rows = 6
	c.enemy_units[0].set_hex_cell(Vector2i(1, 3), c.map_data)
	c.player_units[0].set_hex_cell(Vector2i(3, 3), c.map_data)
	c.rng.seed = 424242
	for unit in c.units:
		unit.ensure_initialized(c.config, c.rng)
	return c

func _test_paths() -> void:
	var c := _fixture()
	var u := c.enemy_units[0]
	for mode in 3:
		if mode == 1:
			c.surface_state.create_advanced_surface(Vector2i(2, 3), BattleSurfaceState.Element.ICE, 1)
		elif mode == 2:
			var druid := (load("res://resources/characters/battle_druid_state.tres") as CharacterState).duplicate(true) as CharacterState
			u.setup_player(u.unit_id, druid, c.config.default_token_radius)
			u.is_deployed = true
			u.set_hex_cell(Vector2i(1, 3), c.map_data)
			c.enemy_units.erase(u)
			c.player_units.append(u)
			u.character_state.weapon_equipment = load("res://resources/items/druid_rise_eagle.tres") as EquipmentData
			u.druid_transformed = true
			u.equipment_runtime_states.clear()
			c.map_data.layout_rows = PackedStringArray(["......", "......", ".~.#..", "......", "......", "......"])
			_check(u.is_flying(), "path fixture exercises flight")
		var cache := BattlePlanningQueries.new()
		var rng_before := c.rng.state
		var destinations := c.map_data.get_all_cells()
		destinations.reverse() # Resume searches in a different goal order than grid order.
		destinations.append(Vector2i(-1, -1))
		for cell in destinations:
			for steps in [0, 2, 7]:
				var raw := BattleCardPathMovement._query_path_uncached(c, u, u.cell, cell, steps)
				var cached := cache.path(c, u, u.cell, cell, steps)
				_check(raw == cached, "exact path/empty result, mode=%d destination=%s budget=%d" % [mode, cell, steps])
		_check(cache.stats().path_searches == 1, "one deterministic search serves every destination and budget")
		_check(c.rng.state == rng_before and u.cell == Vector2i(1, 3), "path query preserves RNG and position")
		var first := cache.path(c, u, u.cell, Vector2i(0, 3), 2)
		first.clear()
		_check(not cache.path(c, u, u.cell, Vector2i(0, 3), 2).is_empty(), "returned paths cannot corrupt search results")
	# Unit identity and hypothetical origin are separate search keys.
	var cache := BattlePlanningQueries.new()
	cache.path(c, u, u.cell, Vector2i(0, 3), 2)
	cache.path(c, u, Vector2i(1, 2), Vector2i(0, 3), 2)
	cache.path(c, c.player_units[0], Vector2i(3, 3), Vector2i(4, 3), 2)
	_check(cache.stats().path_searches == 3, "different units and projected origins do not share a search")

func _test_landing_keys_and_lifetime() -> void:
	var c := _fixture()
	var counter := {"calls": 0}
	var collect := func() -> Array[Vector2i]:
		counter.calls += 1
		return [Vector2i(2, 2)]
	var context := {"controller": c, "user": c.enemy_units[0], "targeting_origin": Vector2i(1, 3), "projected_target_cells": {1: Vector2i(3, 3)}}
	var observed: WeakRef = BattlePlanningQueries.evaluate(c, func() -> WeakRef:
		var cache := c.planning_queries
		var cells := cache.landing_cells(&"test", context, [c.player_units[0]], 2, collect)
		cells.clear()
		var selected := context.duplicate(true)
		selected.landing_cell = Vector2i(2, 2)
		_check(cache.landing_cells(&"test", selected, [c.player_units[0]], 2, collect) == [Vector2i(2, 2)] and counter.calls == 1, "selected landing reuses copied ordered candidates")
		selected.projected_target_cells[1] = Vector2i(4, 3)
		cache.landing_cells(&"test", selected, [c.player_units[0]], 2, collect)
		selected.equipment_slot = "offhand"
		cache.landing_cells(&"test", selected, [c.player_units[0]], 2, collect)
		cache.landing_cells(&"test", selected, [c.player_units[0]], 3, collect)
		_check(counter.calls == 4, "projection, weapon slot and movement parameter separate landing keys")
		BattlePlanningQueries.evaluate(c, func() -> void: _check(c.planning_queries == cache, "nested readonly queries reuse their owner scope"))
		var empty_count := {"calls": 0}
		var empty := func() -> Array[Vector2i]:
			empty_count.calls += 1
			return []
		cache.landing_cells(&"empty", {}, [], 0, empty)
		cache.landing_cells(&"empty", {}, [], 0, empty)
		_check(empty_count.calls == 1, "empty landing result is cached")
		return weakref(cache))
	_check(c.planning_queries == null and observed.get_ref() == null, "scope leaves no cache or controller/search reference cycle")

func _test_real_landings() -> void:
	for id in [CardIds.ENEMY_CH1_CHARGE, CardIds.ENEMY_RETREAT_SHOT]:
		var c := _fixture(&"bandit_bow" if id == CardIds.ENEMY_RETREAT_SHOT else &"bandit_blade")
		var u := c.enemy_units[0]
		var card := CardRegistry.get_card(id)
		u.hand.assign([card])
		var before := [u.cell, u.current_ap, u.hand.duplicate(), c.rng.state]
		var context := {"controller": c, "user": u, "card": card, "targeting_origin": u.cell}
		var raw := EnemyIntentPlanner.get_target_configurations(c, u, card, context)
		var cached: Array = BattlePlanningQueries.evaluate(c, func() -> Array:
			return EnemyIntentPlanner.get_target_configurations(c, u, card, context))
		_check(not raw.is_empty() and _choices(raw) == _choices(cached), "real landing candidates and order unchanged: %s" % id)
		_check(before == [u.cell, u.current_ap, u.hand.duplicate(), c.rng.state], "candidate collection is read-only: %s" % id)
		_check(c.planning_queries == null, "candidate cache discarded: %s" % id)

func _choices(choices: Array) -> Array:
	var result: Array = []
	for choice in choices:
		var targets: Array = []
		for target in choice.targets:
			targets.append(target.unit_id if target is BattleUnitState else target)
		result.append([targets, choice.context])
	return result

func _test_decisions() -> void:
	for id in [&"bandit_blade", &"bandit_bow"]:
		var results: Array = []
		for raw in [true, false]:
			var c := _fixture(id)
			var u := c.enemy_units[0]
			if raw:
				c.planning_queries = RawQueries.new()
			var plan := EnemyIntentPlanner.build_plan(c, u, 1)
			u.enemy_state.intent_plan = plan
			var signature: Array = [plan.scheme_id, plan.primary_intents, plan.primary_budget_caps, plan.fallback_declaration == null]
			for d in plan.declarations:
				signature.append(_declaration(d))
			var rng_after_plan := c.rng.state
			var movement := BattlePlanningQueries.evaluate(c, func() -> EnemyIntentAction:
				return EnemyMovePosition.opening(c, u, plan.move)) as EnemyIntentAction
			var action := EnemyMoveExecutor._select_action(c, u, plan.declarations[0])
			results.append([signature, _action(u, movement), _action(u, action), rng_after_plan, c.rng.state])
			_check(c.rng.state == rng_after_plan, "opening/action query does not consume RNG")
			if not raw:
				_check(c.planning_queries == null, "every production AI boundary clears scope before returning")
			c.planning_queries = null
		_check(results[0] == results[1], "fixed-seed declarations, card entity, target, movement, costs, scores and RNG match: %s" % id)

func _declaration(d: EnemyIntentDeclaration) -> Array:
	return [d.mode, d.category, d.card_id, d.attack_mode, d.any_card, d.target_visibility, d.target_kind, d.target_source, d.inherit_slot, d.target_ids, d.target_cells, d.planned_action_count]

func _action(u: BattleUnitState, a: EnemyIntentAction) -> Array:
	if a == null:
		return []
	return [a.kind, a.card.card_id if a.card != null else &"", u.hand.find(a.card), _choices([{"targets": a.targets, "context": a.play_context}]), a.cell, a.path, a.ap_cost, a.score, a.evaluation_origin, a.provided_tags]

func _charge_candidates(c: BattleController) -> Array:
	var u := c.enemy_units[0]
	return BattlePlanningQueries.evaluate(c, func() -> Array: return EnemyIntentPlanner.get_target_configurations(c, u, u.hand[0]))

func _test_fresh_execution() -> void:
	var c := _fixture()
	var u := c.enemy_units[0]
	var target := c.player_units[0]
	u.hand.assign([CardRegistry.get_card(CardIds.ENEMY_CH1_CHARGE)])
	var choices := _charge_candidates(c)
	_check(not choices.is_empty(), "execution test has a legal cached candidate")
	if choices.is_empty():
		return
	var action := EnemyIntentAction.new()
	action.card = u.hand[0]
	action.targets = choices[0].targets
	action.play_context = choices[0].context
	var behavior := TacticalEnemyBehavior.new()
	var ap := u.current_ap
	var hp := target.get_current_health()
	var landing: Vector2i = action.play_context.landing_cell
	var old_cell := target.cell
	target.set_hex_cell(landing, c.map_data)
	_check(not behavior._execute_action(c, u, action), "occupied planned landing is rejected by live execution check")
	_check(not _choices(_charge_candidates(c)).has([ [target.unit_id], action.play_context ]), "next decision recomputes occupied landings")
	target.set_hex_cell(old_cell, c.map_data)
	u.current_ap = 0
	_check(not behavior._execute_action(c, u, action), "AP lost after planning prevents execution")
	u.current_ap = ap
	u.hand.clear()
	_check(not behavior._execute_action(c, u, action), "card removed after planning prevents execution")
	u.hand.append(action.card)
	target.set_current_health(0)
	_check(not behavior._execute_action(c, u, action) and _charge_candidates(c).is_empty(), "dead target invalidates execution and fresh candidates")
	target.set_current_health(hp)
	_check(u.current_ap == ap and u.cell == Vector2i(1, 3) and c.planning_queries == null, "failed stale actions do not pay or move, cache remains absent")
	var destination := Vector2i(2, 3)
	var before: Array = BattlePlanningQueries.evaluate(c, func() -> Array: return BattleCardPathMovement.query_path(c, u, u.cell, destination, 1))
	target.set_hex_cell(destination, c.map_data)
	var after: Array = BattlePlanningQueries.evaluate(c, func() -> Array: return BattleCardPathMovement.query_path(c, u, u.cell, destination, 1))
	_check(not before.is_empty() and after.is_empty(), "new scope observes occupancy changes")
	target.set_hex_cell(old_cell, c.map_data)
	var root := RangerRootedStatus.new()
	root.stacks = 1
	u.add_status(root)
	after = BattlePlanningQueries.evaluate(c, func() -> Array: return BattleCardPathMovement.query_path(c, u, u.cell, destination, 1))
	_check(after.is_empty(), "new scope observes movement-blocking status")
	root.stacks = 0
	u.remove_expired_statuses()
	after = BattlePlanningQueries.evaluate(c, func() -> Array: return BattleCardPathMovement.query_path(c, u, u.cell, destination, 1))
	_check(after == before, "removed status restores original path in new scope")
