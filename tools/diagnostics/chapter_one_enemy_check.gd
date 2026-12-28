extends Node

const ARCHETYPES := [
	&"hungry_fish", &"harpoon_fish", &"bandit_blade", &"bandit_bow", &"fish_priest", &"phalanx",
	&"unclean_one", &"fish_guard", &"fish_champion", &"kraken", &"high_priest", &"abyss_scale",
	&"sunken_anchor", &"drowned_hunter",
]

var _exit_code := 0


func _ready() -> void:
	_test_global_balance_adjustments()
	_test_card_catalog()
	_test_enemy_catalog()
	_test_encounter_catalog()
	_test_deployment()
	_test_tenacious_fish()
	_test_kraken_no_threshold_bonus()
	_test_champion_weapon_switch()
	_test_abyss_scale()
	_test_tactical_turn()
	print("CHAPTER_ONE_ENEMY_DIAG: completed")
	get_tree().quit(_exit_code)


func _test_global_balance_adjustments() -> void:
	var fish := ChapterOneEnemyCatalog.create_enemy(&"hungry_fish", 101)
	if fish == null or fish.get_max_health() != 23:
		_fail("chapter one enemy health was not increased directly in its data")
	elif fish.get_strength() != 2 or fish.get_agility() != 4 or fish.get_intelligence() != 2:
		_fail("chapter one enemy base attributes were not increased directly")
	elif fish.build_strike_profile_object().primary_base_damage != 3:
		_fail("chapter one enemy weapon base damage was not increased directly")

	var guard := ChapterTwoEnemyCatalog.create_enemy(&"gray_shield_guard", 102)
	if guard == null or guard.get_max_health() != 42:
		_fail("chapter two enemy health was not increased directly in its data")
	elif guard.get_strength() != 4 or guard.get_agility() != 3 or guard.get_intelligence() != 2:
		_fail("chapter two enemy base attributes were not increased directly")
	elif guard.build_strike_profile_object().primary_base_damage != 3:
		_fail("chapter two enemy weapon base damage was not increased directly")

	var training_data := load("res://resources/enemies/sample_enemy_data.tres") as EnemyData
	var training_state := EnemyState.new()
	training_state.enemy_data = training_data
	if training_data == null or training_state.get_max_health() != 39 \
			or training_data.innate_base_damage != 5 \
			or training_data.base_strength != 1 \
			or training_data.base_agility != 4 \
			or training_data.base_intelligence != 1:
		_fail("training enemy data did not receive the direct balance adjustment")


func _test_card_catalog() -> void:
	var seen_kinds := {}
	for path in ChapterOneEnemyCatalog.BASIC_CARDS + ChapterOneEnemyCatalog.MUTATION_CARDS:
		var card := CardRegistry.get_card(StringName(path))
		if card == null:
			_fail("missing monster card %s" % path)
			continue
		if not (card.effect is MonsterCardEffect):
			_fail("monster card has wrong effect %s" % path)
			continue
		var kind := (card.effect as MonsterCardEffect).kind
		if seen_kinds.has(kind):
			_fail("duplicate monster effect kind %d" % kind)
		seen_kinds[kind] = true
	if seen_kinds.size() != 12:
		_fail("expected 12 active monster card kinds, got %d" % seen_kinds.size())


func _test_enemy_catalog() -> void:
	for index in range(ARCHETYPES.size()):
		var state := ChapterOneEnemyCatalog.create_enemy(ARCHETYPES[index], 9000 + index)
		if state == null or state.enemy_data == null:
			_fail("failed to create archetype %s" % ARCHETYPES[index])
			continue
		if state.enemy_data.weapon_equipment == null:
			_fail("archetype %s has no real weapon" % ARCHETYPES[index])
		if state.enemy_data.portrait == null or state.enemy_data.battle_sprite == null:
			_fail("archetype %s is missing bound portrait or battle art" % ARCHETYPES[index])
		elif state.enemy_data.portrait.resource_path == state.enemy_data.battle_sprite.resource_path:
			_fail("archetype %s still reuses a single atlas texture" % ARCHETYPES[index])
		else:
			for texture in [state.enemy_data.portrait, state.enemy_data.battle_sprite]:
				if not FileAccess.file_exists(texture.resource_path + ".import"):
					_fail("archetype %s art was not imported: %s" % [ARCHETYPES[index], texture.resource_path])
		if not state.enemy_data.moves.is_empty():
			if not state.deck.is_empty() or state.enemy_data.deck_rule != null or state.enemy_data.action_limits.is_empty():
				_fail("move enemy still has a deck or lacks action permissions: %s" % ARCHETYPES[index])
		elif state.deck.is_empty():
			_fail("archetype %s generated an empty deck" % ARCHETYPES[index])
		if state.current_health != state.get_max_health():
			_fail("archetype %s did not start at full health" % ARCHETYPES[index])
		if not (state.enemy_data.behavior is TacticalEnemyBehavior):
			_fail("archetype %s does not use tactical intent behavior" % ARCHETYPES[index])


