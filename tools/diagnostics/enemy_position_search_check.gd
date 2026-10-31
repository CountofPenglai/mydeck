extends Node
var failures := 0
func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + label)
func _ready() -> void:
	if not ResourceLoader.exists("res://scripts/enemies/enemy_position_search.gd"):
		check(false, "bounded shared position search exists")
	else:
		_test_search()
		_test_committed_target()
		_test_exhausted_baseline()
		_test_declared_card_range()
		_test_monster_projection()
		_test_fallback_only_score()
		_test_nonspatial_target_promises()
	print("ENEMY_POSITION_SEARCH_CHECK: failures=%d" % failures)
	get_tree().quit(1 if failures else 0)
func _test_search() -> void:
	var script: Script = load("res://scripts/enemies/enemy_position_search.gd")
	var c := BattleTemplateFixtures.make_controller(["........", "...#....", "........", "........"], Vector2i(1, 1), [Vector2i(6, 1)])
	var u: BattleUnitState = c.enemy_units[0]
	u.enemy_state = ChapterOneEnemyCatalog.create_enemy(&"bandit_bow", 6)
	u.current_ap = 4
	c.current_unit = u
	var profile := EnemyAIProfile.new()
	var before := [u.cell, u.current_ap, c.rng.state]
	var search = script.new(c, u, 1, profile)
	var cells: Array = search.candidate_origins(4)
	check(cells[0] == u.cell and cells.size() <= 24, "origin first and candidates bounded")
	for cell: Vector2i in cells:
		search.ensure_cost(cell)
		for target in c.get_hostile_target_candidates(u):
			var result: Dictionary = search.check_basic(target, cell)
			if result.checked:
				check(result.legal == c.can_basic_attack_target(u, target, cell), "hypothetical origin matches real legality")
	var stats: Dictionary = search.stats()
	check(stats.generated_candidates <= 24 and stats.path_expansions <= 64 and stats.legality_checks <= 12, "shared search budgets")
	check(before == [u.cell, u.current_ap, c.rng.state], "search leaves unit AP cell and RNG unchanged")
	var counters: Dictionary = search.stats()
	search.known_landings(4)
	search.path_to(u.cell)
	check(counters == search.stats(), "reading known paths never expands")
	var observer: WeakRef = weakref(search)
	search = null
	check(observer.get_ref() == null, "search releases after decision")
	profile.set("max_legality_checks", 1)
	search = script.new(c, u, 2, profile)
	search.check_basic(c.player_units[0], Vector2i(2, 1))
	var unknown: Dictionary = search.check_basic(c.player_units[0], Vector2i(2, 2))
	check(not unknown.checked and not search.stats().exhaustive, "unknown is not proof of no target")
	var plan := EnemyIntentPlan.new()
	plan.configure(PackedInt32Array([2, 2]), 1, 1)
	for d in plan.declarations + [plan.fallback_declaration]:
		d.mode = EnemyIntentDeclaration.Mode.WAIT
	var waiting_move := EnemyOpeningMovementPlanner.choose(c, u, plan)
	check(waiting_move != null and waiting_move.ap_cost <= 2, "all WAIT may approach from outside weapon range")
	_test_scheme_score(c, u)
	_test_shared_cards(c, u)
	var trace := {}
	plan.configure(PackedInt32Array([2, 2]), 1, 1)
	var move := EnemyOpeningMovementPlanner.choose(c, u, plan, trace)
	check(trace.path_expansions <= 64 and trace.legality_checks <= 12, "opening reports one bounded search")
	if move != null:
		check(BattleCardPathMovement.is_path_valid(c, u, move.path), "move carries existing legal predecessors")
		var saved := u.current_ap
		var blocking: BattleUnitState = c.player_units[1]
		blocking.is_deployed = true
		blocking.set_hex_cell(move.cell, c.map_data)
		check(not c.move_unit_along_path(u, move.path) and u.current_ap == saved, "invalidated route stops without payment or reroute")

