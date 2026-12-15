extends Node

var failures := 0

func _ready() -> void:
	for archetype in [&"bandit_blade", &"bandit_bow", &"hungry_fish", &"harpoon_fish"]:
		var enemy := ChapterOneEnemyCatalog.create_enemy(archetype, 81)
		if archetype in [&"bandit_blade", &"bandit_bow"]:
			_check(enemy.deck.is_empty() and enemy.enemy_data.moves.size() == 2 and enemy.enemy_data.intent_scheme_ids.is_empty(), "two moves and no deck " + archetype)
			continue
		var counts := {}
		for card in enemy.deck:
			counts[card.card_data.card_id] = int(counts.get(card.card_data.card_id, 0)) + card.count
		_check(counts.values().reduce(func(a, b): return a + b, 0) == 8 and counts == ChapterOneEnemyCatalog.FIXED_DECKS[archetype], "fixed deck " + archetype)
		_check(enemy.enemy_data.intent_scheme_ids.size() == 2 and not enemy.enemy_data.intent_scheme_ids.has("double_attack"), "exclusive special schemes " + archetype)
	_test_water_turn()
	_test_death_water()
	_test_bite_zero_damage()
	_test_damage_baselines()
	print("CHAPTER_ONE_COMMON_REWORK: %s" % ("PASS" if failures == 0 else "FAIL"))
	get_tree().quit(failures)

func _test_damage_baselines() -> void:
	for row in [
		[&"bandit_blade", CardIds.ENEMY_STRIKE_MELEE, 100, 4],
		[&"bandit_blade", CardIds.ENEMY_PURSUING_SLASH, 50, 6],
		[&"bandit_blade", CardIds.ENEMY_PURSUING_SLASH, 25, 8],
		[&"bandit_bow", CardIds.ENEMY_STRIKE_RANGED, 100, 4],
		[&"bandit_bow", CardIds.ENEMY_COVERING_SHOT, 100, 6],
		[&"hungry_fish", CardIds.ENEMY_HUNGRY_BITE, 100, 4],
		[&"harpoon_fish", CardIds.ENEMY_STRIKE_MELEE, 100, 6],
		[&"drowned_hunter", CardIds.ENEMY_HUNTER_PULL, 100, 2],
		[&"drowned_hunter", CardIds.ENEMY_HUNTER_CUT, 100, 7],
		[&"kraken", CardIds.ENEMY_KRAKEN_STRANGLE, 100, 3],
	]:
		var c := EnemyReworkFixture.create([row[0], &"bandit_blade"])
		var u := c.enemy_units[0]
		var target := c.player_units[0]
		# 无装备、护甲和职业被动的承伤夹具，直接验证设计中的力量/敏捷基线。
		target.character_state = null
		target.enemy_state = EnemyState.new()
		target.enemy_state.enemy_data = EnemyData.new()
		target.enemy_state.enemy_data.base_max_health = 100
		target.enemy_state.enemy_data.base_strength = 0
		target.set_current_health(row[2])
		target.set_hex_cell(Vector2i(4, 4), c.map_data)
		c.enemy_units[1].set_hex_cell(Vector2i(5, 4), c.map_data)
		var card := CardRegistry.get_card(row[1])
		# 此处只测单张牌的伤害基线，隔离招式的前置步骤和次数权限。
		u.enemy_state.enemy_data.moves.clear()
		u.hand.assign([card])
		var before := target.get_current_health()
		_check(c.play_card(u, card, [target]), "damage case plays " + String(row[1]))
		_check(before - target.get_current_health() == row[3], "damage baseline " + String(row[0]) + " " + String(row[1]))
		if row[0] == &"harpoon_fish":
			u.hand.assign([CardRegistry.get_card(CardIds.ENEMY_STRIKE_MELEE)])
			u.current_ap = 4
			c.apply_base_surface_element(u.cell, BattleSurfaceState.Element.WATER)
			u.turn_serial += 1
			HarpoonFishAbility.on_turn_started(c, u)
			before = target.get_current_health()
			_check(c.play_card(u, u.hand[0], [target]) and before - target.get_current_health() == 8, "water snapshot raises actual strike to eight")

