extends Node

var _exit_code := 0


func _ready() -> void:
	var controller := _build_controller()
	if controller == null:
		get_tree().quit(1)
		return
	var warrior := _find_warrior(controller)
	var enemy := _find_enemy(controller)
	if warrior == null or enemy == null:
		_fail("WARRIOR_COMMON: missing diagnostic units")
		get_tree().quit(_exit_code)
		return
	_prepare_combat(controller, warrior, enemy)
	_test_resources_are_common_and_reward_eligible(warrior)
	_test_defensive_pursuit(controller, warrior, enemy)
	_test_unfinished_guard(controller, warrior)
	_test_turning_slash(controller, warrior, enemy)
	_test_field_refit(controller, warrior, enemy)
	_test_advance_retreat(controller, warrior, enemy)
	print("WARRIOR_COMMON: completed")
	get_tree().quit(_exit_code)


func _test_resources_are_common_and_reward_eligible(warrior: BattleUnitState) -> void:
	var reward_ids: Dictionary = {}
	var reward_service := AdventureRewardService.new()
	for candidate in reward_service.get_card_candidates(CardEnums.CardClass.WARRIOR, CardEnums.Rarity.COMMON, 20260920, 4, 99):
		reward_ids[str(candidate.get("card_id", ""))] = true
	for resource_name in [
		"warrior_defensive_pursuit",
		"warrior_unfinished_guard",
		"warrior_turning_slash",
		"warrior_field_refit",
		"warrior_advance_retreat",
	]:
		var card := load("res://resources/cards/%s.tres" % resource_name) as CardData
		if card == null:
			_fail("WARRIOR_COMMON: missing common card %s" % resource_name)
		elif card.rarity != CardEnums.Rarity.COMMON or not card.can_appear_in_rewards():
			_fail("WARRIOR_COMMON: %s is not reward-eligible common" % resource_name)
		elif not reward_ids.has(str(card.card_id)):
			_fail("WARRIOR_COMMON: %s is absent from actual Warrior common rewards" % resource_name)
		for starter_card in warrior.draw_pile + warrior.hand + warrior.discard_pile:
			if starter_card != null and starter_card.card_name == card.card_name:
				_fail("WARRIOR_COMMON: %s incorrectly entered the starter deck" % resource_name)


func _test_defensive_pursuit(controller: BattleController, warrior: BattleUnitState, enemy: BattleUnitState) -> void:
	var template := load("res://resources/cards/warrior_defensive_pursuit.tres") as CardData
	if template == null:
		return
	_reset(warrior, enemy)
	var normal := template.duplicate() as CardData
	if normal.requires_weapon_choice({"play_mode": CardEnums.CardPlayMode.NORMAL}):
		_fail("WARRIOR_COMMON: defensive pursuit normal mode requested a weapon choice")
	if not normal.requires_weapon_choice({"play_mode": CardEnums.CardPlayMode.MOMENTUM}):
		_fail("WARRIOR_COMMON: defensive pursuit momentum mode did not request a weapon choice")
	warrior.hand.append(normal)
	warrior.current_ap = 10
	if not controller.play_card(warrior, normal, [warrior]) or warrior.get_armor_stacks() != 5:
		_fail("WARRIOR_COMMON: defensive pursuit normal did not grant exactly 5 armor")
	_reset(warrior, enemy)
	var unavailable := template.duplicate() as CardData
	warrior.discard_pile.append(unavailable)
	warrior.current_ap = 7
	if controller.play_card(warrior, unavailable, [enemy], {}, CardEnums.CardPlayMode.MOMENTUM) or warrior.current_ap != 7:
		_fail("WARRIOR_COMMON: defensive pursuit allowed momentum without armor")
	_reset(warrior, enemy)
	warrior.gain_armor(warrior.get_armor_limit() + 6, {"controller": controller})
	var momentum := template.duplicate() as CardData
	warrior.discard_pile.append(momentum)
	warrior.current_ap = 10
	var health_before := enemy.get_current_health()
	if not controller.play_card(warrior, momentum, [enemy], {}, CardEnums.CardPlayMode.MOMENTUM):
		_fail("WARRIOR_COMMON: defensive pursuit momentum play failed")
	elif warrior.get_armor_stacks() != warrior.get_armor_limit() or enemy.get_current_health() > health_before - 12:
		_fail("WARRIOR_COMMON: defensive pursuit did not consume excess armor for +12 strike")


