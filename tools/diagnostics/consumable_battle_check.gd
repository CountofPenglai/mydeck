extends Node

var failures := 0

func _ready() -> void:
	var scenario := (load("res://resources/battle/sample_battle_scenario.tres") as BattleScenario).duplicate(true) as BattleScenario
	var c := BattleController.new()
	c.setup(scenario)
	var unit := c.player_units[0]
	var enemy := c.enemy_units[0]
	c.phase = BattleController.Phase.BATTLE
	c.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	c.current_unit = unit
	unit.is_deployed = true
	enemy.is_deployed = true
	unit.turn_serial = 1
	unit.current_ap = 3
	unit.set_hex_cell(Vector2i(1, 3), c.map_data)
	enemy.set_hex_cell(Vector2i(3, 3), c.map_data)
	_equip(unit, &"stone")
	var armor := unit.get_armor_stacks()
	_check(ConsumableBattleService.use(c, unit, 0), "stone plays")
	_check(unit.get_armor_stacks() == armor + 8 and unit.ranger_state.used_consumable_this_turn and unit.character_state.consumable_slots[0] == null, "stone grants armor and consumes slot")
	_equip(unit, &"blast")
	_check(not ConsumableBattleService.use(c, unit, 0, enemy.cell), "second item blocked this turn")
	unit.ranger_state.start_turn(2)
	var hp := enemy.get_current_health()
	_check(not ConsumableBattleService.use(c, unit, 0, Vector2i(99, 99)), "invalid target does not consume")
	_check(unit.character_state.consumable_slots[0] != null and not unit.ranger_state.used_consumable_this_turn, "invalid target preserves item and allowance")
	_check(ConsumableBattleService.use(c, unit, 0, enemy.cell), "blast plays")
	_check(enemy.get_current_health() < hp, "blast damages character")
	unit.ranger_state.start_turn(3)
	_equip(unit, &"giant")
	var before := unit.build_strike_profile_object("weapon")
	_check(ConsumableBattleService.use(c, unit, 0), "giant plays")
	var after := unit.build_strike_profile_object("weapon")
	_check(after.primary_damage_bonus == before.primary_damage_bonus + 3 and unit.get_attack_range("weapon") == before.primary_range + 1, "giant modifies melee damage and range")
	unit.ranger_state.start_turn(4)
	_equip(unit, &"small")
	_check(ConsumableBattleService.use(c, unit, 0), "small plays")
	_check(unit.get_status("consumable_giant") == null and unit.get_damage_reduction() >= 2, "small replaces giant and grants reduction")
	unit.ranger_state.start_turn(5)
	_equip(unit, &"haste")
	var ap := unit.current_ap
	_check(ConsumableBattleService.use(c, unit, 0), "haste plays")
	_check(unit.current_ap == ap + 1, "haste gives immediate AP")
	var haste := unit.get_status("consumable_haste")
	unit.turn_serial = 6
	haste.on_turn_start(unit, {})
	unit.ranger_state.start_turn(6)
	_equip(unit, &"haste")
	_check(ConsumableBattleService.use(c, unit, 0), "haste can be refreshed on the next turn")
	haste = unit.get_status("consumable_haste")
	var refreshed_ap := unit.current_ap
	haste.on_turn_start(unit, {})
	haste.on_turn_start(unit, {})
	_check(unit.current_ap == refreshed_ap + 1, "refreshed haste grants only one next-turn AP")
	unit.turn_serial = 7
	haste.on_turn_end(unit, {})
	_check(haste.stacks == 0, "refreshed haste expires at next turn end")
	print("CONSUMABLE_BATTLE: %d failures" % failures)
	get_tree().quit(1 if failures else 0)

func _equip(unit: BattleUnitState, id: StringName) -> void:
	unit.character_state.consumable_slots[0] = AdventurePotionService.find_recipe(id)

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", label)