func _test_encounter_catalog() -> void:
	for tier in [AdventureEnums.EncounterTier.WEAK, AdventureEnums.EncounterTier.MIXED, AdventureEnums.EncounterTier.STRONG, AdventureEnums.EncounterTier.ELITE, AdventureEnums.EncounterTier.BOSS]:
		var encounter := ChapterOneEnemyCatalog.pick_encounter(tier, 12345 + tier)
		if str(encounter.get("id", "")).is_empty() or (encounter.get("enemies", []) as Array).is_empty():
			_fail("tier %d produced an empty encounter" % tier)
	for tier_and_count in [[AdventureEnums.EncounterTier.WEAK, 3], [AdventureEnums.EncounterTier.MIXED, 3], [AdventureEnums.EncounterTier.STRONG, 3]]:
		var tier := int(tier_and_count[0])
		var expected_count := int(tier_and_count[1])
		var remaining: Array = []
		var last_id := ""
		var seen := {}
		for index in range(expected_count):
			var draw := ChapterOneEnemyCatalog.draw_encounter(tier, 3100 + index, remaining, last_id)
			var entry := draw.get("encounter", {}) as Dictionary
			last_id = str(entry.get("id", ""))
			seen[last_id] = true
			remaining = draw.get("remaining_ids", []) as Array
		if seen.size() != expected_count:
			_fail("tier %d encounter bag repeated before exhaustion" % tier)


func _test_deployment() -> void:
	# 使用真实冒险布局和序列化后的入场数据，隔离危险度与随机受咒的额外生命。
	var expected := {"hungry_fish": 23, "harpoon_fish": 31, "bandit_blade": 28, "bandit_bow": 23,
		"fish_champion": 62, "fish_guard": 70, "fish_priest": 54, "phalanx": 234,
		"drowned_hunter": 69, "sunken_anchor": 106, "high_priest": 140, "abyss_scale": 291}
	var pools := {
		AdventureEnums.EncounterTier.WEAK: ChapterOneEnemyCatalog.WEAK_ENCOUNTERS,
		AdventureEnums.EncounterTier.MIXED: ChapterOneEnemyCatalog.MIXED_ENCOUNTERS,
		AdventureEnums.EncounterTier.STRONG: ChapterOneEnemyCatalog.STRONG_ENCOUNTERS,
		AdventureEnums.EncounterTier.ELITE: ChapterOneEliteSelection.POOL,
		AdventureEnums.EncounterTier.BOSS: [ChapterOneEnemyCatalog.pick_encounter(AdventureEnums.EncounterTier.BOSS, 0), ChapterOneEnemyCatalog.pick_encounter(AdventureEnums.EncounterTier.BOSS, 1)],
	}
	for tier in pools:
		for record: Dictionary in pools[tier]:
			var run := AdventureRunLifecycle.build_run(713519, AdventureDefinition.new())
			var room: AdventureRoomState = run.floor_state.rooms.filter(func(r): return r.room_type == AdventureEnums.RoomType.BOSS_BATTLE)[0]
			var name_id: String = record.id
			var lineup := record.duplicate(true)
			lineup.enemies = Array(PackedStringArray(record.enemies))
			lineup.tier = tier
			lineup.seed = 10
			lineup.enemy_configs = AdventureEnemySnapshot.generate(1, lineup.enemies)
			room.runtime_data.encounter = lineup
			room.content_revealed = true
			room.visited = true
			run.floor_state.danger = 0
			var preview := AdventureEncounterPreviewService.describe(run, room)
			var entry := AdventureBattleSetupService.try_create_payload(run, room, tier)
			if not entry.ok or preview.get("enemies", []).size() != lineup.enemies.size():
				_fail("entry " + name_id + str(entry.errors))
				continue
			var payload: Dictionary = JSON.parse_string(JSON.stringify(entry.payload))
			var c := BattleController.new()
			c.setup(AdventureBattleScenarioBuilder.build(run, payload))
			for i in c.enemy_units.size():
				var u := c.enemy_units[i]
				var id := String(u.enemy_state.enemy_data.archetype_id)
				var hp: int = expected[id]
				if preview.enemies[i].max_health != hp or u.get_max_health() != hp + u.enemy_state.curse_health_bonus:
					_fail("entry hp " + id)
				if u.is_aquatic() != (id not in ["sunken_anchor", "bandit_blade", "bandit_bow"]):
					_fail("aquatic marker " + id)
			for i in c.player_units.size():
				if not c.deploy_player_unit_at_cell(c.player_units[i], c.map_data.player_deployment_cells[i]):
					_fail("deployment " + name_id)
			if not c.start_battle():
				_fail("start " + name_id)
				continue
			c.resolve_effect_queue()
			for u in c.enemy_units:
				if u.enemy_state.intent_plan == null or u.enemy_state.intent_plan.move == null:
					_fail("missing opener " + name_id)
			var before := c.rng.state
			EnemyIntentPresentation.area_warnings(c)
			if before != c.rng.state:
				_fail("preview consumed rng " + name_id)


