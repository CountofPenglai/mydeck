extends Node

var _exit_code := 0


func _ready() -> void:
	var scenario := load("res://resources/battle/sample_battle_scenario.tres") as BattleScenario
	if scenario == null:
		_fail("DRUID_DIAG: failed to load sample battle scenario")
		get_tree().quit(_exit_code)
		return

	var controller := BattleController.new()
	controller.setup(scenario)
	_deploy_players(controller)
	if not controller.start_battle():
		_fail("DRUID_DIAG: failed to start battle")
		get_tree().quit(_exit_code)
		return

	var druid := _find_druid(controller)
	if druid == null:
		_fail("DRUID_DIAG: no druid unit in sample battle")
		get_tree().quit(_exit_code)
		return

	var guard := 0
	while controller.current_unit != druid and guard < 12 and controller.phase == BattleController.Phase.BATTLE:
		controller.end_current_turn()
		guard += 1

	if controller.current_unit != druid:
		_fail("DRUID_DIAG: could not advance to druid turn")
		get_tree().quit(_exit_code)
		return
	if druid.hand.is_empty():
		_fail("DRUID_DIAG: druid has empty hand")
		get_tree().quit(_exit_code)
		return
	_test_moonlight_targets(controller, druid)

	var hand_before := druid.hand.size()
	var mana_before := druid.mana_zone.size()
	var mana_balance_before := druid.get_available_mana()
	var selected_card: CardData = druid.hand.back() as CardData
	if not controller.use_druid_prepare_transform(druid, selected_card):
		_fail("DRUID_DIAG: prepare transform returned false")
		get_tree().quit(_exit_code)
		return

	if not druid.druid_transformed:
		_fail("DRUID_DIAG: druid did not transform")
	if druid.hand.size() != hand_before - 1:
		_fail("DRUID_DIAG: prepare did not consume exactly one hand card")
	if druid.mana_zone.size() != mana_before + 1:
		_fail("DRUID_DIAG: prepare did not add exactly one mana-zone card")
	elif druid.mana_zone.back() != selected_card:
		_fail("DRUID_DIAG: selected hand card was not placed into mana zone")
	if druid.get_available_mana() != mana_balance_before + druid.druid_state.production(selected_card):
		_fail("DRUID_DIAG: preparation entry did not grant the selected card production")
	_test_transformed_damage_reduction(druid)
	_test_beast_strike(controller, druid)

	print("DRUID_DIAG: completed")
	get_tree().quit(_exit_code)


func _test_transformed_damage_reduction(druid: BattleUnitState) -> void:
	druid.set_druid_transformed(false)
	var upright_reduction := druid.get_damage_reduction()
	druid.set_druid_transformed(true)
	if druid.get_damage_reduction() != upright_reduction + 1:
		_fail("DRUID_DIAG: transformed druid did not gain exactly 1 damage reduction")
	druid.set_druid_transformed(false)
	if druid.get_damage_reduction() != upright_reduction:
		_fail("DRUID_DIAG: druid retained transformed damage reduction after reverting")


