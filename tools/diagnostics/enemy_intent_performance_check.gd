extends Node

# 单次制定／开场移动最多搜索一次代价场，不在评估阶段逐格重建路径。
# 本机毫秒数用于前后对照，不作为跨机器的回归阈值。
# 调用真实寻路并计数，避免仅依赖容易随机器负载波动的毫秒阈值。
class MeasuredController extends BattleController:
	var path_calls := 0
	var field_calls := 0
	var path_usec := 0
	var field_usec := 0

	func get_movement_path(unit: BattleUnitState, cell: Vector2i, count_steps_only: bool = false) -> Array[Vector2i]:
		path_calls += 1
		var start := Time.get_ticks_usec()
		var result := super.get_movement_path(unit, cell, count_steps_only)
		path_usec += Time.get_ticks_usec() - start
		return result

	func _get_movement_path_costs(unit: BattleUnitState, step_limit: int = -1) -> Dictionary:
		field_calls += 1
		var start := Time.get_ticks_usec()
		var result := super._get_movement_path_costs(unit, step_limit)
		field_usec += Time.get_ticks_usec() - start
		return result

	func reset_measurements() -> void:
		path_calls = 0
		field_calls = 0
		path_usec = 0
		field_usec = 0

var failures := 0

func _ready() -> void:
	_test_movement_costs()
	_test_opening_refresh()
	for id in [&"hungry_fish", &"phalanx", &"bandit_bow", &"bandit_blade", &"fish_champion"]:
		_test_decision(id, Vector2i(12, 9), 3)
		_test_decision(id, Vector2i(20, 15), 7)
	_sample_batches()
	print("ENEMY_INTENT_PERFORMANCE_DIAG: completed; failures=%d" % failures)
	get_tree().quit(1 if failures else 0)

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + label)

func _test_decision(id: StringName, size: Vector2i, distance: int) -> void:
	var s := (load("res://resources/battle/sample_battle_scenario.tres") as BattleScenario).duplicate(true) as BattleScenario
	s.scene_prototype = null
	s.players = [load("res://resources/characters/battle_warrior_state.tres") as CharacterState]
	s.enemies = [ChapterOneEnemyCatalog.create_enemy(id, 871)]
	s.map_data.grid_columns = size.x
	s.map_data.grid_rows = size.y
	var c := MeasuredController.new()
	c.setup(s)
	var u: BattleUnitState = c.enemy_units[0]
	var player: BattleUnitState = c.player_units[0]
	u.is_deployed = true
	player.is_deployed = true
	u.set_hex_cell(Vector2i(size.x - 3, size.y / 2), c.map_data)
	player.set_hex_cell(Vector2i(size.x - 3 - distance, size.y / 2), c.map_data)
	c.phase = BattleController.Phase.BATTLE
	c.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	c.current_unit = u
	u.current_ap = u.get_max_ap(c.config)
	u.ensure_initialized(c.config, c.rng)
	player.ensure_initialized(c.config, c.rng)
	check(u.hand.is_empty() and u.enemy_state.deck.is_empty() and not u.enemy_state.enemy_data.moves.is_empty(), "no hand or random deck")
	var label := "%s %s distance=%d hand=%d" % [id, size, distance, u.hand.size()]
	var hand := u.hand.duplicate()
	var origin := u.cell
	c.rng.seed = 424242
	c.reset_measurements()
	var start := Time.get_ticks_usec()
	var plan := EnemyIntentPlanner.build_plan(c, u, 1)
	_report(c, label + " plan", start)
	check(c.field_calls <= 1 and c.path_calls == 0, "planning shares one movement cost search: %s %s" % [id, size])
	check(u.hand == hand and u.cell == origin, "planning leaves real hand and cell unchanged")
	var rng_state := c.rng.state
	c.reset_measurements()
	start = Time.get_ticks_usec()
	u.enemy_state.intent_plan = plan
	var move := EnemyMovePosition.opening(c, u, plan.move)
	_report(c, label + " opening", start)
	check(c.field_calls <= 1 and c.path_calls <= 1, "opening evaluation needs no per-cell path search: %s %s" % [id, size])
	check(c.rng.state == rng_state and u.hand == hand and u.cell == origin, "movement query leaves RNG hand and cell unchanged")
	print("DECISION: %s scheme=%s primary=%s move=%s cost=%s" % [label, plan.scheme_id, plan.primary_intents, move.cell if move != null else origin, move.ap_cost if move != null else 0])

