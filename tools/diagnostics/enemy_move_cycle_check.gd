extends Node

class PlayCounter extends StatusEffect:
	var ids: Array[StringName] = []
	func _init() -> void:
		status_id = "test_play_counter"
	func on_after_card_played(_unit: BattleUnitState, card: CardData, _ctx: Dictionary = {}) -> void:
		ids.append(card.card_id)


var failures := 0
var behavior := TacticalEnemyBehavior.new()


func _ready() -> void:
	_test_snapshot()
	_test_combo()
	_test_cancelled_second()
	_test_scheduled_turn()
	_test_dash_then_strike()
	_test_landing_surcharge()
	_test_denial()
	_test_bow()
	_test_sprint()
	print("ENEMY_MOVE_CYCLE: %d failures" % failures)
	get_tree().quit(failures)


func _fixture(id: StringName) -> BattleController:
	var c := EnemyReworkFixture.create([id])
	var u := c.enemy_units[0]
	var t := c.player_units[0]
	c.player_units.assign([t])
	c.units.assign([u, t])
	u.prepare_battle_deck(c.rng)
	u.draw_opening_hand(c.config, c.rng)
	_check(u.hand.is_empty() and u.draw_pile.is_empty() and u.enemy_state.deck.is_empty(), "no hidden deck")
	return c


func _test_snapshot() -> void:
	var rng := RandomNumberGenerator.new()
	var before := rng.state
	var records := AdventureEnemySnapshot.generate(1, ["bandit_blade", "bandit_bow"])
	_check(before == rng.state and records.size() == 2 and not records[0].has("cards"), "no draw to generate move pool")
	var restored := AdventureEnemySnapshot.restore(1, JSON.parse_string(JSON.stringify(records[0])))
	_check(restored != null and restored.enemy_data.moves.size() == 2 and restored.deck.is_empty(), "restore moves")
	records[0].moves.reverse()
	_check(AdventureEnemySnapshot.restore(1, records[0]) == null, "wrong move list rejected")
	var m := restored.enemy_data.moves[1]
	_check(not EnemyMoveCatalog.validate_entry(m, {m.move_id: true}).is_empty(), "duplicate ID")
	var copy := m.duplicate(true) as EnemyMoveDefinition
	copy.inherit_from = m.inherit_from.duplicate()
	copy.action_ids = m.action_ids.duplicate()
	copy.inherit_from[0] = 1
	_check(not copy.validate().is_empty() and m.validate().is_empty(), "no forward inheritance")
	copy.action_ids[0] = "unknown"
	_check("未注册" in copy.validate(), "missing action")


func _declare(c: BattleController, id: StringName) -> EnemyIntentPlan:
	var u := c.enemy_units[0]
	var data := u.enemy_state.enemy_data
	var weights := data.move_weights
	data.move_weights = {id: 10}
	var before := c.rng.state
	behavior.lock_intent({"controller": c}, u)
	data.move_weights = weights
	var plan := u.enemy_state.intent_plan
	_check(plan.scheme_id == id and plan.fallback_declaration == null, "declare " + str(id) + " got " + str(plan.scheme_id))
	_check(c.rng.state == before, "single choice keeps random state")
	behavior.on_turn_start({"controller": c}, u)
	return plan


func _next(c: BattleController) -> bool:
	return behavior.choose_action({"controller": c}, c.enemy_units[0]).action_started


func _test_combo() -> void:
	var c := _fixture(&"bandit_blade")
	var u := c.enemy_units[0]
	var t := c.player_units[0]
	var counter := PlayCounter.new()
	u.add_status(counter)
	var before := c.rng.state
	var choices := EnemyMovePlanner.candidates(c, u)
	_check(choices.children.size() == 2 and choices.children[1].base_weight == 20, "blade pressure")
	_check(c.rng.state == before and u.enemy_state.intent_serial == 0, "preview does not declare")
	var p := _declare(c, &"blade_charge")
	var model := EnemyInspectionModel.build(u, c)
	_check(model.intent_rows.size() == 2 and "驻足" in model.plain_text and "备用" not in model.plain_text, "published actions")
	var hp := t.get_current_health()
	_check(not c.play_card(u, CardRegistry.get_card(CardIds.ENEMY_CH1_CHARGE), [t], {"landing_cell": Vector2i(5, 4)}), "unissued card blocked")
	_check(_next(c) and t.get_current_health() < hp and u.current_ap == 2, "first card paid from real AP")
	hp = t.get_current_health()
	_check(_next(c) and t.get_current_health() < hp and u.current_ap == 0, "independent second play")
	_check(not _next(c) and p.is_finished() and u.discard_pile.is_empty() and u.hand.is_empty(), "no fallback or discard")
	_check(p.declarations.size() == 2 and p.declarations[1].actual_target_ids == PackedInt64Array([t.unit_id]), "inherits actual target")
	_check(counter.ids == [p.declarations[0].card_id, p.declarations[1].card_id], "paid steps count as separate card plays")


