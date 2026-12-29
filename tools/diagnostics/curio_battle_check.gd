extends Node

var failures := 0


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("CURIO_BATTLE FAIL " + label)


func _ready() -> void:
	var run := AdventureRunLifecycle.build_run(827, AdventureDefinition.new())
	run.floor_index = 1
	run.floor_state = AdventureMapGenerator.new().generate(run.run_seed, 1, null, run.random_streams)
	var site: AdventureRoomState = run.floor_state.rooms.filter(func(r): return r.room_type == AdventureEnums.RoomType.MYSTERY)[0]
	site.room_type = AdventureEnums.RoomType.EVENT
	site.runtime_data.clear()
	site.content_id = "supper"
	run.floor_state.current_room_id = site.room_id
	AdventureEncounterContent.populate(run.floor_state, run.random_streams.get_stream(&"enemies"))
	for id in ["watch", "hand", "copy", "pin"]:
		var item: CurioData = AdventureCurios.ITEMS[id]
		CharacterEquipmentModel.add_inventory_item(run.party[0], item, run.party[0].allocate_instance_id())
	var first_id := run.party[0].adventure_character_id
	run.adventure_flags.camp_armor = {first_id: 8}
	run.adventure_flags.shadow_guard = true
	run.adventure_flags.tactical_rehearsal = true
	run.adventure_flags.wage_debt = first_id
	run.adventure_flags.cracked_pillar = "wing"
	var result := AdventureBattleSetupService.try_create_payload(run, site, AdventureEnums.EncounterTier.MIXED, {"event_battle": true, "event_id": "supper"})
	_check(result.ok, "build")
	var payload: Dictionary = JSON.parse_string(JSON.stringify(result.payload))
	_check(not run.adventure_flags.has("camp_armor") and not run.adventure_flags.has("wage_debt") and run.adventure_flags.has("cracked_pillar"), "one-shot consumption")
	var scenario := AdventureBattleScenarioBuilder.build(run, payload)
	var c := BattleController.new()
	c.setup(scenario)
	for player in c.player_units:
		for cell in c.map_data.player_deployment_cells:
			if c.deploy_player_unit_at_cell(player, cell):
				break
	var u := c.player_units[0]
	var ally := c.player_units[1]
	var enemy := c.enemy_units[0]
	_check(u.get_starting_hand_size(c.config) + 1 == c.config.hand_size(u.get_intelligence(), true), "wages")
	_check(ally.get_starting_hand_size(c.config) == c.config.hand_size(ally.get_intelligence(), true) and payload.starting_hand_bonus == 1, "tactics")
	_check(c.adventure_effects.movement_delta(u, true) == 1, "watch")
	_check(c.start_battle(), "start")
	_check(c.adventure_effects.marks.size() == 1, "reachable meal")
	_check(u.get_armor_stacks() > 0, "armor")
	_check(c.player_units.any(func(player): return player.get_status("block") != null), "shadow guard")
	_check(not c.adventure_effects.copied, "opening hand not copied")
	var before := ally.hand.size()
	var context := CardPlayContext.create(c, u, CardRegistry.get_card(CardIds.WARRIOR_UNFINISHED_GUARD))
	for i in 2:
		c.push_action_frame(BattleActionFrame.create(u.draw_cards, [1, c.rng, context.to_dict()], 0, "出牌抽牌", context))
	_check(c.adventure_effects.copied and ally.hand.size() == before + 1, "copy once")
	var serving := c.adventure_effects.marks[0]
	enemy.set_hex_cell(serving, c.map_data)
	enemy.set_current_health(enemy.get_max_health() - 10)
	u.set_current_health(1)
	for i in range(1, 5):
		c.battle_round = i
		c.adventure_effects.mark_round(c)
		c.push_action_frame(BattleActionFrame.create(BattleTurnPhaseService.end_round, [c]))
		if i == 1:
			_check(enemy.get_current_health() == enemy.get_max_health() - 2, "enemy heals eight")
	_check(u.get_current_health() == 10, "three per round, no fourth heal")
	_check(c.adventure_effects.marks.is_empty(), "meal expires")
	c.battle_round = 5
	for destination in BattleHexGrid.neighbors(enemy.cell):
		if c.targeting.is_unit_cell_clear(enemy, destination, false):
			var durability := enemy.get_current_health() + enemy.get_armor_stacks()
			c.force_move_toward(enemy, destination, 1, u)
			if enemy.cell == destination:
				_check(c.adventure_effects.pinned_round == 5 and enemy.get_current_health() + enemy.get_armor_stacks() == durability - 6, "pin damage")
				_check(enemy.get_status("ranger_rooted") != null, "pin root")
				c.force_move_toward(enemy, serving, 1, u)
				_check(enemy.get_current_health() + enemy.get_armor_stacks() == durability - 6, "pin once per round")
				break
	_check(c.adventure_effects.pinned_round == 5, "successful displacement")
	c.adventure_effects = BattleAdventureEffects.new({"event": "nail"})
	c.adventure_effects.mark_round(c)
	_check(c.adventure_effects.marks.size() == 2, "mark two party positions")
	var pinned := c.get_unit_at_cell(c.adventure_effects.marks.front())
	var rooted_to := pinned.turn_serial + 1
	c.current_unit = pinned
	c.push_action_frame(BattleActionFrame.create(BattleTurnPhaseService.end_round, [c]))
	var status := pinned.get_status("ranger_rooted") as RangerRootedStatus
	_check(status != null and status.expires_on_turn_serial == rooted_to, "root through next turn")
	_check(c.adventure_effects.marks.is_empty(), "marks clear")
	c.setup(scenario)
	_check(not c.adventure_effects.copied and c.adventure_effects.pinned_round == -1 and c.adventure_effects.event == "supper", "restart")
	var boss: AdventureRoomState = run.floor_state.rooms.filter(func(r): return r.room_type == AdventureEnums.RoomType.BOSS_BATTLE)[0]
	var fight := AdventureBattleSetupService.try_create_payload(run, boss, AdventureEnums.EncounterTier.BOSS)
	_check(fight.ok and not run.adventure_flags.has("cracked_pillar"), "crack consumed at cathedral")
	c.setup(AdventureBattleScenarioBuilder.build(run, fight.payload))
	for player in c.player_units:
		for cell in c.map_data.player_deployment_cells:
			if c.deploy_player_unit_at_cell(player, cell):
				break
	_check(c.start_battle() and c.cathedral != null, "cathedral")
	if c.cathedral != null:
		_check(c.cathedral.pillars[1].current_health == 4 and c.cathedral.pillars[0].current_health == 8 and c.cathedral.first_broken == -1, "mason weakens one column")
	print("CURIO_BATTLE: %d failures" % failures)
	get_tree().quit(failures)