func _fixture(archetype: StringName) -> BattleController:
	var c := BattleController.new()
	var scenario := load("res://resources/battle/sample_battle_scenario.tres").duplicate(true) as BattleScenario
	scenario.enemies.assign([ChapterOneEnemyCatalog.create_enemy(archetype, 8)])
	c.setup(scenario)
	c.map_data = BattleMapData.new()
	c.battle_objects.clear()
	c.surface_state = BattleSurfaceState.new()
	c.surface_state.setup(c.map_data)
	for u in c.units:
		u.is_deployed = false
	var enemy := c.enemy_units[0]
	enemy.is_deployed = true
	enemy.set_hex_cell(Vector2i(4, 4), c.map_data)
	var target := c.player_units[0]
	target.is_deployed = true
	target.statuses.clear()
	target.set_hex_cell(Vector2i(5, 4), c.map_data)
	c.phase = BattleController.Phase.BATTLE
	c.current_unit = enemy
	c.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	enemy.current_ap = 4
	return c

func _test_water_turn() -> void:
	var c := _fixture(&"harpoon_fish")
	var u := c.enemy_units[0]
	_check(u.get_agility() == 5, "harpoon base agility")
	HarpoonFishAbility.on_turn_started(c, u)
	_check(u.current_ap == 4 and u.get_agility() == 5, "dry turn gets no reward")
	c.apply_base_surface_element(u.cell, BattleSurfaceState.Element.WATER)
	ChapterOneEnemyRules.on_movement_completed(c, u, {})
	_check(u.current_ap == 4 and u.get_agility() == 5, "entering water grants nothing")
	u.turn_serial += 1
	HarpoonFishAbility.on_turn_started(c, u)
	HarpoonFishAbility.on_turn_started(c, u)
	_check(u.current_ap == 6 and u.get_agility() == 8, "water turn grants once")
	u.set_hex_cell(Vector2i(3, 4), c.map_data)
	_check(u.get_agility() == 8, "leaving water retains bonus")
	var bonus := u.get_status("enemy_turn_agility_bonus")
	bonus.on_turn_end(u, {"controller": c})
	u.remove_expired_statuses()
	_check(u.get_agility() == 5, "bonus ends on own turn end")

func _test_death_water() -> void:
	var c := _fixture(&"hungry_fish")
	var u := c.enemy_units[0]
	HungryFishAbility.on_battle_started(c, u)
	c.apply_damage(null, u, 999, "test", {"fixed_damage": true})
	c.resolve_effect_queue() # 坚韧在本次死亡检查时生效，下一击属于独立结算。
	_check(u.get_current_health() == 1 and not BattleCombatConditions.on_water(c, u.cell), "tenacity prevents death water")
	c.apply_damage(null, u, 999, "test", {"fixed_damage": true})
	c.resolve_effect_queue()
	for cell in c.map_data.get_cells_in_range(u.cell, 1):
		_check(BattleCombatConditions.on_water(c, cell), "final death spreads water " + str(cell))

func _test_bite_zero_damage() -> void:
	var c := _fixture(&"hungry_fish")
	var u := c.enemy_units[0]
	var target := c.player_units[0]
	c.apply_base_surface_element(target.cell, BattleSurfaceState.Element.WATER)
	target.gain_armor(100, {"controller": c})
	var card := CardRegistry.get_card(CardIds.ENEMY_HUNGRY_BITE)
	u.hand.assign([card])
	var health := target.get_current_health()
	_check(c.play_card(u, card, [target]), "bite resolves")
	_check(target.get_current_health() == health and target.has_status("stun"), "zero damage bite still stuns water target")

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("CHAPTER_ONE_COMMON_REWORK: FAIL " + label)