func _test_cancelled_second() -> void:
	for lose_ap in [true, false]:
		var c := _fixture(&"bandit_blade")
		var u := c.enemy_units[0]
		var counter := PlayCounter.new()
		u.add_status(counter)
		var plan := _declare(c, &"blade_charge")
		_check(_next(c) and counter.ids == [CardIds.ENEMY_CH1_CHARGE], "one charged action")
		if lose_ap:
			u.current_ap = 0
		else:
			c.player_units[0].is_deployed = false
		_check(not _next(c) and plan.is_finished() and counter.ids.size() == 1, "cancelled followup does not fire a card hook")


func _test_scheduled_turn() -> void:
	var c := _fixture(&"bandit_blade")
	var u := c.enemy_units[0]
	var target := c.player_units[0]
	var p := _declare(c, &"blade_charge")
	c.turn_order.assign([u, target])
	c.current_turn_index = 0
	c._begin_enemy_turn(u)
	c.resolve_effect_queue()
	_check(c.current_unit == target and not c.is_resolving_actions(), "scheduled turn drains to player")
	_check(p.is_finished() and p.declarations.size() == 2 and p.declarations[1].completed_action_count == 1, "scheduled second step after payment")
	_check(u.enemy_state.action_uses.size() == 2 and u.enemy_state.last_move_id != &"blade_charge", "no immediate repeat")


func _test_dash_then_strike() -> void:
	var c := _fixture(&"bandit_blade")
	var u := c.enemy_units[0]
	var t := c.player_units[0]
	c.config = c.config.duplicate() as BattleConfig
	# 3＋⌊3/2⌋ 格，疾跑后恰好贴身，仍须为追斩保留 2 AP。
	c.config.base_movement = 3
	c.config.agility_per_move_cell = 0
	t.set_hex_cell(Vector2i(8, 4), c.map_data)
	var plan := _declare(c, &"blade_pursuit")
	var hp := t.get_current_health()
	u.current_ap = 3
	_check(EnemyMovePosition.opening(c, u, plan.move) == null and u.dash_distance == 0, "cannot borrow the strike's two AP for dash")
	u.current_ap = 4
	c.turn_order.assign([u, t])
	c.current_turn_index = 0
	c._begin_enemy_turn(u)
	c.resolve_effect_queue()
	_check(u.dash_distance == 1 and u.movement_spent == 4 and c.map_data.get_distance(u.cell, t.cell) == 1, "enemy pays for one dash and walks four cells")
	_check(plan.is_finished() and t.get_current_health() < hp and c.current_unit == t, "opening dash settles before the reserved strike")


