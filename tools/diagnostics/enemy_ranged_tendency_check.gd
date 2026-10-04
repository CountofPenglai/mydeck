extends Node
var failures := 0
func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + label)
func _ready() -> void:
	check(EnemyTendencyRules.validate(["balanced", "ranged_press"]).is_empty(), "press accepted")
	check(EnemyTendencyRules.validate(["balanced", "ranged_hold"]).is_empty(), "hold accepted")
	check(not EnemyTendencyRules.validate(["balanced", "ranged_press", "ranged_hold"]).is_empty(), "ranged fallbacks mutually exclusive")
	if (EnemyOpeningMovementPlanner as Script).has_method("_choose_simple_fallback"):
		_test_fallbacks()
	else:
		check(false, "simple fallback consumes settled evidence")
	print("ENEMY_RANGED_TENDENCY_CHECK: failures=%d" % failures)
	get_tree().quit(1 if failures else 0)
func _test_fallbacks() -> void:
	var c := BattleTemplateFixtures.make_controller(["..........", "...#......", "..........", ".........."], Vector2i(0, 1), [Vector2i(8, 1)])
	var u: BattleUnitState = c.enemy_units[0]
	u.enemy_state = ChapterOneEnemyCatalog.create_enemy(&"bandit_bow", 8)
	u.current_ap = 4
	c.map_data.hold_positions = [{"id": "near", "cell": Vector2i(8, 2), "watched_cells": [Vector2i(5, 2)]}]
	var p := EnemyIntentPlan.new()
	p.configure(PackedInt32Array([2, 2]), 1, 1)
	var profile := EnemyAIProfile.new()
	profile.max_path_expansions = 8
	profile.max_legality_checks = 0
	var search := EnemyPositionSearch.new(c, u, 1, profile)
	search.ensure_cost(Vector2i(4, 1))
	var before := search.stats()
	var fallback: Dictionary = (EnemyOpeningMovementPlanner as Script).call("_choose_simple_fallback", c, u, p, search, {})
	check(fallback.strategy == &"press" and EnemyTendencyRules.nearest_distance(c, u, fallback.cell) < EnemyTendencyRules.nearest_distance(c, u, u.cell), "press advances without requiring a shot")
	u.enemy_state.enemy_data.intent_tags = PackedStringArray(["balanced", "ranged_hold"])
	fallback = (EnemyOpeningMovementPlanner as Script).call("_choose_simple_fallback", c, u, p, search, {})
	check(fallback.cell == Vector2i(8, 2) and fallback.strategy == &"hold", "same evidence chooses nearby authored hold")
	check(search.stats() == before, "fallback adds no path expansion or legality check")
	var blocker: BattleUnitState = c.enemy_units[1]
	blocker.is_deployed = true
	blocker.set_hex_cell(Vector2i(8, 2), c.map_data)
	fallback = (EnemyOpeningMovementPlanner as Script).call("_choose_simple_fallback", c, u, p, search, {})
	check(fallback.cell == u.cell, "occupied hold cannot be shared")
	var empty := EnemyPositionSearch.new(c, u, 2, profile)
	u.enemy_state.enemy_data.intent_tags = PackedStringArray(["balanced", "ranged_press"])
	fallback = (EnemyOpeningMovementPlanner as Script).call("_choose_simple_fallback", c, u, p, empty, {})
	check(fallback.cell == u.cell, "no known route stays put")
	u.enemy_state.enemy_data.intent_tags = PackedStringArray(["balanced", "ranged_hold"])
	check((EnemyTendencyRules as Script).call("intent_modifier", c, u, 1, {"has_attack_evidence": false}) == 6.0, "no attack evidence adds guard weight")
	check((EnemyTendencyRules as Script).call("intent_modifier", c, u, 3, {"has_attack_evidence": false}) == 6.0, "no attack evidence adds utility weight")
	check((EnemyTendencyRules as Script).call("intent_modifier", c, u, 1, {"has_attack_evidence": true}) == 0.0, "attack evidence suppresses hold modifier")
	check(EnemyTendencyRules.intent_modifier(c, u, 1) == 0.0, "missing summary never activates modifier")
	u.enemy_state.enemy_data.distance_style = &"melee"
	check((EnemyTendencyRules as Script).call("intent_modifier", c, u, 1, {"has_attack_evidence": false}) == 0.0, "melee state disables ranged modifier")
	u.enemy_state.enemy_data.behavior_pool = PackedStringArray(["defend", "utility"])
	u.hand.clear()
	var attack := u.get_attack()
	var plan := EnemyIntentPlanner.build_plan(c, u, 1)
	check(EnemyOpeningMovementPlanner.choose(c, u, plan) == null and u.hand.is_empty() and u.get_attack() == attack, "no cards produces no free reinforcement or WAIT move")