func _test_unfinished_guard(controller: BattleController, warrior: BattleUnitState) -> void:
	var template := load("res://resources/cards/warrior_unfinished_guard.tres") as CardData
	if template == null:
		return
	_reset(warrior)
	var normal := template.duplicate() as CardData
	warrior.hand.append(normal)
	warrior.current_ap = 10
	if not controller.play_card(warrior, normal, [warrior]) or warrior.get_armor_stacks() != 5:
		_fail("WARRIOR_COMMON: unfinished guard normal did not grant 5 armor")
	_reset(warrior)
	var unavailable := template.duplicate() as CardData
	warrior.discard_pile.append(unavailable)
	warrior.current_ap = 7
	if controller.play_card(warrior, unavailable, [warrior], {}, CardEnums.CardPlayMode.MOMENTUM) or warrior.current_ap != 7:
		_fail("WARRIOR_COMMON: unfinished guard allowed momentum below armor limit")
	_reset(warrior)
	var a := _dummy_card()
	var b := _dummy_card()
	var guard := template.duplicate() as CardData
	warrior.exiled_pile.assign([a, b])
	warrior.hand.assign([guard])
	if controller.play_card(warrior, guard, [warrior], {"ordered_discard_cards": [a, a]}) or warrior.current_ap != 10:
		_fail("WARRIOR_COMMON: rejected duplicate must not pay")
	if not controller.play_card(warrior, guard, [warrior], {"ordered_discard_cards": [a, b]}) or warrior.get_armor_stacks() != 7:
		_fail("WARRIOR_COMMON: recover two for seven armor")
	if guard.has_momentum or not warrior.has_card_in_discard(a) or not warrior.has_card_in_discard(b):
		_fail("WARRIOR_COMMON: recovered cards enter discard without granting momentum")


func _test_turning_slash(controller: BattleController, warrior: BattleUnitState, enemy: BattleUnitState) -> void:
	var template := load("res://resources/cards/warrior_turning_slash.tres") as CardData
	if template == null:
		return
	_reset(warrior, enemy)
	_ensure_spare_weapon(warrior)
	var card := template.duplicate() as CardData
	warrior.hand.append(card)
	warrior.current_ap = 10
	var weapon_before := warrior.character_state.weapon_equipment
	var health_before := enemy.get_current_health()
	if not controller.play_card(warrior, card, [enemy]):
		_fail("WARRIOR_COMMON: turning slash play failed")
	elif warrior.character_state.weapon_equipment == weapon_before or enemy.get_current_health() > health_before - 1:
		_fail("WARRIOR_COMMON: turning slash missed strike or switch")
	_reset(warrior, enemy)
	warrior.character_state.reserve_weapon_equipment = null
	var failed_switch := template.duplicate() as CardData
	warrior.hand.append(failed_switch)
	warrior.current_ap = 10
	health_before = enemy.get_current_health()
	if not controller.play_card(warrior, failed_switch, [enemy]) or enemy.get_current_health() >= health_before:
		_fail("WARRIOR_COMMON: turning slash lost its first strike when the switch failed")


func _test_field_refit(controller: BattleController, warrior: BattleUnitState, enemy: BattleUnitState) -> void:
	_reset(warrior, enemy)
	var card := CardRegistry.get_card(CardIds.WARRIOR_FIELD_REFIT)
	var reserve := warrior.character_state.reserve_weapon_equipment
	warrior.character_state.reserve_weapon_equipment = null
	warrior.hand.assign([card])
	warrior.draw_pile.assign([_dummy_card()])
	var health := enemy.get_current_health()
	if not controller.play_card(warrior, card, [enemy]) or warrior.current_ap != 8 or not WarriorStanceService.has_stance(warrior):
		_fail("WARRIOR_COMMON: field refit attack needs no reserve")
	if not warrior.hand.is_empty() or enemy.get_current_health() >= health:
		_fail("WARRIOR_COMMON: refit strikes without drawing")
	if controller.can_play_card_with_mode(warrior, card, CardEnums.CardPlayMode.MOMENTUM):
		_fail("WARRIOR_COMMON: refit momentum requires reserve")
	warrior.character_state.reserve_weapon_equipment = reserve
	_ensure_spare_weapon(warrior)
	var weapon := warrior.character_state.reserve_weapon_equipment
	if not controller.play_card(warrior, card, [warrior], {}, CardEnums.CardPlayMode.MOMENTUM) or warrior.current_ap != 8 or warrior.character_state.weapon_equipment != weapon:
		_fail("WARRIOR_COMMON: refit switches only in free momentum mode")