func _report(c: MeasuredController, label: String, start: int) -> void:
	print("PERF: %s total_ms=%.3f path_calls=%d path_ms=%.3f field_calls=%d field_ms=%.3f" % [label, (Time.get_ticks_usec() - start) / 1000.0, c.path_calls, c.path_usec / 1000.0, c.field_calls, c.field_usec / 1000.0])

func _test_movement_costs() -> void:
	var script_path := "res://scripts/enemies/enemy_movement_costs.gd"
	if not ResourceLoader.exists(script_path):
		check(false, "decision-local movement costs are available")
		return
	var costs_script: Script = load(script_path)
	var s := (load("res://resources/battle/sample_battle_scenario.tres") as BattleScenario).duplicate(true) as BattleScenario
	s.scene_prototype = null
	var c := MeasuredController.new()
	c.setup(s)
	c.map_data = BattleMapData.new()
	c.map_data.grid_columns = 5
	c.map_data.grid_rows = 1
	c.surface_state.setup(c.map_data)
	c.config = c.config.duplicate(true) as BattleConfig
	c.config.base_movement = 2
	c.config.agility_per_move_cell = 1000
	for unit in c.units:
		unit.is_deployed = false
	var u: BattleUnitState = c.player_units[0]
	u.is_deployed = true
	u.set_hex_cell(Vector2i.ZERO, c.map_data)
	u.current_ap = 5
	u.movement_spent = 0
	c.phase = BattleController.Phase.BATTLE
	c.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	c.current_unit = u
	c.surface_state.set_terrain(Vector2i(1, 0), BattleSurfaceState.Terrain.SHALLOW_WATER)
	c.reset_measurements()
	var costs = costs_script.new(c, u)
	check(costs.get_ap_cost(Vector2i(2, 0)) == 2, "intermediate terrain surcharge requires dash")
	check(costs.reachable_cells(1) == [Vector2i(0, 0), Vector2i(1, 0)], "budget filtering retains map order and terrain cost")
	costs.reachable_cells(5)
	check(c.field_calls == 1 and c.path_calls == 0, "different budgets share a single cost field")
	var before := u.current_ap
	check(c.dash(u) and c.move_unit_to_cell(u, Vector2i(2, 0)) and before - u.current_ap == 2 and u.movement_spent == 3, "batch cost agrees with executed terrain move")
	u.start_turn(c.config)
	u.set_hex_cell(Vector2i.ZERO, c.map_data)
	c.surface_state.clear()
	c.surface_state.create_advanced_surface(Vector2i(1, 0), BattleSurfaceState.Element.ICE, 1)
	costs = costs_script.new(c, u)
	check(costs.get_ap_cost(Vector2i(1, 0)) == 0 and costs.get_ap_cost(Vector2i(2, 0)) == -1, "new decision observes ice stopping traversal")
	c.surface_state.clear()
	var blocker: BattleUnitState = c.enemy_units[0]
	blocker.is_deployed = true
	blocker.set_hex_cell(Vector2i(1, 0), c.map_data)
	costs = costs_script.new(c, u)
	check(costs.get_ap_cost(Vector2i(1, 0)) == -1 and costs.get_ap_cost(Vector2i(2, 0)) == -1, "new decision observes occupied corridor")
	blocker.is_deployed = false
	u.movement_spent = 2
	var discount := NextMoveApDiscountStatus.new()
	discount.discount_amount = 2
	u.add_status(discount)
	costs = costs_script.new(c, u)
	var rng_state := c.rng.state
	check(costs.get_ap_cost(Vector2i(1, 0)) == 0 and costs.reachable_cells(0).has(Vector2i(1, 0)), "zero AP retains discounted reachable cells")
	check(discount.stacks == 1 and c.rng.state == rng_state, "cost lookup consumes no discount or RNG")
	discount.stacks = 0
	costs = costs_script.new(c, u)
	check(costs.get_ap_cost(Vector2i(1, 0)) == 2, "new decision observes changed dash discount")
	u.add_status(RangerMoveSurchargeStatus.new())
	costs = costs_script.new(c, u)
	check(costs.get_ap_cost(Vector2i(1, 0)) == 3, "dash surcharge is included")
	u.is_deployed = false
	var druid: BattleUnitState = c.player_units[2]
	druid.is_deployed = true
	druid.movement_spent = 0
	druid.set_hex_cell(Vector2i.ZERO, c.map_data)
	druid.character_state.weapon_equipment = load("res://resources/items/druid_rise_eagle.tres") as EquipmentData
	druid.druid_transformed = true
	druid.equipment_runtime_states.clear()
	blocker.is_deployed = true
	c.surface_state.create_advanced_surface(Vector2i(1, 0), BattleSurfaceState.Element.ICE, 1)
	costs = costs_script.new(c, druid)
	check(druid.is_flying() and costs.get_ap_cost(Vector2i(1, 0)) == -1 and costs.get_ap_cost(Vector2i(2, 0)) == 0, "flight ignores intermediate obstacle and ice but rejects occupied landing")
	var observer: WeakRef = weakref(costs)
	var context := {"movement_costs": costs}
	var branch := context.duplicate(true)
	costs = null
	context.clear()
	check(observer.get_ref() == branch.movement_costs, "backtracking retains the shared snapshot without deep-copying it")
	branch.clear()
	check(observer.get_ref() == null, "snapshot releases immediately after the last decision branch exits")