func _test_moonlight_targets(controller: BattleController, druid: BattleUnitState) -> void:
	var moonlight := load("res://resources/cards/druid_moonlit_mend.tres") as CardData
	var ordinary_attack := load("res://resources/cards/battle_slam.tres") as CardData
	var ally := _find_other_player(controller, druid)
	var enemy: BattleUnitState = controller.enemy_units[0] if not controller.enemy_units.is_empty() else null
	if moonlight == null or ordinary_attack == null or ally == null or enemy == null:
		_fail("DRUID_DIAG: moonlight target diagnostic resources missing")
		return

	ally.set_hex_cell(Vector2i(druid.cell.x + 1, druid.cell.y), controller.map_data)
	enemy.set_hex_cell(Vector2i(druid.cell.x + 2, druid.cell.y), controller.map_data)
	if controller.can_preview_card_targets(druid, moonlight, [ally]):
		_fail("DRUID_DIAG: moonlight incorrectly accepted an allied target")
	if not controller.can_preview_card_targets(druid, moonlight, [enemy]):
		_fail("DRUID_DIAG: moonlight rejected an enemy target")
	if controller.can_preview_card_targets(druid, ordinary_attack, [ally]):
		_fail("DRUID_DIAG: ordinary attack incorrectly accepted an allied target")

	ally.set_current_health(maxi(1, ally.get_max_health() - 6))
	var ally_health_before := ally.get_current_health()
	moonlight.effect.play({
		"controller": controller,
		"user": druid,
		"card": moonlight,
	}, [ally])
	if ally.get_current_health() != ally_health_before:
		_fail("DRUID_DIAG: moonlight changed an ally's health")

	enemy.set_current_health(enemy.get_max_health())
	var enemy_health_before := enemy.get_current_health()
	moonlight.effect.play({
		"controller": controller,
		"user": druid,
		"card": moonlight,
	}, [enemy])
	if enemy.get_current_health() >= enemy_health_before:
		_fail("DRUID_DIAG: moonlight did not damage its enemy target")


func _test_beast_strike(controller: BattleController, druid: BattleUnitState) -> void:
	var strike := CardRegistry.get_card(CardIds.DRUID_VERDANT_STRIKE)
	var enemy: BattleUnitState = controller.enemy_units[0]
	druid.set_druid_transformed(true, {"controller": controller, "reason": "diagnostic"})
	if druid.get_active_weapon_face_index() != 1 or druid.build_strike_profile_object().primary_base_damage != 3:
		_fail("DRUID_DIAG: missing bear weapon face")
		return
	enemy.statuses.clear()
	enemy.set_current_health(enemy.get_max_health())
	enemy.set_hex_cell(Vector2i(druid.cell.x + 1, druid.cell.y), controller.map_data)
	druid.hand.append(strike)
	druid.current_ap = 10
	# Check the weapon requirement before the successful strike returns the druid to human form.
	var weapon := druid.character_state.weapon_equipment
	druid.character_state.weapon_equipment = null
	if controller.play_card(druid, strike, [enemy]):
		_fail("DRUID_DIAG: beast strike allowed without weapon")
	druid.character_state.weapon_equipment = weapon

	var context := {"controller": controller, "user": druid, "card": strike}
	var preview := BattleDamagePreview.single(context, enemy)
	var armor := druid.get_armor_stacks()
	if not controller.play_card(druid, strike, [enemy]):
		_fail("DRUID_DIAG: beast strike could not be played")
		return
	if enemy.get_current_health() != preview.health or preview.health >= enemy.get_max_health():
		_fail("DRUID_DIAG: beast strike damage differs from the bear preview")
	if druid.get_armor_stacks() != armor + 4 or druid.is_druid_transformed():
		_fail("DRUID_DIAG: beast strike must grant armor and return to human form")
	if controller.resolution_runner.has_pending_hand_card_choice():
		controller.resolution_runner.submit_hand_card_choice([])


func _deploy_players(controller: BattleController) -> void:
	for index in range(controller.player_units.size()):
		var unit: BattleUnitState = controller.player_units[index]
		var cell := Vector2i(index % controller.map_data.player_deployment_columns, index + 2)
		if not controller.deploy_player_unit_at_cell(unit, cell):
			_fail("DRUID_DIAG: failed to deploy %s" % unit.get_display_name())


func _find_druid(controller: BattleController) -> BattleUnitState:
	for unit in controller.player_units:
		if unit != null and unit.is_druid():
			return unit

	return null


func _find_other_player(controller: BattleController, excluded: BattleUnitState) -> BattleUnitState:
	for unit in controller.player_units:
		if unit != null and unit != excluded:
			return unit
	return null


func _fail(message: String) -> void:
	_exit_code = 1
	push_error(message)
	print("ERROR: " + message)