func _test_advance_retreat(controller: BattleController, warrior: BattleUnitState, enemy: BattleUnitState) -> void:
	var template := load("res://resources/cards/warrior_advance_retreat.tres") as CardData
	if template == null:
		return
	_reset(warrior, enemy)
	warrior.remove_status("warrior_stance")
	var steady := template.duplicate() as CardData
	warrior.hand.append(steady)
	warrior.current_ap = 10
	if not controller.play_card(warrior, steady, [enemy]):
		_fail("WARRIOR_COMMON: ordinary advance retreat failed")
	if not WarriorStanceService.has_stance(warrior) or warrior.get_armor_stacks() != 4 or warrior.current_ap != 8:
		_fail("WARRIOR_COMMON: ordinary mode must grant stance + 4 armor for 2 AP")
	_reset(warrior, enemy)
	WarriorStanceService.enter_stance(controller, warrior)
	var strong := template.duplicate() as CardData
	warrior.hand.append(strong)
	warrior.current_ap = 10
	var health_before := enemy.get_current_health()
	var expected_damage := warrior.build_strike_profile_object().primary_base_damage + warrior.build_strike_profile_object().primary_damage_bonus + 5
	if not controller.play_card(warrior, strong, [enemy]):
		_fail("WARRIOR_COMMON: finisher advance retreat failed")
	if WarriorStanceService.has_stance(warrior) or warrior.get_armor_stacks() != 0 or warrior.current_ap != 8:
		_fail("WARRIOR_COMMON: finisher must end stance without armor for 2 AP")
	if health_before - enemy.get_current_health() != expected_damage:
		_fail("WARRIOR_COMMON: finisher must grant exactly +5 damage")


func _build_controller() -> BattleController:
	var scenario := load("res://resources/battle/sample_battle_scenario.tres") as BattleScenario
	if scenario == null:
		_fail("WARRIOR_COMMON: failed to load scenario")
		return null
	var controller := BattleController.new()
	controller.setup(scenario)
	return controller


func _find_warrior(controller: BattleController) -> BattleUnitState:
	for unit in controller.units:
		if unit != null and unit.get_character_class() == CardEnums.CardClass.WARRIOR:
			return unit
	return null


func _find_enemy(controller: BattleController) -> BattleUnitState:
	for unit in controller.units:
		if unit != null and unit.faction == BattleUnitState.Faction.ENEMY:
			return unit
	return null


func _prepare_combat(controller: BattleController, warrior: BattleUnitState, enemy: BattleUnitState) -> void:
	controller.phase = BattleController.Phase.BATTLE
	controller.current_unit = warrior
	controller.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	warrior.set_hex_cell(Vector2i(3, 3), controller.map_data)
	warrior.is_deployed = true
	enemy.set_hex_cell(Vector2i(4, 3), controller.map_data)
	warrior.ensure_initialized(controller.config, controller.rng)
	warrior.turn_serial = 1


func _reset(warrior: BattleUnitState, enemy: BattleUnitState = null) -> void:
	warrior.hand.clear()
	warrior.draw_pile.clear()
	warrior.discard_pile.clear()
	warrior.exiled_pile.clear()
	warrior.statuses.clear()
	warrior.current_ap = 10
	if enemy != null:
		enemy.statuses.clear()
		enemy.set_current_health(enemy.get_max_health())


func _ensure_spare_weapon(warrior: BattleUnitState) -> void:
	if warrior.character_state.reserve_weapon_equipment == null:
		warrior.character_state.reserve_weapon_equipment = load("res://resources/items/training_sword.tres") as EquipmentData


func _dummy_card() -> CardData:
	return (load("res://resources/cards/battle_slam.tres") as CardData).duplicate() as CardData


func _fail(message: String) -> void:
	push_error(message)
	_exit_code = 1
