extends RefCounted
class_name EnemyReworkFixture

## 专项诊断使用固定空战场，避免随机出生、地形和抽牌掩盖规则断言。
static func create(archetypes: Array[StringName], chapter := 1) -> BattleController:
	var scenario := load("res://resources/battle/sample_battle_scenario.tres").duplicate(true) as BattleScenario
	# 战后提交会写回角色来源。每次新建场景也要隔离外部角色资源。
	for index in scenario.players.size():
		scenario.players[index] = scenario.players[index].duplicate(true)
	scenario.enemies.clear()
	for id in archetypes:
		scenario.enemies.append(EnemyCatalogRouter.create_enemy(chapter, id, 17))
	var c := BattleController.new()
	c.setup(scenario)
	c.map_data = BattleMapData.new()
	c.battle_objects.clear()
	c.surface_state = BattleSurfaceState.new()
	c.surface_state.setup(c.map_data)
	for unit in c.units:
		unit.is_deployed = false
		unit.statuses.clear()
	var player := c.player_units[0]
	player.is_deployed = true
	player.set_hex_cell(Vector2i(6, 4), c.map_data)
	for i in range(c.enemy_units.size()):
		var u := c.enemy_units[i]
		u.is_deployed = true
		u.set_hex_cell(Vector2i(3, 4 + i), c.map_data)
		u.current_ap = 4
	c.phase = BattleController.Phase.BATTLE
	c.current_unit = c.enemy_units[0]
	c.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	return c


## 视觉与规则检查都从真实的冒险入口取得同一份大教堂布局。
static func cathedral_entry(run: PartyRunState) -> Dictionary:
	run.floor_index = 1
	var room: AdventureRoomState = run.floor_state.rooms.filter(func(r): return r.room_type == AdventureEnums.RoomType.BOSS_BATTLE)[0]
	room.runtime_data.encounter = {
		"id": "gray_bastion_paladin_boss", "tier": AdventureEnums.EncounterTier.BOSS, "seed": 10,
		"enemies": ["gray_bastion_paladin"], "enemy_configs": AdventureEnemySnapshot.generate(2, ["gray_bastion_paladin"]),
	}
	room.content_revealed = true
	room.visited = true
	run.floor_state.danger = 0
	return AdventureBattleSetupService.try_create_payload(run, room, AdventureEnums.EncounterTier.BOSS)
