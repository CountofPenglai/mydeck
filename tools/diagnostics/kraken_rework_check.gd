extends Node

var failures := 0

func _ready() -> void:
	_test_damage_and_recycling()
	_test_area_death_barrier()
	var c := EnemyReworkFixture.create([&"kraken", &"kraken"])
	var u := c.enemy_units[0]
	var other := c.enemy_units[1]
	var arms := KrakenAbility.spawn_arms(c, u, 3, u.cell, 4)
	_check(arms.size() == 3, "spawn three arms")
	for arm in arms:
		_check(arm.current_health >= 7 and arm.current_health <= 9 and arm.owner == u, "health and ownership")
	KrakenAbility.spawn_arms(c, other, 1, other.cell, 4)
	_check(KrakenAbility.recycle_excess(c, u) == 0, "three arms have no recycle")
	KrakenAbility.spawn_arms(c, u, 2, u.cell, 4)
	var bonus := u.enemy_state.flat_damage_bonus
	_check(KrakenAbility.recycle_excess(c, u) == 1 and u.enemy_state.flat_damage_bonus == bonus + 1 and u.get_armor_stacks() == 3, "recycle exactly excess and reward")
	_check(BattleAttackCoverage.arms(c, other).size() == 1, "owner isolation")
	KrakenAbility.clear_owned(c, u)
	_check(u.enemy_state.flat_damage_bonus == bonus + 1 and BattleAttackCoverage.arms(c, u).is_empty(), "cleanup has no reward")
	var area := CardRegistry.get_card(CardIds.ENEMY_KRAKEN_AREA)
	u.hand.assign([area])
	u.current_ap = 4
	_check(c.play_card(u, area, [Vector2i(4, 4)]), "empty center is legal")
	_check(c.get_battle_object_at_cell(Vector2i(4, 4)) != null, "empty center spawns arm after attack")
	var counts := {}
	var total := 0
	for stack in u.enemy_state.deck:
		total += stack.count
		counts[stack.card_data.card_id] = int(counts.get(stack.card_data.card_id, 0)) + stack.count
	_check(total == 10 and counts.get(CardIds.ENEMY_KRAKEN_AREA) == 2 and counts.get(CardIds.ENEMY_KRAKEN_STRANGLE) == 2 and counts.get(CardIds.ENEMY_OMEN_MELEE) == 1, "ten-card deck")
	u.hand.assign([CardRegistry.get_card(CardIds.ENEMY_KRAKEN_AREA)])
	var d := EnemyIntentDeclaration.new()
	d.mode = EnemyIntentDeclaration.Mode.NORMAL
	d.category = EnemyIntentCategory.Type.ATTACK
	for action in EnemyGenericIntentRules.actions(c, u, d, 2, u.cell):
		_check(action.card == null or action.card.card_id != CardIds.ENEMY_KRAKEN_AREA, "generic attack cannot bypass warning")
	c.push_action_frame(BattleActionFrame.create(func(): c.apply_damage(null, u, 999, "test", {"fixed_damage": true})))
	_check(c.get_battle_object_at_cell(Vector2i(4, 4)) == null and BattleAttackCoverage.arms(c, other).size() == 1, "owner death removes only owned arms")
	print("KRAKEN_REWORK: %s" % ("PASS" if failures == 0 else "FAIL"))
	get_tree().quit(failures)

func _test_damage_and_recycling() -> void:
	var c := EnemyReworkFixture.create([&"kraken"])
	var u := c.enemy_units[0]
	var target := c.player_units[0]
	target.character_state = null
	target.enemy_state = EnemyState.new()
	target.enemy_state.enemy_data = EnemyData.new()
	target.enemy_state.enemy_data.base_max_health = 100
	target.enemy_state.enemy_data.base_strength = 0
	target.set_current_health(100)
	target.set_hex_cell(Vector2i(4, 4), c.map_data)
	for cell in [Vector2i(4, 3), Vector2i(4, 5)]:
		KrakenAbility.spawn_at(c, u, cell)
	var strike := CardRegistry.get_card(CardIds.ENEMY_KRAKEN_STRANGLE)
	u.hand.assign([strike])
	_check(c.play_card(u, strike, [target]) and target.get_current_health() == 94, "two adjacent arms grant only one plus three")
	var area := CardRegistry.get_card(CardIds.ENEMY_KRAKEN_AREA)
	u.hand.assign([area])
	u.current_ap = 4
	_check(c.play_card(u, area, [target.cell]) and target.get_current_health() == 89, "area damage baseline five")
	_check(c.get_battle_object_at_cell(target.cell) == null, "living center occupant prevents arm")
	# 两个同距离的远腕足按稳定物件ID取先者；只回收超过4的部分。
	KrakenAbility.clear_owned(c, u)
	for cell in [Vector2i(0, 1), Vector2i(0, 2), Vector2i(2, 3), Vector2i(3, 3), Vector2i(4, 3)]:
		KrakenAbility.spawn_at(c, u, cell)
	var owned := BattleAttackCoverage.arms(c, u)
	owned.sort_custom(func(a, b):
		var da := c.map_data.get_distance(a.cell, target.cell)
		var db := c.map_data.get_distance(b.cell, target.cell)
		return da > db or (da == db and a.object_id < b.object_id))
	var farthest := owned[0]
	_check(KrakenAbility.recycle_excess(c, u) == 1 and not farthest.is_active(), "farthest arm recycled first")
	var bonus := u.enemy_state.flat_damage_bonus
	_check(KrakenAbility.recycle_excess(c, u) == 0 and u.enemy_state.flat_damage_bonus == bonus, "four arms do not recycle twice")
	ChapterOneEnemyRules.on_turn_ended(c, u)
	_check(BattleAttackCoverage.arms(c, u).size() == 5, "own turn end spawns one arm")

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("KRAKEN_REWORK: FAIL " + label)

func _test_area_death_barrier() -> void:
	for protected in [false, true]:
		var c := EnemyReworkFixture.create([&"kraken"])
		var u := c.enemy_units[0]
		var target := c.player_units[0]
		target.set_current_health(1)
		if protected: target.add_status(TenacityStatus.new())
		var center := target.cell
		var area := CardRegistry.get_card(CardIds.ENEMY_KRAKEN_AREA)
		u.hand.assign([area])
		_check(c.play_card(u, area, [center]), "area lethal case accepted")
		_check((c.get_battle_object_at_cell(center) != null) == (not protected), "center spawn waits for death or tenacity outcome")