func _test_scheme_score(c: BattleController, u: BattleUnitState) -> void:
	u.enemy_state.enemy_data.behavior_pool = PackedStringArray(["basic_attack"])
	u.set_hex_cell(Vector2i(5, 2), c.map_data)
	c.player_units[0].set_hex_cell(Vector2i(2, 2), c.map_data)
	u.current_ap = 4
	c.config.basic_attack_ap_cost = 2
	var p := EnemyIntentPlan.new()
	p.configure(PackedInt32Array([2, 2]), 1, 1)
	var search := EnemyPositionSearch.new(c, u, 1, EnemyAIProfile.new())
	var two := EnemyOpeningMovementPlanner._score(c, u, p, u.cell, 0, search)
	check(search.evaluation.completed == 2, "whole scheme evaluates both attack slots")
	var one := EnemyOpeningMovementPlanner._score(c, u, p, u.cell, 1, search)
	check(search.evaluation.completed == 1 and two > one + 30, "two affordable slots beat one even at same origin")
	check(search.stats().legality_checks == 1, "slots share geometric evidence but not AP accounting")

func _test_shared_cards(c: BattleController, u: BattleUnitState) -> void:
	var search := EnemyPositionSearch.new(c, u, 1, EnemyAIProfile.new())
	for i in range(3):
		c.player_units[i].is_deployed = true
		c.player_units[i].set_hex_cell(Vector2i(1 + i, 2), c.map_data)
	for i in range(5):
		var card := (load("res://resources/cards/battle_slam.tres") as CardData).duplicate(true) as CardData
		for target in c.player_units:
			var result := search.check_card(card, [target], Vector2i(4, 2))
			if result.checked:
				check(result.legal == c._targets_are_valid(u, card, [target], false, "", CardEnums.CardPlayMode.NORMAL, {"targeting_origin": Vector2i(4, 2)}), "card check reuses real geometry")
	check(search.stats().legality_checks == 12 and search.stats().skipped_checks == 3, "five cards and three targets share twelve checks")

func _test_committed_target() -> void:
	var rows := PackedStringArray()
	rows.resize(9)
	rows.fill("....................")
	var c := BattleTemplateFixtures.make_controller(rows, Vector2i(3, 4), [Vector2i(10, 4)])
	var u: BattleUnitState = c.enemy_units[0]
	u.enemy_state = ChapterOneEnemyCatalog.create_enemy(&"bandit_bow", 8)
	u.enemy_state.enemy_data.behavior_pool = PackedStringArray(["basic_attack"])
	u.current_ap = 4
	c.current_unit = u
	for i in [1, 2]:
		c.player_units[i].is_deployed = true
		c.player_units[i].set_hex_cell(Vector2i(12, 3 + i), c.map_data)
	var decoy := c.spawn_battle_object(BattleObjectDefinition.Kind.ELEMENTAL_TRAP, Vector2i(12, 3))
	decoy.object_id = 99
	decoy.owner_faction = BattleUnitState.Faction.PLAYER
	for inherited in [false, true]:
		var p := EnemyIntentPlan.new()
		p.configure(PackedInt32Array([2, 2]) if inherited else PackedInt32Array([2]), 1, 1)
		p.fallback_declaration.mode = EnemyIntentDeclaration.Mode.WAIT
		var d: EnemyIntentDeclaration = p.declarations.back()
		d.target_visibility = EnemyIntentDeclaration.TargetVisibility.EXPLICIT
		d.target_kind = EnemyIntentDeclaration.TargetKind.UNIT
		d.target_ids = PackedInt64Array([c.player_units[0].unit_id])
		if inherited:
			p.declarations[0].mode = EnemyIntentDeclaration.Mode.WAIT
			p.declarations[0].completed_action_count = 1
			p.declarations[0].actual_target_ids = d.target_ids.duplicate()
			d.target_source = EnemyIntentDeclaration.TargetSource.PREVIOUS_ACTUAL
			d.inherit_slot = 0
		u.enemy_state.intent_plan = p
		var trace := {}
		var move := EnemyOpeningMovementPlanner.choose(c, u, p, trace)
		check(move != null and c.map_data.get_distance(move.cell, c.player_units[0].cell) < c.map_data.get_distance(u.cell, c.player_units[0].cell), "opening movement follows the committed or inherited target despite three nearer decoys")
		check(trace.generated_candidates <= 24 and trace.path_expansions <= 64 and trace.legality_checks <= 12, "committed target priority retains hard budgets")