func _test_landing_surcharge() -> void:
	var c := _fixture(&"bandit_blade")
	var u := c.current_unit
	var t := c.player_units[0]
	c.config = c.config.duplicate() as BattleConfig
	# 4＋2 格，走五步且首次入水多耗一格，刚好可以出刀。
	c.config.base_movement = 4
	c.config.agility_per_move_cell = 0
	t.set_hex_cell(Vector2i(9, 4), c.map_data)
	var plan := _declare(c, &"blade_pursuit")
	# 经过水格不减速。再把落脚位置换成泥坑，对照疾跑能否追到。
	for cell in BattleHexGrid.neighbors(t.cell):
		c.surface_state.set_terrain(cell, BattleSurfaceState.Terrain.ABYSS)
	var costs := EnemyMovementCosts.new(c, u, true, true)
	_check(EnemyMovePlanner.reachable(c, u, plan.move, costs).has(t), "dash and step into water")
	_check(EnemyMovePosition.opening(c, u, plan.move) != null, "water alone does not tax a card")
	t.set_hex_cell(Vector2i(10, 4), c.map_data)
	for cell in BattleHexGrid.neighbors(t.cell):
		c.surface_state.set_terrain(cell, BattleSurfaceState.Terrain.ABYSS)
	_check(EnemyMovePosition.opening(c, u, plan.move) != null, "no water surcharge")
	for cell in BattleHexGrid.neighbors(t.cell):
		c.surface_state.set_base_element(cell, BattleSurfaceState.Element.EARTH)
	_check(EnemyMovePosition.opening(c, u, plan.move) == null, "extra mud step exceeds dash reach")
	for cell in BattleHexGrid.neighbors(t.cell):
		c.surface_state.set_base_element(cell, BattleSurfaceState.Element.WATER)
	t.set_hex_cell(Vector2i(9, 4), c.map_data)
	var hp := t.get_current_health()
	_check(plan.sprint_followup and _next(c) and u.current_ap == 2 and u.dash_distance == 2, "dash paid before movement")
	_check(_next(c) and u.current_ap == 2 and c.surface_state.is_water(u.cell) and _next(c) and t.get_current_health() < hp, "wet landing leaves two AP to strike")
	# 仅渊鳞存活时向敌方角色收取每回合首次非诅咒牌附加费。
	var attack := CardRegistry.get_card(CardIds.ENEMY_STRIKE_MELEE)
	_check(not c._is_abyss_card_surcharge_pending(t, attack), "water without gaze")
	c = EnemyReworkFixture.create([&"abyss_scale"])
	u = c.current_unit
	t = c.player_units[0]
	c.apply_base_surface_element(t.cell, BattleSurfaceState.Element.WATER)
	_check(c._is_abyss_card_surcharge_pending(t, attack) and not c._is_abyss_card_surcharge_pending(u, attack, t.cell), "gaze only taxes player on water")
	t.battle_action_flags["abyss_card_surcharge_turn"] = t.turn_serial
	_check(not c._is_abyss_card_surcharge_pending(t, attack) and c._is_abyss_card_surcharge_pending(t, attack, t.cell, true), "paid surcharge expires next turn")
	c.apply_base_surface_element(t.cell, BattleSurfaceState.Element.AIR)
	_check(not c._is_abyss_card_surcharge_pending(t, attack, t.cell, true), "frozen water blocks gaze")


func _test_denial() -> void:
	var c := _fixture(&"bandit_blade")
	var u := c.enemy_units[0]
	var data := u.enemy_state.enemy_data
	data.action_limits[CardIds.ENEMY_CH1_CHARGE] = 1
	var plan := _declare(c, &"blade_charge")
	u.current_ap = 1
	_check(not _next(c) and plan.is_finished() and u.enemy_state.action_uses.is_empty(), "underfunded, no use spent")
	var after := EnemyMovePlanner.candidates(c, u)
	_check(after.children.size() == 1 and after.children[0].node_id == &"blade_pursuit", "interrupted still on cooldown")
	u.current_ap = 4
	u.enemy_state.last_move_id = &"sprint_close"
	_declare(c, &"blade_charge")
	_check(_next(c) and not EnemyMoveAuthority.available(u, CardIds.ENEMY_CH1_CHARGE), "limited action spent")
	c.player_units[0].set_hex_cell(Vector2i(9, 4), c.map_data)
	_check(not _next(c) and u.current_ap == 2, "inherited target out of reach")


func _test_bow() -> void:
	var c := _fixture(&"bandit_bow")
	var u := c.enemy_units[0]
	var plan := _declare(c, &"bow_retreat")
	_check(_next(c) and _next(c) and not _next(c), "bow retreat plays twice then stops")
	_check(plan.declarations.size() == 2 and plan.declarations[1].inherit_slot == -1 and u.current_ap == 0, "bow independently aims")


func _test_sprint() -> void:
	var c := _fixture(&"bandit_blade")
	var u := c.enemy_units[0]
	u.enemy_state.enemy_data.move_weights.clear()
	var before := u.cell
	behavior.lock_intent({"controller": c}, u)
	_check(u.enemy_state.intent_plan.get_headline() == "疾跑贴近", "zero candidates")
	_check(_next(c) and u.cell != before and not _next(c) and u.enemy_state.action_uses.is_empty(), "walking only even if now adjacent")


func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error("FAIL " + label)
		failures += 1
