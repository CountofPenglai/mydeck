extends Node

## 从实际冒险载入灰垒全部编队，验证布阵、读档、开战、敌人自动行动和再次声明。
const POOLS := {
	AdventureEnums.EncounterTier.WEAK: ChapterTwoEnemyCatalog.WEAK_ENCOUNTERS,
	AdventureEnums.EncounterTier.MIXED: ChapterTwoEnemyCatalog.MIXED_ENCOUNTERS,
	AdventureEnums.EncounterTier.STRONG: ChapterTwoEnemyCatalog.STRONG_ENCOUNTERS,
	AdventureEnums.EncounterTier.ELITE: ChapterTwoEnemyCatalog.ELITE_ENCOUNTERS,
	AdventureEnums.EncounterTier.BOSS: [ {"id": "gray_bastion_paladin_boss", "enemies": ["gray_bastion_paladin"]} ],
}
const EXPECTED_HP := {
	&"standard_bearer": 87, &"punishment_knight": 118,
	&"holy_bastion_commander": 100, &"siege_shield": 66, &"siege_hammer": 61, &"siege_bomber": 39,
	&"field_priest": 32, &"gray_shield_guard": 42, &"holy_spearman": 62, &"fortress_crossbow": 29,
	&"spectral_knight": 273, &"gray_bastion_paladin": 155,
}
var failures := 0
var visited := 0


func _ready() -> void:
	var totals := {"banner_spearhead": 191, "penitent_wall": 192, "punishment_banner": 205, "crossbow_square": 142}
	for group in ChapterTwoEnemyCatalog.STRONG_ENCOUNTERS:
		var total := 0
		for id in group.enemies:
			total += EXPECTED_HP[id]
		if total != totals.get(group.id, -1):
			_fail(group.id, "unexpected strong lineup")
		totals.erase(group.id)
	for missing in totals:
		_fail(missing, "missing strong lineup")
	for group in ChapterTwoEnemyCatalog.MIXED_ENCOUNTERS:
		if group.enemies.has(&"standard_bearer"):
			_fail(group.id, "bearer in mixed pool")
	for tier in POOLS:
		for lineup in POOLS[tier]:
			_play(lineup.duplicate(true), tier)
	print("CHAPTER_TWO_ENCOUNTERS: %d lineups, %d failures" % [visited, failures])
	get_tree().quit(failures)


func _play(lineup: Dictionary, tier: int) -> void:
	var run := AdventureRunLifecycle.build_run(79313 + visited, AdventureDefinition.new())
	run.floor_index = 1
	run.floor_state.danger = 0
	var room: AdventureRoomState = run.floor_state.rooms.filter(func(r): return r.room_type == AdventureEnums.RoomType.BOSS_BATTLE)[0]
	lineup.enemies = Array(PackedStringArray(lineup.enemies))
	lineup.tier = tier
	lineup.seed = 10
	lineup.enemy_configs = AdventureEnemySnapshot.generate(2, lineup.enemies)
	room.runtime_data.encounter = lineup
	room.content_revealed = true
	room.visited = true
	var preview := AdventureEncounterPreviewService.describe(run, room)
	var entry := AdventureBattleSetupService.try_create_payload(run, room, tier)
	if not entry.ok or preview.get("enemies", []).size() != lineup.enemies.size():
		_fail(lineup.id, "entry " + str(entry.errors))
		return
	var payload: Dictionary = JSON.parse_string(JSON.stringify(entry.payload))
	var c := BattleController.new()
	c.setup(AdventureBattleScenarioBuilder.build(run, payload))
	if c.enemy_units.size() != lineup.enemies.size():
		_fail(lineup.id, "spawn count")
		return
	for i in c.enemy_units.size():
		var u := c.enemy_units[i]
		var id := u.enemy_state.enemy_data.archetype_id
		var expected: int = EXPECTED_HP.get(id, preview.enemies[i].max_health)
		if preview.enemies[i].max_health != expected or u.get_max_health() != expected + u.enemy_state.curse_health_bonus:
			_fail(lineup.id, "health " + id)
		if not u.enemy_state.battle_curse_id.is_empty() and not u.has_status("enemy_curse_" + u.enemy_state.battle_curse_id):
			_fail(lineup.id, "passive curse")
	for i in c.player_units.size():
		if not c.deploy_player_unit_at_cell(c.player_units[i], c.map_data.player_deployment_cells[i]):
			_fail(lineup.id, "deployment")
	if not c.start_battle():
		_fail(lineup.id, "battle start")
		return
	visited += 1
	# 每次玩家放弃行动，控制器必须自动完成整批敌人的结算并再次交回控制权。
	for i in 16:
		if c.phase == BattleController.Phase.ENDED or c.battle_round > 3:
			break
		if c.current_unit == null or c.current_unit.faction != BattleUnitState.Faction.PLAYER or c.is_resolving_actions():
			_fail(lineup.id, "unexpected pause " + str(c.turn_flow_state))
			return
		var rng := c.rng.state
		EnemyIntentPresentation.area_warnings(c)
		if c.rng.state != rng:
			_fail(lineup.id, "warning consumed RNG")
		c.end_current_turn()
		# 放弃行动时手牌会逐轮积累，按真实弃牌流程交回控制权。
		if c.turn_flow_state == BattleController.TurnFlowState.DISCARD_PENDING:
			var count := c.current_unit.hand.size() - c.current_unit.get_hand_limit(c.config)
			if count <= 0 or not c.resolution_runner.submit_hand_card_choice(c.current_unit.hand.slice(0, count)):
				_fail(lineup.id, "discard to limit")
				return
	if c.resolution_runner.resolution_failed or (c.phase == BattleController.Phase.BATTLE and c.battle_round < 4):
		_fail(lineup.id, "auto turns stalled")


func _fail(id: String, message: String) -> void:
	failures += 1
	printerr("CHAPTER_TWO_ENCOUNTERS: FAIL ", id, " ", message)