func _test_exhausted_baseline() -> void:
	var c := BattleTemplateFixtures.make_controller(["............", "............", "............", "............", "............", "............"], Vector2i(2, 2), [Vector2i(5, 2)])
	var u: BattleUnitState = c.enemy_units[0]
	u.enemy_state = ChapterOneEnemyCatalog.create_enemy(&"bandit_bow", 8)
	u.current_ap = 4
	c.current_unit = u
	for i in range(3):
		c.player_units[i].is_deployed = true
		c.player_units[i].set_hex_cell(Vector2i(1 + i, 2), c.map_data)
	u.hand.clear()
	for i in range(5):
		u.hand.append((load("res://resources/cards/battle_slam.tres") as CardData).duplicate(true))
	var p := EnemyIntentPlan.new()
	p.configure(PackedInt32Array([2]), 1, 1)
	u.enemy_state.intent_plan = p
	var search := EnemyPositionSearch.new(c, u, 1, EnemyIntentPlanner._get_profile(u))
	EnemyOpeningMovementPlanner._score(c, u, p, u.cell, 0, search)
	check(search.stats().budget_exhausted and search.stats().path_expansions == 0, "baseline exhausts exact checks before path search")
	var trace := {}
	check(EnemyOpeningMovementPlanner.choose(c, u, p, trace) == null, "exhausted baseline with no settled move stays put")
	check(trace.path_expansions == 0 and trace.generated_candidates == 0 and trace.legality_checks == search.stats().legality_checks, "exhausted baseline immediately freezes candidate and path work")

func _test_declared_card_range() -> void:
	for core in [false, true]:
		var c := BattleTemplateFixtures.make_controller(["............", "............", "............", "............", "............"], Vector2i(0, 2), [Vector2i(3, 2)])
		var u: BattleUnitState = c.enemy_units[0]
		c.units.assign([c.player_units[0], u])
		c.player_units.assign([c.player_units[0]])
		c.enemy_units.assign([u])
		u.enemy_state = ChapterOneEnemyCatalog.create_enemy(&"bandit_bow", 8)
		u.enemy_state.enemy_data.intent_tags = PackedStringArray(["balanced"])
		u.enemy_state.enemy_data.behavior_pool = PackedStringArray(["cards"])
		u.current_ap = 4
		c.current_unit = u
		var card := (load("res://resources/cards/battle_slam.tres") as CardData).duplicate(true) as CardData
		card.override_range = true
		card.card_range = 1
		u.hand.assign([card])
		var p := EnemyIntentPlan.new()
		p.configure(PackedInt32Array([2]), -1, 1)
		if core:
			p.declarations[0].mode = EnemyIntentDeclaration.Mode.CORE
			p.declarations[0].card_id = card.card_id
		u.enemy_state.intent_plan = p
		var trace := {}
		var move := EnemyOpeningMovementPlanner.choose(c, u, p, trace)
		check(move != null and not EnemyGenericIntentRules.actions(c, u, p.declarations[0], mini(2, u.current_ap - move.ap_cost), move.cell).is_empty(), "NORMAL and CORE short-range cards guide movement instead of the longer weapon range")
		check(trace.generated_candidates <= 24 and trace.legality_checks <= 12 and trace.path_expansions <= 64, "card range hints retain the shared budgets")

