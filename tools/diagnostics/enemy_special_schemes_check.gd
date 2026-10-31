extends Node

var failures := 0

func _ready() -> void:
	_test_partial_movement()
	_test_projected_pull()
	_test_pounce_weight()
	var c := BattleController.new()
	c.setup(load("res://resources/battle/sample_battle_scenario.tres"))
	c.map_data = BattleMapData.new()
	c.battle_objects.clear()
	c.surface_state = BattleSurfaceState.new()
	c.surface_state.setup(c.map_data)
	for unit in c.units:
		unit.is_deployed = false
	var u: BattleUnitState = c.enemy_units[0]
	var target: BattleUnitState = c.player_units[0]
	u.is_deployed = true
	target.is_deployed = true
	u.set_hex_cell(Vector2i(4, 4), c.map_data)
	target.set_hex_cell(Vector2i(6, 4), c.map_data)
	c.phase = BattleController.Phase.BATTLE
	u.current_ap = 4
	u.enemy_state.enemy_data = u.enemy_state.enemy_data.duplicate(true)
	u.enemy_state.enemy_data.archetype_id = &"bandit_blade"
	u.enemy_state.enemy_data.behavior_pool = ["attack", "defend"]
	u.enemy_state.enemy_data.intent_tags = ["aggressive", "finisher"]
	u.enemy_state.enemy_data.intent_scheme_ids = ["blade_charge"]
	u.enemy_state.enemy_data.weapon_equipment = EquipmentData.new()
	u.enemy_state.enemy_data.weapon_equipment.attack_range = 1
	u.enemy_state.active_weapon_index = 0
	var charge := CardRegistry.get_card(CardIds.ENEMY_CH1_CHARGE)
	var strike := CardRegistry.get_card(CardIds.ENEMY_STRIKE_MELEE)
	u.hand.assign([charge, strike])
	var definition := ChapterOneIntentSchemeCatalog.find(&"blade_charge")
	var before := c.rng.state
	var proof := EnemySpecialSchemeProof.prove(c, u, definition, 4)
	_check(not proof.is_empty(), "charge followed by same-target attack can be proved")
	_check(c.rng.state == before and u.hand.size() == 2 and u.cell == Vector2i(4, 4), "proof is read-only")
	if not proof.is_empty():
		_check(proof.actions[0].card == charge and proof.actions[1].card == strike, "proof reserves separate entities")
		_check(proof.declarations[1].target_source == EnemyIntentDeclaration.TargetSource.PREVIOUS_ACTUAL, "second step inherits actual target")
		var plan := EnemyIntentPlan.new()
		plan.configure_scheme([2, 2], [2, 2], -1, 1, &"blade_charge")
		plan.declarations.assign(proof.declarations)
		u.enemy_state.intent_plan = plan
		_check(EnemyBehaviorRules.resolve(c, u, plan.declarations[0], 1).action == null, "real AP shortage blocks first action")
		plan.declarations[0].completed_action_count = 1
		plan.declarations[0].actual_target_ids = PackedInt64Array([target.unit_id])
		u.set_hex_cell(Vector2i(5, 4), c.map_data)
		u.hand.erase(charge)
		_check(EnemyBehaviorRules.resolve(c, u, plan.declarations[1], 2).action != null, "live inherited target resolves")
		target.set_current_health(0)
		_check(EnemyBehaviorRules.resolve(c, u, plan.declarations[1], 2).action == null, "dead inherited target does not retarget")
		target.set_current_health(5)
	var duplicate_definition := EnemySchemeDefinition.new()
	duplicate_definition.steps.assign([EnemySchemeStep.create(CardIds.ENEMY_STRIKE_MELEE), EnemySchemeStep.create(CardIds.ENEMY_STRIKE_MELEE)])
	u.hand.assign([strike])
	_check(EnemySpecialSchemeProof.prove(c, u, duplicate_definition, 4).is_empty(), "one entity cannot prove two steps")
	u.hand.append(CardRegistry.get_card(CardIds.ENEMY_STRIKE_MELEE))
	_check(not EnemySpecialSchemeProof.prove(c, u, duplicate_definition, 4).is_empty(), "two copies prove both steps")
	# 任意攻击不能先吞掉后步唯一退射；第二张同种副本可用于前步。
	u.enemy_state.enemy_data.weapon_equipment.range_type = EquipmentData.WeaponRangeType.RANGED
	u.enemy_state.enemy_data.weapon_equipment.attack_range = 4
	var retreat := CardRegistry.get_card(CardIds.ENEMY_RETREAT_SHOT)
	var ranged := CardRegistry.get_card(CardIds.ENEMY_STRIKE_RANGED)
	u.hand.assign([retreat, ranged])
	var bow := ChapterOneIntentSchemeCatalog.find(&"bow_retreat")
	proof = EnemySpecialSchemeProof.prove(c, u, bow, 4)
	_check(not proof.is_empty() and proof.actions[0].card == ranged and proof.actions[1].card == retreat, "unique retreat is kept for second step")
	if not proof.is_empty():
		var plan := EnemyIntentPlan.new()
		plan.configure_scheme([2, 2], [2, 2], -1, 1, &"bow_retreat")
		plan.declarations.assign(proof.declarations)
		u.enemy_state.intent_plan = plan
		_check(EnemyCardRetentionRules.reserved_for_later(u, retreat, plan.declarations[0], {}), "runtime keeps last required copy")
		u.hand.append(CardRegistry.get_card(CardIds.ENEMY_RETREAT_SHOT))
		_check(not EnemyCardRetentionRules.reserved_for_later(u, retreat, plan.declarations[0], {}), "spare copy is free")
	u.enemy_state.enemy_data.archetype_id = &"bandit_bow"
	u.enemy_state.runtime_state["retain_core_cards"] = true
	u.hand.assign([retreat])
	_check(EnemyCardRetentionRules.score_modifier(u, retreat) == -6.0, "healthy state soft retention")
	u.enemy_state.runtime_state["retain_core_cards"] = false
	_check(EnemyCardRetentionRules.score_modifier(u, retreat) == 0.0, "low-health state releases retention")
	print("ENEMY_SPECIAL_SCHEMES: %s" % ("PASS" if failures == 0 else "FAIL"))
	get_tree().quit(failures)

