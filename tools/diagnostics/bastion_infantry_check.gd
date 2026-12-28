extends Node

## 按公开招式驱动实际执行，验证受击归属、声明间隔、武器切换与真实费用。
var failures := 0
var behavior := TacticalEnemyBehavior.new()


func _weights(c: BattleController) -> Dictionary:
	var before := c.rng.state
	var weights := {}
	for node in EnemyMovePlanner.candidates(c, c.current_unit).children:
		weights[node.node_id] = node.base_weight
	_expect(c.rng.state == before, "read-only decision")
	return weights


func _declare(c: BattleController, key: StringName) -> void:
	var u := c.current_unit
	var data := u.enemy_state.enemy_data
	var weights := data.move_weights
	data.move_weights = {key: 10}
	c._lock_enemy_intent(u)
	data.move_weights = weights
	_expect(u.enemy_state.last_move_id == key, "declaration " + key)


func _step(c: BattleController) -> bool:
	return behavior.choose_action({"controller": c}, c.current_unit).action_started


func _expect(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("BASTION: FAIL " + label)


func _new(ids: Array[StringName], distance := 1) -> BattleController:
	var c := EnemyReworkFixture.create(ids, 2)
	var t := c.player_units[0]
	t.set_hex_cell(Vector2i(3 + distance, 4), c.map_data)
	c.player_units.assign([t])
	c.units.assign([t])
	c.units.append_array(c.enemy_units)
	c._rebuild_turn_order()
	return c


func _ready() -> void:
	_crossfire()
	_watch()
	_shared_watch()
	_intercept()
	_spell()
	_archer()
	_spear()
	_spear_dash()
	_martin()
	_prayer_targets()
	_martin_timing()
	print("BASTION_INFANTRY: %d failures" % failures)
	get_tree().quit(failures)


func _crossfire() -> void:
	for armor in [0, 5]:
		var c := _new([&"gray_shield_guard", &"gray_shield_guard", &"gray_shield_guard"])
		var t := c.player_units[0]
		t.gain_armor(armor, {"controller": c})
		var hp := []
		var initial := EnemyTargetSelectionService.score(c, c.current_unit, t)
		for source in c.enemy_units:
			hp.append(c.apply_damage(source, t, 5))
		_expect(hp == ([5, 7, 9] if armor == 0 else [0, 5, 7]), "crossfire %s" % [hp])
		_expect(EnemyTargetSelectionService.score(c, c.current_unit, t) == initial + 8.0, "two other soldiers")
		_expect(c.apply_damage(c.current_unit, t, 2, "fixed", {"fixed_damage": true}) == 2, "fixed damage")
		c.battle_round += 1
		_expect(BastionCrossfire.stacks(c, c.current_unit, t) == 0, "expiry")


func _watch() -> void:
	var c := _new([&"gray_shield_guard", &"holy_spearman"])
	var u := c.current_unit
	var t := c.player_units[0]
	_expect(u.get_max_health() == 42 and u.hand.is_empty() and u.enemy_state.deck.is_empty(), "guard setup")
	ChapterTwoEnemyRules.on_battle_started(c)
	_expect(u.get_armor_stacks() == 4 and _weights(c).keys() == [&"wall_advance"], "starts entrenched")
	_declare(c, &"wall_advance")
	_expect(_step(c) and u.get_armor_stacks() == 8 and u.current_ap == 2, "advance hit and armor")
	u.current_ap = 4
	_declare(c, &"wall_watch")
	_expect(_step(c) and u.current_ap == 0 and c.enemy_units[1].get_armor_stacks() == 4, "wall support")
	var end := Vector2i(6, 4)
	_expect(OpportunityStatus.sources(c, t, t.cell, end).has(u), "armor grants reaction")
	BattleReaction.claim(c, u, BattleReaction.OPPORTUNITY)
	u.remove_status("armor")
	u.gain_armor(2)
	_expect(not OpportunityStatus.sources(c, t, t.cell, end).has(u), "rearm does not refresh")
	c.active_turn_serial += 1
	_expect(OpportunityStatus.sources(c, t, t.cell, end).has(u), "next action refreshes")
	var advance := _new([&"gray_shield_guard"], 3)
	_declare(advance, &"wall_advance")
	_expect(_step(advance) and advance.current_unit.cell_distance_to(advance.player_units[0]) == 1, "advance before strike")


func _shared_watch() -> void:
	var c := _new([&"gray_shield_guard", SiegeStrategy.S])
	var mover := c.player_units[0]
	var first := c.enemy_units[0]
	var second := c.enemy_units[1]
	second.set_hex_cell(Vector2i(4, 3), c.map_data)
	first.add_status(OpportunityStatus.new())
	second.add_status(OpportunityStatus.new())
	c.turn_order.assign([first, second, mover])
	var end := Vector2i(7, 4)
	for i in 2:
		_expect(OpportunityStatus.sources(c, mover, mover.cell, end) == [first, second], "preview preserves both sources")
	BattleReaction.claim(c, first, BattleReaction.OPPORTUNITY)
	_expect(OpportunityStatus.sources(c, mover, mover.cell, end) == [second], "independent uses")
	c.active_turn_serial += 1
	first.get_status("opportunity").on_turn_start(first)
	_expect(OpportunityStatus.sources(c, mover, mover.cell, end) == [second], "independent expiration")


func _intercept() -> void:
	var c := EnemyReworkFixture.create([&"gray_shield_guard"], 2)
	var u := c.current_unit
	var t := c.player_units[0]
	var protector := c.player_units[1]
	t.set_hex_cell(Vector2i(4, 4), c.map_data)
	protector.is_deployed = true
	protector.set_hex_cell(Vector2i(4, 5), c.map_data)
	protector.add_status(GuardStatus.new())
	c._rebuild_turn_order()
	var path: Array[Vector2i] = [t.cell, Vector2i(5, 4)]
	u.add_status(OpportunityStatus.new())
	var before := protector.get_current_health()
	BattleCardPathMovement.execute(c, t, path, "护卫代受")
	_expect(t.cell == path[1] and protector.get_current_health() < before, "intercept lets mover leave")
	c.active_turn_serial += 1
	t.set_hex_cell(path[0], c.map_data)
	t.enter_stealth()
	BattleCardPathMovement.execute(c, t, path, "潜行")
	_expect(t.cell == path[1] and not t.is_stealthed(), "dodge consumes opportunity")


func _spell() -> void:
	var c := _new([&"fortress_crossbow"], 3)
	c.current_unit.enemy_state.battle_curse_id = "blood"
	EnemyCurseRules.install(c.current_unit.enemy_state)
	_expect(c.current_unit.enemy_state.curse_move == null, "passive empowerment")
	var f := _new([&"holy_spearman"])
	var spear := f.current_unit
	spear.turn_serial = 2
	spear.enemy_state.battle_curse_id = "blood"
	EnemyCurseRules.install(spear.enemy_state)
	_expect(_weights(f).keys() == [&"holy_bloom"], "bloom overrides curse")
	_declare(f, &"holy_bloom")
	spear.set_current_health(4)
	var hp := f.player_units[0].get_current_health()
	_expect(_step(f) and f.player_units[0].get_current_health() == hp - 6 and not spear.is_alive(), "sacrifice completes before death")
	_expect(spear.enemy_state.enemy_data.portrait == ChapterTwoEnemyCatalog.get_art_texture(&"holy_spearman", "portrait"), "fatal sacrifice leaves the spear closed")


func _archer() -> void:
	var c := _new([&"fortress_crossbow"], 4)
	var u := c.current_unit
	var t := c.player_units[0]
	var hp := t.get_current_health()
	_expect(_weights(c).keys() == [&"fortress_snipe"], "fire first")
	_declare(c, &"fortress_snipe")
	_expect(_step(c) and hp - t.get_current_health() == 10 and u.current_ap == 2, "arrow and ignition")
	_expect(_weights(c).keys() == [&"fortress_load"], "wind follows fire")
	u.current_ap = 4
	_declare(c, &"fortress_load")
	_expect(_step(c) and u.current_ap == 2 and u.get_armor_stacks() == 0, "shoot wind")
	var other := _new([&"fortress_crossbow"], 4)
	other.scenario.feature_chapter = 2
	var barrel := other.spawn_battle_object(BattleObjectDefinition.Kind.EXPLOSIVE_BARREL, Vector2i(6, 4))
	_declare(other, &"fortress_snipe")
	_expect(_step(other) and not barrel.is_active() and barrel.explosion_bonus == 4, "direct ignition")


func _spear() -> void:
	var c := _new([&"holy_spearman", &"gray_shield_guard"])
	var u := c.current_unit
	var t := c.player_units[0]
	c.enemy_units[1].set_hex_cell(Vector2i(3,5), c.map_data)
	var hp := t.get_current_health()
	_expect(_weights(c).get(&"holy_stab") == 130, "assist eligible")
	_declare(c, &"holy_stab")
	_expect(_step(c) and hp - t.get_current_health() == 13 and c.enemy_units[1].current_ap == 4, "free assist")
	u.turn_serial = 2
	u.current_ap = 4
	_expect(_weights(c).keys() == [&"holy_bloom"], "fixed third")
	_declare(c, &"holy_bloom")
	var data := u.enemy_state.enemy_data
	_expect(data.portrait == ChapterTwoEnemyCatalog.get_art_texture(&"holy_spearman", "portrait"), "declaring a sacrifice does not open the spear")
	u.turn_serial = 3
	var life := u.get_current_health()
	_expect(_step(c) and u.get_current_health() == life - 4 and u.get_attack_range() == 3, "bloom")
	_expect(data.portrait == ChapterTwoEnemyCatalog.get_art_texture(&"holy_spearman", "portrait", &"bloom"), "bloom portrait after the strike")
	_expect(data.battle_sprite == ChapterTwoEnemyCatalog.get_art_texture(&"holy_spearman", "battle", &"bloom"), "bloom sprite after the strike")
	ChapterTwoEnemyRules.on_turn_ended(c,u)
	_expect(u.get_current_health() == life - 4, "no immediate drain")
	u.turn_serial += 1
	ChapterTwoEnemyRules.on_turn_ended(c,u)
	_expect(u.get_current_health() == life - 7, "drain")


func _martin() -> void:
	var c := _new([&"field_priest", &"gray_shield_guard", &"gray_shield_guard"])
	var u := c.current_unit
	var t := c.player_units[0]
	for i in [1,2]:
		c.enemy_units[i].set_current_health(20)
	_expect(_weights(c).get(&"martin_bandage") == 120, "two wounded")
	_declare(c, &"martin_bandage")
	c.enemy_units[2].set_hex_cell(Vector2i(9,5), c.map_data)
	_expect(_step(c) and c.enemy_units[1].get_current_health() == 24 and c.enemy_units[2].get_current_health() == 20, "one valid bandage")
	u.current_ap = 4
	_declare(c, &"martin_pray")
	var hp := t.get_current_health()
	_expect(_step(c) and t.get_current_health() == hp - 8 and u.get_armor_stacks() == 0, "prayer")
	u.gain_armor(50, {"controller": c})
	c.push_action_frame(BattleActionFrame.create(func(): c.perform_strike(t, u), [], 0, "近战"))
	_expect(u.cell_distance_to(t) == 3, "scatter on blocked melee " + str([u.cell, t.cell, u.enemy_state.runtime_state, t.get_attack_range()]))


func _martin_timing() -> void:
	var c := _new([&"field_priest", &"gray_shield_guard", &"holy_spearman"])
	var owner := c.current_unit
	var shield := c.enemy_units[1]
	var spear := c.enemy_units[2]
	var target := c.player_units[0]
	MartinCompanion.attach(c, owner, shield)
	MartinCompanion.attach(c, owner, spear)
	_expect(MartinCompanion.at_home(c, owner) == 1, "two companions deployed")
	_declare(c, &"martin_pray")
	var prayer := owner.enemy_state.intent_plan
	c.current_unit = shield
	_declare(c, &"wall_advance")
	var before := target.get_current_health()
	for i in 2:
		if shield.enemy_state.action_uses.has(CardIds.ENEMY_WALL_ADVANCE):
			break
		_step(c)
	_expect(before - target.get_current_health() == 11, "Martin hits first then crossfire adds 2 to guard")
	_expect(MartinCompanion.at_home(c, owner) == 2 and not shield.has_status("martin_companion"), "companion returned after assisting")
	c.current_unit = owner
	before = target.get_current_health()
	_expect(owner.enemy_state.intent_plan == prayer and _step(c), "prayer retained")
	_expect(before - target.get_current_health() == 12, "two hits with crossfire at execution")
	spear.turn_serial += 1
	spear.get_status("martin_companion").on_turn_end(spear)
	_expect(MartinCompanion.at_home(c, owner) == 3, "unused companion returns")


func _spear_dash() -> void:
	var c := EnemyReworkFixture.create([&"holy_spearman", &"gray_shield_guard"], 2)
	var u := c.current_unit
	# 圣枪兵普通移动 3 格，疾跑后共 4 格，协攻落点恰好需要疾跑。
	u.set_hex_cell(Vector2i(3, 4), c.map_data)
	var support := c.enemy_units[1]
	support.set_hex_cell(Vector2i(7, 3), c.map_data)
	var cells := [Vector2i(3, 3), Vector2i(4, 3), Vector2i(8, 4)]
	for i in cells.size():
		c.player_units[i].is_deployed = true
		c.player_units[i].set_hex_cell(cells[i], c.map_data)
	c._rebuild_turn_order()
	var costs := EnemyMovementCosts.new(c, u, true, true)
	_expect(costs.get_ap_cost(Vector2i(7, 4)) == 2, "far assist requires dash")
	var weights := _weights(c)
	_expect(weights.get(&"holy_stab") == 90 and weights.get(&"holy_sweep") == 40, "dash applies only to stab support " + str(weights))
	support.set_hex_cell(Vector2i(9, 6), c.map_data)
	weights = _weights(c)
	_expect(weights.get(&"holy_stab") == 60 and weights.get(&"holy_sweep") == 40, "no support outside weapon range " + str(weights))


func _prayer_targets() -> void:
	var c := EnemyReworkFixture.create([&"field_priest"], 2)
	var u := c.current_unit
	var hidden := c.player_units[1]
	hidden.is_deployed = true
	hidden.set_hex_cell(Vector2i(4, 4), c.map_data)
	hidden.threat_level_modifier = 3
	hidden.enter_stealth()
	var other := c.player_units[0]
	c._rebuild_turn_order()
	_declare(c, &"martin_pray")
	var card := CardRegistry.get_card(CardIds.ENEMY_MARTIN_PRAY)
	var ctx := {"controller": c, "user": u, "card": card}
	var declared := card.get_target_declaration(ctx, [hidden])
	_expect(declared == [hidden, other, hidden] and hidden.is_stealthed(), "prayer declares every segment without consuming stealth")
	var hp := other.get_current_health()
	var hidden_hp := hidden.get_current_health()
	_expect(_step(c) and hp - other.get_current_health() == 4 and u.current_ap == 2, "stealth does not cancel other prayer targets")
	_expect(not hidden.is_stealthed() and hidden_hp == hidden.get_current_health(), "both prayer segments dodged by one stealth")
	ctx.confirmed_target_declaration = declared
	hidden.is_deployed = false
	_expect(c._targets_are_valid(u, card, [hidden], false, "", CardEnums.CardPlayMode.NORMAL, ctx), "lost aiming target does not invalidate other confirmed targets")
	c.push_action_frame(BattleActionFrame.create(func(): card.play(ctx, [hidden]), [], 0, "祷告目标失效"))
	_expect(hp - other.get_current_health() == 8 and hidden_hp == hidden.get_current_health(), "skip missing prayer segments without replacing them")