func _test_tenacious_fish() -> void:
	var scenario := (load("res://resources/battle/sample_battle_scenario.tres") as BattleScenario).duplicate(true) as BattleScenario
	scenario.scene_prototype = null
	scenario.enemies.clear()
	scenario.enemies.append(ChapterOneEnemyCatalog.create_enemy(&"hungry_fish", 77))
	var controller := BattleController.new()
	controller.setup(scenario)
	var fish := controller.enemy_units[0]
	ChapterOneEnemyRules.on_battle_started(controller)
	controller.push_action_frame(BattleActionFrame.create(func(): controller.apply_damage(null, fish, 999, "diagnostic", {"fixed_damage": true})))
	if not fish.is_alive() or fish.get_current_health() != 1 or fish.get_max_health() != 23:
		_fail("hungry fish did not consume tenacity while preserving base maximum health")


func _test_kraken_no_threshold_bonus() -> void:
	for case in [[0.8, 0], [0.5, 0], [0.3, 0]]:
		var scenario := (load("res://resources/battle/sample_battle_scenario.tres") as BattleScenario).duplicate(true) as BattleScenario
		scenario.scene_prototype = null
		scenario.enemies.clear()
		scenario.enemies.append(ChapterOneEnemyCatalog.create_enemy(&"kraken", 7000 + int(float(case[0]) * 100.0)))
		var controller := BattleController.new()
		controller.setup(scenario)
		var kraken: BattleUnitState = controller.enemy_units[0]
		var draw_template := load("res://resources/cards/monster_cards/approach_bite.tres") as CardData
		for index in range(3):
			kraken.draw_pile.append(draw_template)
		kraken.enemy_state.current_health = maxi(1, int(ceil(float(kraken.get_max_health()) * float(case[0]))))
		var hand_before := kraken.hand.size()
		kraken.current_ap = 4
		ChapterOneEnemyRules.on_turn_started(controller, kraken)
		var drawn := kraken.hand.size() - hand_before
		if kraken.current_ap != 4:
			_fail("kraken still multiplies AP")
		if drawn != int(case[1]):
			_fail("kraken at %.0f%% health drew %d extra cards instead of %d" % [float(case[0]) * 100.0, drawn, int(case[1])])


