extends Node

var failures := 0

func _ready() -> void:
	_test_flexible_followups()
	_test_projected_pull_target()
	var c := EnemyReworkFixture.create([&"drowned_hunter", &"sunken_anchor"])
	var hunter := c.enemy_units[0]
	var anchor := c.enemy_units[1]
	_check(hunter.get_max_health() == 24 and anchor.get_max_health() == 42 and anchor.get_strength() == 6, "elite stats")
	_check(anchor.enemy_state.enemy_data.intent_scheme_ids == PackedStringArray(["anchor_slam_followup"]), "anchor has only slam plus any-card scheme")
	_check(ChapterOneIntentSchemeCatalog.find(&"anchor_slam") == null, "independent slam scheme removed")
	_check(hunter.get_attack_range() == 4 and hunter.get_attack_range("weapon") == 1, "dual weapon default ranged")
	_check(SunkenHuntCoordination.declaration_order(c.enemy_units)[0] == anchor, "anchor declares first")
	var slam := CardRegistry.get_card(CardIds.ENEMY_ANCHOR_SLAM)
	anchor.hand.assign([slam, CardRegistry.get_card(CardIds.ENEMY_ANCHOR_GUARD)])
	var proof := EnemySpecialSchemeProof.prove(c, anchor, ChapterOneIntentSchemeCatalog.find(&"anchor_slam_followup"), 4)
	_check(not proof.is_empty(), "three plus one scheme proves")
	var p := EnemyIntentPlan.new()
	p.configure_scheme([2, 3], [3, 1], 1, 1, &"anchor_slam_followup")
	if not proof.is_empty():
		p.declarations.assign(proof.declarations)
		anchor.enemy_state.intent_plan = p
		_check(not SunkenHuntCoordination.get_pending_area(c, hunter).is_empty(), "public pending area visible")
		var center: Vector2i = p.declarations[0].target_cells[0]
		_check(SunkenHuntCoordination.score_pull_endpoint(c, hunter, c.player_units[0], center) >= 1000, "area cooperation dominates cut")
		p.declarations[0].status = &"completed"
		_check(SunkenHuntCoordination.get_pending_area(c, hunter).is_empty(), "settled area is not reused")
	c.current_unit = anchor
	anchor.current_ap = 4
	_check(c.play_card(anchor, slam, [Vector2i(2, 5)]), "empty slam can resolve")
	_check(anchor.current_ap == 1, "slam pays three AP")
	for u in [hunter, anchor]:
		var count := 0
		var counts := {}
		for stack in u.enemy_state.deck:
			count += stack.count
			counts[stack.card_data.card_id] = int(counts.get(stack.card_data.card_id, 0)) + stack.count
		_check(count == 7 and not counts.has(CardIds.ENEMY_OMEN_MELEE) and not counts.has(CardIds.ENEMY_OMEN_RANGED), "hunt deck excludes both retired omens")
		var core_id := CardIds.ENEMY_HUNTER_PULL if u == hunter else CardIds.ENEMY_ANCHOR_SLAM
		var strike_id := CardIds.ENEMY_STRIKE_RANGED if u == hunter else CardIds.ENEMY_STRIKE_MELEE
		_check(counts.get(core_id) == 3 and counts.get(strike_id) == 1, "three core cards replace one generic strike")
	print("SUNKEN_HUNT: %s" % ("PASS" if failures == 0 else "FAIL"))
	get_tree().quit(failures)