func _test_partial_movement() -> void:
	var c := EnemyReworkFixture.create([&"drowned_hunter"])
	var u := c.enemy_units[0]
	var target := c.player_units[0]
	u.set_hex_cell(Vector2i(2, 4), c.map_data)
	target.set_hex_cell(Vector2i(7, 4), c.map_data)
	u.hand.assign([CardRegistry.get_card(CardIds.ENEMY_HUNTER_PULL), CardRegistry.get_card(CardIds.ENEMY_HUNTER_CUT)])
	u.current_ap = 3
	var plan := EnemyIntentPlan.new()
	plan.configure_scheme([2, 2], [2, 2], -1, 1, &"hunter_pull_followup")
	for step in ChapterOneIntentSchemeCatalog.find(&"hunter_pull_followup").steps:
		plan.declarations.append(EnemySpecialSchemeProof.declaration(step))
	# configure_scheme already installs generic declarations; replace them explicitly.
	plan.declarations = plan.declarations.slice(plan.declarations.size() - 2)
	u.enemy_state.intent_plan = plan
	var move := EnemyOpeningMovementPlanner.choose(c, u, plan)
	_check(move != null and move.ap_cost <= 1 and c.map_data.get_distance(move.cell, target.cell) <= 4, "reduced AP still moves to execute first step")

func _test_projected_pull() -> void:
	var c := EnemyReworkFixture.create([&"drowned_hunter"])
	var u := c.enemy_units[0]
	var target := c.player_units[0]
	u.set_hex_cell(Vector2i(4, 4), c.map_data)
	target.set_hex_cell(Vector2i(5, 4), c.map_data)
	var origin := Vector2i(2, 4)
	_check(EnemySchemeProjection.pull_endpoint(c, target, origin, 2, u) == Vector2i(3, 4), "projection vacates old hunter cell")
	var object := BattleObjectState.create(99, BattleObjectDefinition.Kind.EXPLOSIVE_BARREL, u.cell)
	c.battle_objects.append(object)
	_check(EnemySchemeProjection.pull_endpoint(c, target, origin, 2, u) == target.cell, "vacated source still checks overlapping object")

func _test_pounce_weight() -> void:
	var c := EnemyReworkFixture.create([&"hungry_fish"])
	var u := c.enemy_units[0]
	var target := c.player_units[0]
	var first := EnemyIntentAction.new()
	first.card = CardRegistry.get_card(CardIds.MONSTER_APPROACH_BITE)
	first.targets = [target]
	first.evaluation_origin = u.cell
	var definition := ChapterOneIntentSchemeCatalog.find(&"fish_pounce")
	_check(EnemySchemeWeightRules.modifier(c, u, definition, {"actions": [first]}) == 10.0, "approach into actual range gets weight")
	for cell in c.map_data.get_cells_in_range(u.cell, 1):
		if cell != u.cell:
			c.spawn_battle_object(BattleObjectDefinition.Kind.EXPLOSIVE_BARREL, cell)
	_check(EnemySchemeWeightRules.modifier(c, u, definition, {"actions": [first]}) == 0.0, "blocked approach grants no reach weight")

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("ENEMY_SPECIAL_SCHEMES: FAIL " + label)
