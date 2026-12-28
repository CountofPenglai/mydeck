extends Node

var failures := 0

func _ready() -> void:
	var path := "res://scripts/enemies/enemy_intent_scheme_planner.gd"
	if not ResourceLoader.exists(path):
		check(false, "two-level scheme planner missing")
	else:
		_test_picker(load(path))
		_test_planning()
		_test_catalogs()
		_test_review_boundaries()
	print("ENEMY_INTENT_SCHEMES_DIAG: completed; failures=%d" % failures)
	get_tree().quit(1 if failures else 0)

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + label)

func _test_picker(planner) -> void:
	for row in [[65, 35, 0.65], [55, 45, 0.55], [45, 55, 0.45]]:
		var weights := PackedFloat32Array([row[0], row[1]])
		check(planner.pick_weighted(weights, row[2] - 0.001) == 0, "fixed below threshold")
		check(planner.pick_weighted(weights, row[2]) == 1, "free at threshold")
	check(planner.pick_weighted(PackedFloat32Array([0, 0]), 0.5) == -1, "all zero safely waits")
	check(planner.pick_weighted(PackedFloat32Array([0, 1]), 0.0) == 1, "zero weight excluded even at zero roll")

func _test_planning() -> void:
	var scenario := (load("res://resources/battle/sample_battle_scenario.tres") as BattleScenario).duplicate(true) as BattleScenario
	scenario.scene_prototype = null
	scenario.players = [load("res://resources/characters/battle_warrior_state.tres") as CharacterState]
	var training := EnemyState.new()
	training.enemy_data = load("res://resources/enemies/battle_melee_enemy_data.tres").duplicate(true)
	scenario.enemies = [training]
	var c := BattleController.new()
	c.setup(scenario)
	var u: BattleUnitState = c.enemy_units[0]
	var card := CardData.new()
	card.card_id = &"scheme_utility"
	card.card_name = "不应公开的牌名"
	card.ap_cost = 1
	card.target_type = CardEnums.TargetType.NONE
	u.hand = [card]
	u.enemy_state.enemy_data.behavior_pool = PackedStringArray(["utility"])
	c.rng.seed = 424242
	var plan := EnemyIntentPlanner.build_plan(c, u, 1)
	check(plan.declarations.size() == 2, "two generic slots")
	var count := 0
	for d in plan.declarations:
		check(d.mode != EnemyIntentDeclaration.Mode.CORE and d.card_id.is_empty(), "generic does not bind card")
		check(d.category not in [0, 5], "no approach or retreat slot")
		if d.category == 3:
			count += 1
	check(count == 1, "one entity supports at most one planned utility use")
	var state := c.rng.state
	for i in range(5):
		EnemyBehaviorRules.candidates(c, u)
		plan.get_execution_display()
	check(c.rng.state == state and u.hand.size() == 1, "queries do not mutate RNG or hand")
	c.rng.seed = 424242
	var again := EnemyIntentPlanner.build_plan(c, u, 1)
	check(plan.primary_intents == again.primary_intents, "fixed seed reproduces plan")
	u.hand.clear()
	var empty := EnemyIntentPlanner.build_plan(c, u, 1)
	check(empty.primary_intents == PackedInt32Array([-1, -1]), "empty utility pool waits")

func _test_catalogs() -> void:
	for path in ["battle_melee_enemy_data", "battle_ranged_enemy_data", "sample_enemy_data"]:
		var data := load("res://resources/enemies/%s.tres" % path) as EnemyData
		check(not data.behavior_pool.is_empty(), "training config: " + path)
	for catalog in [ChapterOneEnemyCatalog, ChapterTwoEnemyCatalog]:
		for id in catalog.INTENT_CONFIG:
			var enemy: EnemyState = catalog.create_enemy(id, 322)
			var data := enemy.enemy_data
			check(not data.behavior_pool.has("cards"), "generic category pool instead of card declarations: " + String(id))
			check(data.distance_style in ["melee", "ranged"], "explicit distance preference: " + String(id))
			if not data.moves.is_empty():
				var seen := {}
				for move in data.moves:
					check(EnemyMoveCatalog.validate_entry(move, seen).is_empty(), "unique valid move " + String(move.move_id))
					seen[move.move_id] = true
					for card_id in move.action_ids:
						check(data.action_limits.has(StringName(card_id)), "authorized " + card_id)
			elif id != &"triumph_statue":
				check(not data.intent_scheme_ids.is_empty(), "public reusable schemes: " + String(id))

