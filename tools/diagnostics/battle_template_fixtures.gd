extends RefCounted
class_name BattleTemplateFixtures

## 只调整诊断队伍的起点，不把随机的祭坛、宝箱等改成战斗，也不重抽遭遇。
static func enter_normal_battle(session: AdventureSessionService) -> Dictionary:
	var floor_state := session.current_run.floor_state
	for room in floor_state.get_adjacent_rooms():
		if room.room_type == AdventureEnums.RoomType.NORMAL_BATTLE:
			return session.request_move(room.room_id)
	for room in floor_state.rooms:
		if room.room_type != AdventureEnums.RoomType.NORMAL_BATTLE:
			continue
		var adjacent := floor_state.get_adjacent_rooms(room.room_id)
		if not adjacent.is_empty():
			floor_state.current_room_id = adjacent[0].room_id
			return session.request_move(room.room_id)
	return {"ok": false, "message": "未生成可进入的普通战斗格。"}


static func map_from_rows(rows: PackedStringArray) -> BattleMapData:
	var map := BattleMapData.new()
	map.layout_rows = rows
	map.rebuild_layout_geometry()
	return map

static func make_controller(rows: PackedStringArray, player_cell: Vector2i, enemy_cells: Array[Vector2i]) -> BattleController:
	var scenario := (load("res://resources/battle/sample_battle_scenario.tres") as BattleScenario).duplicate(true) as BattleScenario
	scenario.scene_prototype = null
	var c := BattleController.new()
	c.setup(scenario)
	c.map_data = map_from_rows(rows)
	c.surface_state.setup(c.map_data)
	for unit in c.units:
		unit.is_deployed = false
	c.player_units[0].is_deployed = true
	c.player_units[0].set_hex_cell(player_cell, c.map_data)
	for index in range(mini(enemy_cells.size(), c.enemy_units.size())):
		c.enemy_units[index].is_deployed = true
		c.enemy_units[index].set_hex_cell(enemy_cells[index], c.map_data)
	c.phase = BattleController.Phase.BATTLE
	c.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	c.current_unit = c.player_units[0]
	c.current_unit.current_ap = 20
	return c

static func set_flying(unit: BattleUnitState, enabled: bool) -> void:
	unit.character_state = (load("res://resources/characters/battle_druid_state.tres") as CharacterState).duplicate(true) as CharacterState
	unit.character_state.weapon_equipment = load("res://resources/items/druid_rise_eagle.tres") as EquipmentData
	unit.druid_transformed = enabled
	unit.equipment_runtime_states.clear()
