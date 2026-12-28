extends Node

var failures := 0

func _ready() -> void:
	_test_far_defense(false)
	_test_far_defense(true)
	_test_waiting_approaches(false)
	_test_waiting_approaches(true)
	_test_existing_attack()
	_test_move_into_attack()
	_test_exceptions()
	_test_detour_cap()
	print("ENEMY_ENGAGEMENT: %s" % ("PASS" if failures == 0 else "FAIL"))
	get_tree().quit(failures)

func _fixture(ranged: bool = false) -> BattleController:
	var c := EnemyReworkFixture.create([&"bandit_bow" if ranged else &"bandit_blade"])
	c.enemy_units[0].set_hex_cell(Vector2i(1, 4), c.map_data)
	c.player_units[0].set_hex_cell(Vector2i(9, 4), c.map_data)
	c.player_units.assign([c.player_units[0]])
	c.units.assign([c.player_units[0], c.enemy_units[0]])
	return c

func _plan(u: BattleUnitState, defending: bool = false) -> EnemyIntentPlan:
	var p := EnemyIntentPlan.new()
	p.configure(PackedInt32Array([1, 1] if defending else [-1, -1]), 1 if defending else -1, 1)
	u.enemy_state.intent_plan = p
	u.hand.clear()
	if defending:
		for i in range(3):
			u.hand.append(CardRegistry.get_card(CardIds.ENEMY_PARRY))
	return p

func _test_far_defense(ranged: bool) -> void:
	var c := _fixture(ranged)
	var u := c.enemy_units[0]
	var p := _plan(u, true)
	var before := [u.cell, u.current_ap, c.rng.state, u.hand.size(), EnemyIntentPresentation.compact(p)]
	var trace := {}
	var move := EnemyOpeningMovementPlanner.choose(c, u, p, trace)
	_check(move != null and trace.get("fallback_strategy") == &"approach", "far defense chooses approach")
	_check(before == [u.cell, u.current_ap, c.rng.state, u.hand.size(), EnemyIntentPresentation.compact(p)], "decision is read-only and consumes no RNG")
	_check(trace.path_expansions <= 64 and trace.legality_checks <= 12, "approach keeps bounded search")
	if move == null:
		return
	_check(move.ap_cost == u.required_dash_ap(c._get_path_movement_cost(u, move.path), c.config) and move.ap_cost in [0, 2] and BattleCardPathMovement.is_path_valid(c, u, move.path), "approach pays only when it needs to dash")
	var ap := u.current_ap
	_check(c.move_unit_along_path(u, move.path) and u.current_ap == ap - move.ap_cost, "movement spends actual AP")
	p.prepare_execution(u.current_ap, true)
	var d := p.get_current_declaration()
	_check(d != null and EnemyBehaviorRules.resolve(c, u, d, mini(u.current_ap, p.get_current_budget())).action != null, "remaining AP still permits declared defense")

func _test_waiting_approaches(ranged: bool) -> void:
	var c := _fixture(ranged)
	var u := c.enemy_units[0]
	var p := _plan(u)
	var target := c.player_units[0]
	for i in range(7):
		u.start_turn(c.config)
		var before := c.map_data.get_distance(u.cell, target.cell)
		var move := EnemyOpeningMovementPlanner.choose(c, u, p)
		if before <= u.get_attack_range():
			_check(move == null, "waiting stops closing once in range")
			break
		_check(move != null, "waiting outside range advances")
		if move == null:
			return
		_check(c.move_unit_along_path(u, move.path), "waiting move executes")
		_check(c.map_data.get_distance(u.cell, target.cell) < before, "each turn closes distance")
	_check(c.map_data.get_distance(u.cell, target.cell) == u.get_attack_range(), "melee/ranged reaches appropriate distance")

func _test_existing_attack() -> void:
	var c := _fixture(true)
	var u := c.enemy_units[0]
	c.player_units[0].set_hex_cell(Vector2i(5, 4), c.map_data)
	u.enemy_state.enemy_data.behavior_pool = ["basic_attack"]
	var p := EnemyIntentPlan.new()
	p.configure(PackedInt32Array([2, 2]), -1, 1)
	u.enemy_state.intent_plan = p
	u.hand.clear()
	_check(EnemyOpeningMovementPlanner.choose(c, u, p) == null, "available ranged attacks do not spend AP approaching")
	p = _plan(u)
	c.player_units[0].set_hex_cell(Vector2i(3, 4), c.map_data)
	_check(EnemyOpeningMovementPlanner.choose(c, u, p) == null, "waiting ranged unit already inside range does not rush adjacent")