func _test_flexible_followups() -> void:
	for id in [&"drowned_hunter", &"sunken_anchor"]:
		var c := EnemyReworkFixture.create([id])
		var u := c.enemy_units[0]
		var core_id := CardIds.ENEMY_HUNTER_PULL if id == &"drowned_hunter" else CardIds.ENEMY_ANCHOR_SLAM
		var scheme_id := &"hunter_pull_followup" if id == &"drowned_hunter" else &"anchor_slam_followup"
		var definition := ChapterOneIntentSchemeCatalog.find(scheme_id)
		var core := CardRegistry.get_card(core_id)
		var parry := CardRegistry.get_card(CardIds.ENEMY_PARRY)
		u.hand.assign([core, parry])
		var before := c.rng.state
		var proof := EnemySpecialSchemeProof.prove(c, u, definition, 4)
		_check(not proof.is_empty(), "core plus generic defense proves without old partner card")
		_check(c.rng.state == before and u.hand.size() == 2, "proof leaves random and hand unchanged")
		if proof.is_empty():
			continue
		var p := EnemyIntentPlan.new()
		p.configure_scheme([2, 3], [2, 2] if id == &"drowned_hunter" else [3, 1], -1, 1, scheme_id)
		p.declarations.assign(proof.declarations)
		u.enemy_state.intent_plan = p
		_check(proof.actions[0].card == core and proof.actions[1].card == parry, "first step fixed and second step accepts nonattack")
		_check(p.declarations[1].any_card and p.declarations[1].target_source == EnemyIntentDeclaration.TargetSource.EXECUTION, "any card chooses own target at execution")
		_check(EnemyIntentPresentation.rows(p)[1].label == "任意牌", "public display says any card")
		u.hand.erase(core)
		var followup: EnemyIntentAction = EnemyBehaviorRules.resolve(c, u, p.declarations[1], definition.steps[1].budget).action
		_check(followup != null and followup.card == parry, "defensive followup executes without inherited enemy target")
		u.hand.assign([core])
		_check(EnemySpecialSchemeProof.prove(c, u, definition, 4).is_empty(), "one core entity cannot fill both steps")
		u.hand.assign([parry, CardRegistry.get_card(CardIds.ENEMY_PARRY)])
		_check(EnemySpecialSchemeProof.prove(c, u, definition, 4).is_empty(), "missing specific card still prevents combo")
		if id == &"sunken_anchor":
			u.hand.assign([core, CardRegistry.get_card(CardIds.ENEMY_STRIKE_MELEE)])
			_check(EnemySpecialSchemeProof.prove(c, u, definition, 4).is_empty(), "one AP followup cannot borrow slam budget for two AP card")
			u.hand.assign([core])
			var single_card_plan := EnemyIntentSchemePlanner.build(c, u, 1)
			_check(single_card_plan.scheme_id.is_empty(), "slam alone cannot select a fixed scheme")
			var options := EnemyGenericIntentRules.actions(c, u, p.declarations[1], 4, u.cell)
			for action in options:
				_check(action.card != core, "any card never bypasses area warning")

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("SUNKEN_HUNT: FAIL " + label)

# 从移动后的起点预演牵引，必须保留真正能把目标拉入伙伴预警区的候选。
func _test_projected_pull_target() -> void:
	var c := EnemyReworkFixture.create([&"drowned_hunter", &"sunken_anchor"])
	var hunter := c.enemy_units[0]
	var anchor := c.enemy_units[1]
	var a := c.player_units[0]
	var b := c.player_units[1]
	hunter.set_hex_cell(Vector2i(1, 4), c.map_data)
	anchor.set_hex_cell(Vector2i(4, 6), c.map_data)
	a.set_hex_cell(Vector2i(7, 4), c.map_data)
	b.is_deployed = true
	b.set_hex_cell(Vector2i(3, 4), c.map_data)
	c.player_units.assign([a, b])
	c.units.assign([hunter, anchor, a, b])
	var p := EnemyIntentPlan.new()
	p.configure_scheme([2, 3], [3, 1], 1, 1, &"anchor_slam_followup")
	p.declarations.clear()
	for step in ChapterOneIntentSchemeCatalog.find(&"anchor_slam_followup").steps:
		p.declarations.append(EnemySpecialSchemeProof.declaration(step))
	p.declarations[0].target_cells = [Vector2i(4, 4)]
	anchor.enemy_state.intent_plan = p
	var d := EnemySpecialSchemeProof.declaration(ChapterOneIntentSchemeCatalog.find(&"hunter_pull_followup").steps[0])
	hunter.hand.assign([CardRegistry.get_card(CardIds.ENEMY_HUNTER_PULL)])
	var before := [hunter.cell, hunter.current_ap, c.rng.state]
	var actions := EnemyGenericIntentRules.actions(c, hunter, d, 2, Vector2i(5, 4))
	var selected := EnemyTargetSelectionService.select_action(c, hunter, actions)
	_check(selected != null and selected.targets[0] == b, "projected pull chooses target landing inside slam area")
	_check(before == [hunter.cell, hunter.current_ap, c.rng.state], "projected target selection remains read-only")
	# 没有协同加值的普通攻击，也必须按预演起点比较目标距离。
	for action in actions:
		action.card = null
		action.kind = EnemyIntentAction.Kind.BASIC_ATTACK
		action.evaluation_origin = Vector2i(6, 4)
	selected = EnemyTargetSelectionService.select_action(c, hunter, actions)
	_check(selected != null and selected.targets[0] == a, "ordinary attack target distance uses projected origin")