func _test_opening_refresh() -> void:
	var s := (load("res://resources/battle/sample_battle_scenario.tres") as BattleScenario).duplicate(true) as BattleScenario
	s.scene_prototype = null
	s.enemies = [ChapterOneEnemyCatalog.create_enemy(&"hungry_fish", 871), ChapterOneEnemyCatalog.create_enemy(&"hungry_fish", 872)]
	var c := MeasuredController.new()
	c.setup(s)
	c.config = c.config.duplicate(true) as BattleConfig
	c.config.base_movement = 1
	c.config.agility_per_move_cell = 1000
	c.config.basic_attack_ap_cost = 2
	c.map_data = BattleMapData.new()
	c.map_data.grid_columns = 5
	c.map_data.grid_rows = 1
	c.surface_state.setup(c.map_data)
	for unit in c.units:
		unit.is_deployed = false
	var u: BattleUnitState = c.enemy_units[0]
	u.is_deployed = true
	u.set_hex_cell(Vector2i.ZERO, c.map_data)
	u.current_ap = 4
	u.movement_spent = 0
	var player: BattleUnitState = c.player_units[0]
	player.is_deployed = true
	player.set_hex_cell(Vector2i(4, 0), c.map_data)
	var move_def := load("res://resources/enemy_moves/fish_spray.tres") as EnemyMoveDefinition
	u.enemy_state.intent_plan = EnemyMovePlanner.commit(c, u, move_def, 1)
	var move := EnemyMovePosition.opening(c, u, move_def)
	check(move != null and move.cell == Vector2i(1, 0) and move.ap_cost == 0, "walk into spray range")
	var blocker: BattleUnitState = c.enemy_units[1]
	blocker.is_deployed = true
	blocker.set_hex_cell(Vector2i(1, 0), c.map_data)
	check(EnemyMovePosition.opening(c, u, move_def) == null, "recheck blocked corridor")
	blocker.is_deployed = false
	u.movement_spent = 1
	move = EnemyMovePosition.opening(c, u, move_def)
	check(move != null and move.cell == Vector2i(1, 0) and move.ap_cost == 2, "recompute dash after walking")


func _sample_batches() -> void:
	var start := Time.get_ticks_usec()
	for sample in 10:
		var tree := BattleTriggerTree.new()
		var batch := tree.begin_batch(&"sample")
		for i in 128:
			tree.add_entry(batch, BattleResolutionEntry.create(Callable(), [], i % 4, i, "sample"))
		tree.seal_batch(batch)
		var previous := 4
		for i in 128:
			var entry := tree.take_next_entry()
			check(entry != null and entry.priority <= previous, "stable descending priority")
			previous = entry.priority
			tree.complete_entry(entry)
		check(not tree.has_pending(), "all 128 entries settled")
	print("TRIGGER_SAMPLE_10x128_MS: %.3f" % ((Time.get_ticks_usec() - start) / 1000.0))
