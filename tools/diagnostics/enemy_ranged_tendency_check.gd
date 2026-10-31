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
		_test_action_budget()
		_test_fallback_action_budget()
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
	var approach := EnemyOpeningMovementPlanner.choose(c, u, plan)
	check((approach == null or approach.ap_cost <= mini(2, u.current_ap)) and u.hand.is_empty() and u.get_attack() == attack, "waiting may approach but never grants cards, stats or free movement")

func _test_action_budget() -> void:
	# 接敌型允许让出防御预算（由enemy_engagement_check验证）；据守型仍保证原行动。
	for tag in ["ranged_hold"]:
		for categories in [PackedInt32Array([1]), PackedInt32Array([2, 1])]:
			var c := BattleTemplateFixtures.make_controller(["............", "............", "............", "............"], Vector2i(0, 1), [Vector2i(10, 1)])
			var u: BattleUnitState = c.enemy_units[0]
			u.enemy_state = ChapterOneEnemyCatalog.create_enemy(&"bandit_bow", 8)
			u.enemy_state.enemy_data.intent_tags = PackedStringArray(["balanced", tag])
			u.hand.assign([load("res://resources/cards/monster_cards/hunker_hide.tres") as CardData])
			c.current_unit = u
			c.map_data.hold_positions = [{"id": "near", "cell": Vector2i(9, 1), "watched_cells": [Vector2i(5, 1)]}]
			var p := EnemyIntentPlan.new()
			p.configure(categories, 1, 1)
			u.enemy_state.intent_plan = p
			# The second slot receives AP only after the first slot's full allocation.
			var required := 1 if categories.size() == 1 else 3
			for spare in [0, 1]:
				u.current_ap = required + spare
				var trace := {}
				var move := EnemyOpeningMovementPlanner.choose(c, u, p, trace)
				var cost := move.ap_cost if move != null else 0
				check(cost <= spare, "%s preserves public defend AP including earlier slot allocation" % tag)
				check(trace.path_expansions <= 64 and trace.legality_checks <= 12, "reserving action AP keeps search bounded")
				if move != null:
					check(c.move_unit_along_path(u, move.path), "budgeted fallback follows its settled path")
				p.prepare_execution(u.current_ap, true)
				var defend_cap := p.primary_allocations[categories.size() - 1]
				check(not EnemyGenericIntentRules.actions(c, u, p.declarations.back(), defend_cap, u.cell).is_empty(), "%s leaves the announced defend action executable" % tag)
				p.configure(categories, 1, 1)
				u.set_hex_cell(Vector2i(10, 1), c.map_data)

func _test_fallback_action_budget() -> void:
	for tag in ["ranged_hold"]:
		var c := BattleTemplateFixtures.make_controller(["............", "............", "............", "............"], Vector2i(0, 1), [Vector2i(10, 1)])
		var u: BattleUnitState = c.enemy_units[0]
		u.enemy_state = ChapterOneEnemyCatalog.create_enemy(&"bandit_bow", 8)
		u.enemy_state.enemy_data.intent_tags = PackedStringArray(["balanced", tag])
		u.hand.assign([load("res://resources/cards/monster_cards/hunker_hide.tres") as CardData])
		u.current_ap = 1
		c.current_unit = u
		c.map_data.hold_positions = [{"id": "near", "cell": Vector2i(9, 1), "watched_cells": [Vector2i(5, 1)]}]
		var p := EnemyIntentPlan.new()
		p.configure(PackedInt32Array([2, 2]), 1, 1)
		u.enemy_state.intent_plan = p
		var move := EnemyOpeningMovementPlanner.choose(c, u, p)
		if move != null:
			c.move_unit_along_path(u, move.path)
		p.prepare_execution(u.current_ap, true)
		p.complete_current_group()
		p.complete_current_group()
		check(EnemyBehaviorRules.resolve(c, u, p.fallback_declaration, p.get_current_budget()).action != null, "%s preserves the actual fallback defend action after unused primary budgets return" % tag)
