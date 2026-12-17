extends Node
# Full position enumeration exists only in this diagnostic reference.
class MeasuredController extends BattleController:
	var checks := 0
	var expansions := 0
	func can_basic_attack_target(u: BattleUnitState, target, origin: Vector2i = BattleHexGrid.INVALID_CELL, slot: String = "") -> bool:
		checks += 1
		return super.can_basic_attack_target(u, target, origin, slot)
	func _targets_are_valid(u: BattleUnitState, card: CardData, targets: Array, log_message: bool = true, slot: String = "", mode: int = CardEnums.CardPlayMode.NORMAL, context: Dictionary = {}) -> bool:
		checks += 1
		return super._targets_are_valid(u, card, targets, log_message, slot, mode, context)
	func _get_movement_path_costs(u: BattleUnitState, step_limit: int = -1) -> Dictionary:
		var result := super._get_movement_path_costs(u, step_limit)
		expansions += result.size() # all benchmark units walk; every settled node is a landing
		return result
var failures := 0
var samples: Array[Dictionary] = []
func _ready() -> void:
	# Development smoke check: ten decisions total across both maps and roster sizes.
	# This sample is deliberately too small for optimization claims.
	for id in [&"reef_pass", &"bastion_gate"]:
		for index in range(5):
			var count: int = [1, 3, 6, 1, 3][index]
			_run_sample(id, count, index, index % count)
		await get_tree().process_frame
	if samples.size() != 10:
		failures += 1
	var output := FileAccess.open(DiagnosticArtifacts.path("logs/battle-template-benchmark.json"), FileAccess.WRITE)
	output.store_string(JSON.stringify(samples))
	print("ENEMY_POSITION_SEARCH_BENCHMARK: samples=%d failures=%d" % [samples.size(), failures])
	get_tree().quit(1 if failures else 0)
func _run_sample(id: StringName, count: int, seed_value: int, unit_index: int) -> void:
	var s := (load("res://resources/battle/sample_battle_scenario.tres") as BattleScenario).duplicate(true) as BattleScenario
	s.scene_prototype = null
	s.map_data = BattleMapTemplateService.build(BattleMapTemplateService.get_template(id), seed_value, false)
	s.enemies.clear()
	for i in range(count):
		s.enemies.append(ChapterOneEnemyCatalog.create_enemy(&"bandit_bow", i + 900) if i % 2 == 0 else ChapterTwoEnemyCatalog.create_enemy(&"fortress_crossbow", i + 900))
	s.authored_enemy_spawn_cells.assign(BattleMapTemplateService.plan_spawns(s.map_data, s.get_enemy_states(), seed_value).cells)
	var c := MeasuredController.new()
	c.setup(s)
	for i in range(c.player_units.size()):
		c.deploy_player_unit_at_cell(c.player_units[i], Vector2i(2, 2 + i * 2))
	c.phase = BattleController.Phase.BATTLE
	c.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	for u: BattleUnitState in [c.enemy_units[unit_index]]:
		u.current_ap = u.get_max_ap(c.config)
		c.current_unit = u
		u.hand.clear()
		for i in range(5):
			u.hand.append((load("res://resources/cards/battle_slam.tres") as CardData).duplicate(true))
		var p := EnemyIntentPlan.new()
		p.configure(PackedInt32Array([2, 2]), 1, 1)
		u.enemy_state.intent_plan = p
		var rng_state := c.rng.state
		var trace := {}
		var start := Time.get_ticks_usec()
		var move := EnemyOpeningMovementPlanner.choose(c, u, p, trace)
		var elapsed := Time.get_ticks_usec() - start
		if int(trace.get("path_expansions", 0)) > 64 or int(trace.get("legality_checks", 0)) > 12 or int(trace.get("generated_candidates", 0)) > 24 or c.rng.state != rng_state:
			failures += 1
		if move != null and (not BattleCardPathMovement.is_path_valid(c, u, move.path) or move.ap_cost > u.current_ap):
			failures += 1
		c.checks = 0
		c.expansions = 0
		start = Time.get_ticks_usec()
		var baseline := EnemyOpeningMovementPlanner._score(c, u, p, u.cell, 0)
		var best := baseline
		var best_cell := u.cell
		var best_cost := 0
		var costs := EnemyMovementCosts.new(c, u)
		for cell in costs.reachable_cells(u.current_ap):
			if cell == u.cell:
				continue
			var value := EnemyOpeningMovementPlanner._score(c, u, p, cell, costs.get_ap_cost(cell))
			if value > best:
				best = value
				best_cell = cell
				best_cost = costs.get_ap_cost(cell)
		var full_elapsed := Time.get_ticks_usec() - start
		var full_checks := c.checks
		var selected := move.cell if move != null else u.cell
		var selected_cost := move.ap_cost if move != null else 0
		var value := EnemyOpeningMovementPlanner._score(c, u, p, selected, selected_cost)
		var found := not EnemyGenericIntentRules.actions(c, u, p.declarations[0], mini(2, u.current_ap - selected_cost), selected).is_empty()
		var full_found := not EnemyGenericIntentRules.actions(c, u, p.declarations[0], mini(2, u.current_ap - best_cost), best_cell).is_empty()
		if seed_value >= 0:
			samples.append({"seed": seed_value, "template": id, "units": count, "unit_id": u.unit_id,
				"expansions": trace.get("path_expansions", 0), "legality_checks": trace.get("legality_checks", 0), "elapsed_us": elapsed,
				"found": found, "good": found and value >= baseline + 8, "fallback_strategy": trace.get("fallback_strategy", "none"), "reason": trace.get("reason", "none"),
				"full_elapsed_us": full_elapsed, "full_expansions": c.expansions, "full_checks": full_checks, "full_found": full_found, "full_good": full_found and best >= baseline + 8, "score_gap": best - value})
