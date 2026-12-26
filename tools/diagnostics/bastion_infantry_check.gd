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
	_martin()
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
	_expect(u.get_max_health() == 33 and u.hand.is_empty() and u.enemy_state.deck.is_empty(), "guard setup")
	var flail := u.enemy_state.get_active_weapon()
	_expect(flail.attack_range == 1 and flail.base_damage == 3, "guard melee profile")
	_expect(BattleStrikeFeedback.resolve_motion(null, flail, flail.range_type) == BattleStrikeFeedback.Motion.IMPACT, "flail impact")
	_expect(_weights(c).get(&"wall_watch") == 15, "wall cover")
	_declare(c, &"wall_watch")
	_expect(_step(c) and u.has_status("opportunity") and u.current_ap == 1 and c.enemy_units[1].get_armor_stacks() == 4, "wall support")
	_expect(not _weights(c).has(&"wall_watch"), "no repeat")
	var path: Array[Vector2i] = [t.cell, Vector2i(5,4), Vector2i(6,4)]
	var hp := t.get_current_health()
	_expect(OpportunityStatus.sources(c, t, path[0], path[1]).size() == 1, "preview")
	BattleCardPathMovement.execute(c, t, path, "test")
	_expect(t.cell == path[0] and t.get_current_health() == hp - 5, "interrupt")
	BattleCardPathMovement.execute(c, t, path, "test")
	_expect(t.cell == path[2], "one per active turn")
	t.set_hex_cell(path[0], c.map_data)
	c.active_turn_serial += 1
	t.gain_armor(8, {"controller": c})
	BattleCardPathMovement.execute(c, t, path, "test")
	_expect(t.cell == path[2] and t.get_armor_stacks() == 3, "armor allows movement")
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
	(first.get_status("opportunity") as OpportunityStatus).spent_turn = c.active_turn_serial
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
	for loaded in [true, false]:
		var c := _new([&"fortress_crossbow"], 3)
		var u := c.current_unit
		if not loaded:
			u.enemy_state.runtime_state.unloaded = true
		u.enemy_state.battle_curse_id = "blood"
		EnemyCurseRules.install(u.enemy_state)
		_declare(c, &"curse_blood")
		_expect(_step(c) and u.enemy_state.runtime_state.has("unloaded") == (not loaded), "curse keeps ammunition")
		_expect(not _weights(c).has(&"curse_blood"), "curse paid once")
	var f := _new([&"holy_spearman"])
	var spear := f.current_unit
	spear.turn_serial = 2
	spear.enemy_state.battle_curse_id = "blood"
	EnemyCurseRules.install(spear.enemy_state)
	_expect(_weights(f).keys() == [&"holy_bloom"], "bloom overrides curse")
	_declare(f, &"holy_bloom")
	spear.set_current_health(4)
	var hp := f.player_units[0].get_current_health()
	_expect(_step(f) and f.player_units[0].get_current_health() == hp - 10 and not spear.is_alive(), "sacrifice completes before death")
	_expect(spear.enemy_state.enemy_data.portrait == ChapterTwoEnemyCatalog.get_art_texture(&"holy_spearman", "portrait"), "fatal sacrifice leaves the spear closed")


func _archer() -> void:
	var c := _new([&"fortress_crossbow"], 4)
	var u := c.current_unit
	var t := c.player_units[0]
	var hp := t.get_current_health()
	_expect(_weights(c).keys() == [&"fortress_snipe"], "starts loaded")
	_declare(c, &"fortress_snipe")
	_expect(_step(c) and hp - t.get_current_health() == 12 and u.current_ap == 1, "snipe damage")
	_expect(_weights(c).keys() == [&"fortress_load"], "declaration spent ammo")
	u.current_ap = 4
	_declare(c, &"fortress_load")
	_expect(_step(c) and u.get_armor_stacks() == 3, "reload")
	u.current_ap = 4
	_declare(c, &"fortress_snipe")
	t.set_hex_cell(Vector2i(4,4), c.map_data)
	_expect(not _step(c) and _weights(c).keys() == [&"fortress_load"], "point blank miss still empty")


func _spear() -> void:
	var c := _new([&"holy_spearman", &"gray_shield_guard"])
	var u := c.current_unit
	var t := c.player_units[0]
	c.enemy_units[1].set_hex_cell(Vector2i(3,5), c.map_data)
	var hp := t.get_current_health()
	_expect(_weights(c).get(&"holy_stab") == 25, "assist eligible")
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
	_expect(_weights(c).get(&"martin_bandage") == 25, "two wounded")
	_declare(c, &"martin_bandage")
	c.enemy_units[2].set_hex_cell(Vector2i(9,5), c.map_data)
	_expect(_step(c) and c.enemy_units[1].get_current_health() == 24 and c.enemy_units[2].get_current_health() == 20, "one valid bandage")
	u.current_ap = 4
	_declare(c, &"martin_pray")
	var hp := t.get_current_health()
	_expect(_step(c) and t.get_current_health() == hp - 6 and u.get_armor_stacks() == 2, "prayer")
	u.gain_armor(50, {"controller": c})
	c.push_action_frame(BattleActionFrame.create(func(): c.perform_strike(t, u), [], 0, "近战"))
	_expect(u.cell_distance_to(t) == 3, "scatter on blocked melee " + str([u.cell, t.cell, u.enemy_state.runtime_state, t.get_attack_range()]))