func _test_exceptions() -> void:
	var c := _fixture(true)
	var u := c.enemy_units[0]
	var p := _plan(u)
	u.enemy_state.enemy_data.intent_tags = ["balanced", "ranged_hold"]
	_check(not EnemyEngagementRules.enabled(u, p, 8) and EnemyOpeningMovementPlanner.choose(c, u, p) == null, "explicit hold style remains stationary")
	u.enemy_state.enemy_data.intent_tags = ["balanced"]
	p.declarations[0].target_visibility = EnemyIntentDeclaration.TargetVisibility.EXPLICIT
	_check(not EnemyEngagementRules.enabled(u, p, 8), "explicit target promise is not overridden")
	p.declarations[0].target_visibility = EnemyIntentDeclaration.TargetVisibility.IMPLICIT
	u.current_ap = 1
	var move := EnemyOpeningMovementPlanner.choose(c, u, p)
	_check(move != null and move.ap_cost <= 1, "low AP never borrows movement resources")
	u.current_ap = 0
	move = EnemyOpeningMovementPlanner.choose(c, u, p)
	_check(move != null and move.ap_cost == 0, "zero AP can still walk")
	u.movement_spent = u.get_move_distance(c.config)
	_check(EnemyOpeningMovementPlanner.choose(c, u, p) == null, "zero AP cannot dash after exhausting movement")
	u.current_ap = 4
	c.player_units[0].set_current_health(0)
	_check(EnemyOpeningMovementPlanner.choose(c, u, p) == null, "no hostile target means no purposeless move")

func _test_move_into_attack() -> void:
	var c := _fixture()
	var u := c.enemy_units[0]
	c.config = c.config.duplicate() as BattleConfig
	# 速度 2 可以疾跑再走 1 格，正好进入近战范围并留下 2 AP 攻击。
	c.config.base_movement = 2
	c.config.agility_per_move_cell = 0
	c.player_units[0].set_hex_cell(Vector2i(5, 4), c.map_data)
	var p := _plan(u, true)
	p.configure(PackedInt32Array([2, 1]), 1, 1)
	u.hand.append(CardRegistry.get_card(CardIds.ENEMY_STRIKE_MELEE))
	var trace := {}
	var move := EnemyOpeningMovementPlanner.choose(c, u, p, trace)
	_check(move != null, "attack approach is not blocked by defensive AP reservation")
	_check(trace.get("fallback_strategy") == &"engage_attack", "proved attack beats preserving stationary defense")
	if move == null:
		return
	_check(c.move_unit_along_path(u, move.path), "attack approach executes")
	p.prepare_execution(u.current_ap, true)
	var d := p.get_current_declaration()
	var action: EnemyIntentAction = EnemyBehaviorRules.resolve(c, u, d, mini(u.current_ap, p.get_current_budget())).action
	_check(action != null and action.targets.has(c.player_units[0]), "approach leaves a real payable attack against target")

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("ENEMY_ENGAGEMENT: FAIL " + label)

# 前两步只能绕障、尚未缩短距离时，不能借旧前压兜底花费全部4 AP。
func _test_detour_cap() -> void:
	var c := _fixture(true)
	var u := c.enemy_units[0]
	var p := _plan(u)
	c.config = c.config.duplicate() as BattleConfig
	c.config.base_movement = 1
	c.config.agility_per_move_cell = 0
	c.map_data.layout_rows = PackedStringArray(["###########", "#.#######.#", "#.#######.#", "#.........#", "###########"])
	c.map_data.rebuild_layout_geometry()
	c.surface_state.setup(c.map_data)
	u.set_hex_cell(Vector2i(1, 1), c.map_data)
	c.player_units[0].set_hex_cell(Vector2i(9, 1), c.map_data)
	var before := u.current_ap
	var move := EnemyOpeningMovementPlanner.choose(c, u, p)
	_check(move == null or move.ap_cost <= 2, "detour never bypasses two AP approach cap")
	_check(u.current_ap == before, "detour evaluation does not change actual AP")
