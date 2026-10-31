extends RefCounted
class_name EnemyReworkFixture

## 专项诊断使用固定空战场，避免随机出生、地形和抽牌掩盖规则断言。
static func create(archetypes: Array[StringName]) -> BattleController:
	var scenario := load("res://resources/battle/sample_battle_scenario.tres").duplicate(true) as BattleScenario
	scenario.enemies.clear()
	for id in archetypes:
		scenario.enemies.append(ChapterOneEnemyCatalog.create_enemy(id, 17))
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
