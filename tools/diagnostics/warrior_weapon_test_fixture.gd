extends RefCounted
class_name WarriorWeaponTestFixture

## 战士诊断共享夹具：真实控制器／装备实例，耐久木桩避免无关敌人特性干扰断言。
static func create(weapon: String) -> Dictionary:
	var c := BattleController.new()
	c.setup(load("res://resources/battle/sample_battle_scenario.tres"))
	c.phase = BattleController.Phase.BATTLE
	var u: BattleUnitState = c.player_units[0]
	var e: BattleUnitState = c.enemy_units[0]
	c.current_unit = u
	c.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	u.statuses.clear()
	u.turn_serial = 1
	u.current_ap = 10
	u.character_state.weapon_equipment = load("res://resources/items/%s.tres" % weapon).duplicate(true)
	u.character_state.weapon_face = 0
	u.character_state.reserve_weapon_equipment = load("res://resources/items/heavy_greatsword.tres").duplicate(true)
	u.equipment_runtime_states.clear()
	u.set_hex_cell(Vector2i(2, 4), c.map_data)
	u.is_deployed = true
	e.enemy_state.enemy_data = EnemyData.new()
	e.enemy_state.fixed_max_health_override = 1000
	e.enemy_state.damage_reduction = 0
	e.enemy_state.danger_damage_bonus_percent = 0
	e.set_current_health(1000)
	e.statuses.clear()
	e.set_hex_cell(Vector2i(3, 4), c.map_data)
	e.is_deployed = true
	c.push_action_frame(BattleActionFrame.create(Callable(BattleTurnPhaseService, "initialize_current_weapon"), [c, u]))
	return {"c": c, "u": u, "e": e, "weapon": u.character_state.weapon_equipment}