func _test_monster_projection() -> void:
	var c := BattleTemplateFixtures.make_controller(["............", "............", "............", "............", "............"], Vector2i(0, 2), [Vector2i(3, 2)])
	var u: BattleUnitState = c.enemy_units[0]
	u.enemy_state = ChapterOneEnemyCatalog.create_enemy(&"bandit_bow", 8)
	var card := load("res://resources/cards/monster_cards/lashing_tentacle.tres") as CardData
	check(c._targets_are_valid(u, card, [c.player_units[0]], false, "", CardEnums.CardPlayMode.NORMAL, {"targeting_origin": Vector2i(1, 2)}), "monster unit check uses the legal projected origin")
	u.set_hex_cell(Vector2i(1, 2), c.map_data)
	check(c._targets_are_valid(u, card, [c.player_units[0]], false), "same monster target is legal from the real landing")
	check(not c._targets_are_valid(u, card, [c.player_units[0]], false, "", CardEnums.CardPlayMode.NORMAL, {"targeting_origin": Vector2i(8, 2)}), "projected far origin cannot borrow the real near position")
	card = load("res://resources/cards/monster_cards/submerge.tres") as CardData
	var water := Vector2i(10, 2)
	c.apply_base_surface_element(water, BattleSurfaceState.Element.WATER)
	var context := {"controller": c, "user": u, "card": card, "targeting_origin": Vector2i(8, 2)}
	check(card.effect.get_area_target_cells(context).has(water) and c._targets_are_valid(u, card, [water], false, "", CardEnums.CardPlayMode.NORMAL, context), "monster area enumeration and validation share the projected origin")
	check(u.cell == Vector2i(1, 2), "projection leaves actual occupancy unchanged")

func _test_fallback_only_score() -> void:
	var c := BattleTemplateFixtures.make_controller(["........", "........", "........"], Vector2i(0, 1), [Vector2i(3, 1)])
	var u: BattleUnitState = c.enemy_units[0]
	u.enemy_state = ChapterOneEnemyCatalog.create_enemy(&"bandit_bow", 8)
	u.enemy_state.enemy_data.behavior_pool = PackedStringArray(["basic_attack"])
	u.current_ap = 2
	var p := EnemyIntentPlan.new()
	p.configure(PackedInt32Array([-1, -1]), 2, 1)
	u.enemy_state.intent_plan = p
	var search := EnemyPositionSearch.new(c, u, 1, EnemyAIProfile.new(), p)
	EnemyOpeningMovementPlanner._score(c, u, p, u.cell, 0, search)
	check(search.evaluation.attack and search.evaluation.completed == 1 and search.evaluation.reserve_ap > 0, "WAIT primaries still evaluate and reserve the public fallback attack")

func _test_nonspatial_target_promises() -> void:
	var c := BattleTemplateFixtures.make_controller(["........", "........", "........"], Vector2i(0, 1), [Vector2i(6, 1)])
	var u: BattleUnitState = c.enemy_units[0]
	u.enemy_state = ChapterOneEnemyCatalog.create_enemy(&"bandit_bow", 8)
	u.current_ap = 4
	var p := EnemyIntentPlan.new()
	p.configure(PackedInt32Array([1]), -1, 1)
	u.enemy_state.intent_plan = p
	var d := p.declarations[0]
	d.target_visibility = EnemyIntentDeclaration.TargetVisibility.EXPLICIT
	d.target_kind = EnemyIntentDeclaration.TargetKind.UNIT
	d.target_ids = PackedInt64Array([c.player_units[0].unit_id])
	for kind in [CardEnums.TargetType.NONE, CardEnums.TargetType.ALL, CardEnums.TargetType.SELF]:
		var card := (load("res://resources/cards/monster_cards/hunker_hide.tres") as CardData).duplicate(true) as CardData
		card.target_type = kind
		u.hand.assign([card])
		check(EnemyGenericIntentRules.actions(c, u, d, 2, u.cell).is_empty(), "nonspatial cards still obey explicit target promises")
	d.target_ids = PackedInt64Array([u.unit_id])
	var search := EnemyPositionSearch.new(c, u, 1, EnemyAIProfile.new(), p)
	check(not EnemyGenericIntentRules.actions(c, u, d, 2, Vector2i(5, 1), {"position_search": search}).is_empty(), "a permitted self action remains valid after hypothetical movement")