func _test_champion_weapon_switch() -> void:
	var scenario := (load("res://resources/battle/sample_battle_scenario.tres") as BattleScenario).duplicate(true) as BattleScenario
	scenario.scene_prototype = null
	scenario.players.clear()
	scenario.players.append(load("res://resources/characters/battle_warrior_state.tres") as CharacterState)
	scenario.enemies.clear()
	scenario.enemies.append(ChapterOneEnemyCatalog.create_enemy(&"fish_champion", 1177))
	var controller := BattleController.new()
	controller.setup(scenario)
	var player: BattleUnitState = controller.player_units[0]
	var deploy_cell := BattleHexGrid.INVALID_CELL
	for cell in controller.map_data.get_all_cells():
		if controller.map_data.is_player_deployment_cell(cell):
			deploy_cell = cell
			break
	if deploy_cell == BattleHexGrid.INVALID_CELL or not controller.deploy_player_unit_at_cell(player, deploy_cell):
		_fail("could not deploy champion-switch player")
		return

	var champion: BattleUnitState = controller.enemy_units[0]
	for candidate in BattleHexGrid.neighbors(champion.cell):
		if controller.map_data.is_valid_cell(candidate) \
				and controller.targeting.is_unit_cell_clear(player, candidate, false):
			player.set_hex_cell(candidate, controller.map_data)
			break
	controller.phase = BattleController.Phase.BATTLE
	WarriorStanceService.enter_stance(controller, champion)
	var behavior := champion.enemy_state.enemy_data.behavior as TacticalEnemyBehavior
	controller.current_unit = champion
	controller.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	champion.current_ap = 4
	champion.enemy_state.last_move_id = &"champion_parry"
	controller._lock_enemy_intent(champion)
	if not behavior.choose_action({"controller": controller}, champion).action_started or champion.current_ap != 2:
		_fail("champion charge did not execute")
	if champion.enemy_state.active_weapon_index != 1 or not WarriorStanceService.has_stance(champion):
		_fail("champion must switch without consuming the finisher")
	if not behavior.choose_action({"controller": controller}, champion).action_started or champion.current_ap != 0 or WarriorStanceService.has_stance(champion):
		_fail("whirlwind must pay another 2 AP and consume the stance")


func _test_abyss_scale() -> void:
	var c := EnemyReworkFixture.create([&"abyss_scale"])
	var boss := c.current_unit
	ChapterOneEnemyRules.on_battle_started(c)
	if boss.get_max_health() != 182 or boss.get_attack() != 6 or boss.get_attack_range() != 1:
		_fail("abyss scale baseline")
	if not boss.hand.is_empty() or boss.enemy_state.enemy_data.moves.size() != 6:
		_fail("abyss scale move catalog")
	ChapterOneEnemyRules.on_turn_ended(c, boss)
	if boss.get_current_health() != 179:
		_fail("abyss scale exhaustion")


func _test_tactical_turn() -> void:
	var scenario := (load("res://resources/battle/sample_battle_scenario.tres") as BattleScenario).duplicate(true) as BattleScenario
	scenario.scene_prototype = null
	scenario.players.clear()
	scenario.players.append(load("res://resources/characters/battle_warrior_state.tres") as CharacterState)
	scenario.enemies.clear()
	scenario.enemies.append(ChapterOneEnemyCatalog.create_enemy(&"harpoon_fish", 177))
	var controller := BattleController.new()
	controller.setup(scenario)
	var player := controller.player_units[0]
	var deploy_cell := BattleHexGrid.INVALID_CELL
	for cell in controller.map_data.get_all_cells():
		if controller.map_data.is_player_deployment_cell(cell):
			deploy_cell = cell
			break
	if deploy_cell == BattleHexGrid.INVALID_CELL or not controller.deploy_player_unit_at_cell(player, deploy_cell):
		_fail("could not deploy tactical-turn player")
		return
	var enemy := controller.enemy_units[0]
	# 固定可执行目标，避免随机出生距离使本诊断只覆盖观望。
	for cell in controller.map_data.get_cells_in_range(player.cell, 1):
		if cell != player.cell and controller.targeting.is_unit_cell_clear(enemy, cell, false):
			enemy.set_hex_cell(cell, controller.map_data)
			break
	var enemy_start_cell := enemy.cell
	if not controller.start_battle():
		_fail("could not start tactical-turn battle")
		return
	if enemy.enemy_state.intent_plan == null:
		_fail("enemy has no locked intent")
		return
	if controller.current_unit == player:
		controller.end_current_turn()
	if controller.phase == BattleController.Phase.BATTLE and controller.current_unit != player:
		_fail("enemy tactical turn did not return control to player")
	if enemy.enemy_state.action_uses.is_empty() and enemy.cell == enemy_start_cell:
		_fail("enemy tactical turn produced no public or movement state")


func _fail(message: String) -> void:
	_exit_code = 1
	push_error("CHAPTER_ONE_ENEMY_DIAG: " + message)
