extends Node

class StealthListener extends EquipmentEffect:
	var calls := 0

	func on_ranger_stealth_entered(_owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, _runtime: EquipmentRuntimeState, _context: Dictionary = {}) -> void:
		calls += 1


var _exit_code := 0


func _ready() -> void:
	_test_stealth_modifies_only_ranger_threat_and_not_traps()
	_test_real_stealth_entry_only_notifies_once()
	_test_shared_stealth()
	print("RANGER_STEALTH_BLEND_DIAG: completed")
	get_tree().quit(_exit_code)


func _test_stealth_modifies_only_ranger_threat_and_not_traps() -> void:
	var f := _fixture()
	var base_threat: int = f.r.get_threat_level()
	if not f.r.enter_stealth():
		_fail("threat: fixture ranger could not enter stealth")
		return
	if f.r.get_threat_level() != maxi(0, base_threat - 1):
		_fail("threat: stealth did not contribute exactly -1 to computed ranger threat")
	f.r.threat_level_modifier = -9
	if f.r.get_threat_level() != 0:
		_fail("threat: stealth did not retain the computed-threat lower clamp")
	f.r.is_deployed = true
	f.r.set_hex_cell(Vector2i(2, 2), f.c.map_data)
	f.c.apply_advanced_surface(Vector2i(3, 2), BattleSurfaceState.Element.ICE)
	var trap: BattleObjectState = f.c.place_elemental_trap(f.r, Vector2i(3, 2))
	if trap == null or trap.get_threat_level() != 1:
		_fail("threat: elemental trap was coupled to its stealthed owner's threat")


func _test_real_stealth_entry_only_notifies_once() -> void:
	var f := _fixture()
	var listener := StealthListener.new()
	var equipment := EquipmentData.new()
	equipment.passive_effects.append(listener)
	f.r.character_state.weapon_equipment = equipment
	f.r.get_equipment_runtime_state(equipment)
	f.r.turn_serial = 7
	if not f.r.enter_stealth():
		_fail("stealth entry: real entry was rejected")
		return
	f.c.resolve_effect_queue()
	var expiry: int = f.r.stealth_expires_turn_serial
	if listener.calls != 1:
		_fail("stealth entry: expected exactly one callback")
	if f.r.enter_stealth() or f.r.stealth_expires_turn_serial != expiry or listener.calls != 1:
		_fail("stealth entry: repeated entry refreshed duration or notified listeners")


func _fixture() -> Dictionary:
	var scenario := (load("res://resources/battle/sample_battle_scenario.tres") as BattleScenario).duplicate(true) as BattleScenario
	var controller := BattleController.new()
	controller.setup(scenario)
	var ranger := _find_ranger(controller)
	controller.phase = BattleController.Phase.BATTLE
	controller.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	controller.current_unit = ranger
	ranger.is_deployed = true
	ranger.current_ap = 6
	ranger.turn_serial = 1
	return {"c": controller, "r": ranger}


func _find_ranger(controller: BattleController) -> BattleUnitState:
	for unit in controller.player_units:
		if unit.is_ranger():
			return unit
	return null


func _fail(message: String) -> void:
	_exit_code = 1
	push_error("RANGER_STEALTH_BLEND_DIAG: " + message)
	print("ERROR: " + message)


func _test_shared_stealth() -> void:
	var f := _fixture()
	var c: BattleController = f.c
	var enemy := c.enemy_units[0]
	var player: BattleUnitState = f.r
	player.set_hex_cell(Vector2i(1, 2), c.map_data)
	enemy.set_hex_cell(Vector2i(4, 2), c.map_data)
	var threat := enemy.get_threat_level()
	if not enemy.enter_stealth() or enemy.get_threat_level() != maxi(0, threat - 1) or c.is_unit_concealed(enemy):
		_fail("enemy stealth must remain targetable and lower threat")
	if not c.apply_transfer_to_cell(player, Vector2i(3, 2)) or enemy.is_stealthed():
		_fail("transfer landing adjacent reveals enemy")
	enemy.enter_stealth()
	c.push_action_frame(BattleActionFrame.create(func():
		if not c.should_cancel_hostile_effect(player, enemy) or not c.should_cancel_hostile_effect(player, enemy):
			_fail("dodge covers both hits of an action")))
	if enemy.is_stealthed() or c.should_cancel_hostile_effect(player, enemy):
		_fail("next independent action must not be cancelled")
	enemy.enter_stealth()
	c.push_action_frame(BattleActionFrame.create(func():
		for hit in range(2):
			if c.consume_ranger_stealth_for_attack(enemy) != 1.5:
				_fail("ambush multiplier must last the whole action")))
	if c.consume_ranger_stealth_for_attack(enemy) != 1.0:
		_fail("ambush bonus remains after the action")
	player.set_hex_cell(Vector2i(1, 2), c.map_data)
	enemy.enter_stealth()
	var hidden := EnemyInspectionModel.build(enemy, c)
	if not hidden.intent_rows.is_empty() or hidden.compact_text != "潜行中":
		_fail("stealth leaks intention details")
	c.force_move_toward(player, enemy.cell, 2, enemy)
	if player.cell != Vector2i(3, 2) or enemy.is_stealthed() or not player.first_step_available:
		_fail("forced movement reveals adjacent enemy without spending a basic move")
	player.set_hex_cell(Vector2i(1, 2), c.map_data)
	player.enter_stealth()
	if not c.apply_transfer_to_cell(player, Vector2i(3, 2)) or not player.is_stealthed():
		_fail("stealthed mover must not reveal itself")