func _test_review_boundaries() -> void:
	var s := (load("res://resources/battle/sample_battle_scenario.tres") as BattleScenario).duplicate(true) as BattleScenario
	s.scene_prototype = null
	s.enemies = [ChapterOneEnemyCatalog.create_enemy(&"unclean_one", 199)]
	var c := BattleController.new()
	c.setup(s)
	var u: BattleUnitState = c.enemy_units[0]
	var player: BattleUnitState = c.player_units[0]
	u.is_deployed = true
	player.is_deployed = true
	u.set_hex_cell(Vector2i(8, 4), c.map_data)
	player.set_hex_cell(Vector2i(1, 4), c.map_data)
	u.current_ap = 6
	var wait_plan := EnemyIntentPlan.new()
	wait_plan.configure(PackedInt32Array([-1, -1]), -1, 1)
	# 2026-10-31 已确认：观望也可花至多 2 AP 接敌；缓存不能改变这个既有选择。
	var raw_wait_move := EnemyOpeningMovementPlanner._choose(c, u, wait_plan, {})
	var wait_move := EnemyOpeningMovementPlanner.choose(c, u, wait_plan)
	check(wait_move != null and wait_move.ap_cost <= 2 and c.map_data.get_distance(wait_move.cell, player.cell) < c.map_data.get_distance(u.cell, player.cell), "distant WAIT may approach within two AP")
	check(raw_wait_move != null and wait_move != null and raw_wait_move.path == wait_move.path and raw_wait_move.ap_cost == wait_move.ap_cost, "cached WAIT keeps the original movement choice")
	for cell in c.map_data.get_cells_in_range(u.cell, 1):
		if cell != u.cell:
			player.set_hex_cell(cell, c.map_data)
			break
	var blood := CardRegistry.get_card(CardIds.CURSE_INDUSTRY_BLOOD).duplicate(true) as CardData
	u.hand = [blood]
	var heavy: Dictionary = EnemyIntentSchemeRules.definitions()[4]
	var proof := EnemyIntentSchemePlanner._scheme_proof(c, u, EnemyBehaviorRules.candidates(c, u), heavy, 4)
	check(not proof.is_empty(), "3+1 can reserve basic attack then blood defense, not greedily consume blood")
	var love := CardRegistry.get_card(CardIds.CURSE_INDUSTRY_UNIVERSAL_LOVE).duplicate(true) as CardData
	var guard := CardData.new()
	guard.card_id = &"review_guard"
	guard.target_type = CardEnums.TargetType.NONE
	guard.ap_cost = 1
	var entry := EnemyCardPoolEntry.new()
	entry.card = guard
	var rating := EnemyCardIntentRating.new()
	rating.category = EnemyIntentCategory.Type.DEFEND
	entry.intent_ratings = [rating]
	u.enemy_state.enemy_data.deck_rule.tactical_entries = [entry]
	u.hand = [love, guard]
	var combination := {"categories": PackedInt32Array([3, 1]), "caps": PackedInt32Array([2, 2])}
	proof = EnemyIntentSchemePlanner._scheme_proof(c, u, EnemyBehaviorRules.candidates(c, u), combination, 4)
	check(proof.is_empty(), "discard-all cost removes later hand evidence")
	u.hand.clear()
	u.enemy_state.enemy_data.behavior_pool = PackedStringArray(["basic_attack", "harvest"])
	var harvest := EnemyIntentDeclaration.new()
	harvest.mode = EnemyIntentDeclaration.Mode.NORMAL
	harvest.category = EnemyIntentCategory.Type.HARVEST
	player.character_state.current_health = ceili(player.get_max_health() * 0.51)
	check(EnemyGenericIntentRules.actions(c, u, harvest, 2, u.cell).is_empty(), "harvest above half cannot become ordinary attack")
	player.character_state.current_health = floori(player.get_max_health() * 0.5)
	check(not EnemyGenericIntentRules.actions(c, u, harvest, 2, u.cell).is_empty(), "harvest at or below half allows real basic attack")
