extends Node

const RANGER_CARD_PATHS := [
	"res://resources/cards/ranger_perilous_assault.tres",
	"res://resources/cards/ranger_followup_shot.tres",
	"res://resources/cards/ranger_shadow_passage.tres",
	"res://resources/cards/ranger_overdrawn_inspiration.tres",
	"res://resources/cards/ranger_relentless_backslash.tres",
	"res://resources/cards/ranger_waiting_prey.tres",
	"res://resources/cards/ranger_hunting_ground_lockdown.tres",
	"res://resources/cards/ranger_seamless_pursuit.tres",
	"res://resources/cards/ranger_cross_hunt_step.tres",
	"res://resources/cards/ranger_full_flavor.tres",
	"res://resources/cards/ranger_exotic_sampling.tres",
	"res://resources/cards/ranger_crossbow_tether.tres",
	"res://resources/cards/ranger_desperate_string.tres",
	"res://resources/cards/ranger_steal_plan.tres",
	"res://resources/cards/hidden_blade_again.tres",
	"res://resources/cards/ranger_tri_phase_dissection.tres",
	"res://resources/cards/ranger_dual_phase_hunt.tres",
	"res://resources/cards/ranger_exotic_bottle.tres",
	"res://resources/cards/ranger_final_hunt_declaration.tres",
	"res://resources/cards/ranger_no_place_to_hunt.tres",
	"res://resources/cards/ranger_hunter_three_acts.tres",
	"res://resources/cards/ranger_farthest_arrow.tres",
	"res://resources/cards/ranger_surface_pursuit.tres",
	"res://resources/cards/ranger_stealth_preparation.tres",
]

var _exit_code := 0


func _ready() -> void:
	_test_card_resources()
	var scenario := load("res://resources/battle/sample_battle_scenario.tres") as BattleScenario
	var controller := BattleController.new()
	controller.setup(scenario)
	_deploy_players(controller)
	if not controller.start_battle():
		_fail("RANGER_DIAG: battle failed to start")
		get_tree().quit(_exit_code)
		return
	var ranger := _find_ranger(controller)
	if ranger == null:
		_fail("RANGER_DIAG: sample battle has no ranger")
		get_tree().quit(_exit_code)
		return
	var guard := 0
	while controller.current_unit != ranger and guard < 12 and controller.phase == BattleController.Phase.BATTLE:
		controller.end_current_turn()
		guard += 1
	if controller.current_unit != ranger:
		_fail("RANGER_DIAG: could not advance to ranger turn")
		get_tree().quit(_exit_code)
		return
	_test_weapon_modes(ranger)
	_test_attribute_damage_formula(ranger)
	if ranger.character_state == null or ranger.character_state.deck.size() != 4 \
			or ranger.character_state.get_deck_card_count() != 12:
		_fail("RANGER_DIAG: default ranger deck is not the 5+2+1+4 starter set")
	if not controller.surface_state.get_readable_elements(Vector2i(4, 2)).has(BattleSurfaceState.Element.FIRE) \
			or not controller.surface_state.get_readable_elements(Vector2i(7, 5)).has(BattleSurfaceState.Element.AIR):
		_fail("RANGER_DIAG: sample map base elements were not loaded")
	_test_combo_rollover(controller, ranger)
	_test_combo_bonus_cap(controller, ranger)
	_test_turn_end_collection(controller, ranger)
	_test_element_inventory(controller, ranger)
	_test_concealment(controller, ranger)
	print("RANGER_DIAG: completed")
	get_tree().quit(_exit_code)


func _test_card_resources() -> void:
	for path in RANGER_CARD_PATHS:
		var card := load(path) as CardData
		if card == null or card.effect == null:
			_fail("RANGER_DIAG: failed to load %s" % path)
	var shared := load("res://resources/cards/hidden_blade_again.tres") as CardData
	if shared == null or not shared.is_available_to_class(CardEnums.CardClass.WARRIOR) \
			or not shared.is_available_to_class(CardEnums.CardClass.RANGER):
		_fail("RANGER_DIAG: hidden blade is not dual-class")


func _test_weapon_modes(ranger: BattleUnitState) -> void:
	var options := ranger.get_attack_weapon_options()
	if options.size() != 2:
		_fail("RANGER_DIAG: melee/ranged weapon did not expose two modes")
	if ranger.build_strike_profile_object("weapon").primary_range != 1:
		_fail("RANGER_DIAG: melee range is not 1")
	if ranger.build_strike_profile_object("paired").primary_range != 4:
		_fail("RANGER_DIAG: ranged range is not 4")


func _test_attribute_damage_formula(ranger: BattleUnitState) -> void:
	if CharacterAttributeRules.get_damage_bonus(0) != 0 \
			or CharacterAttributeRules.get_damage_bonus(1) != 0 \
			or CharacterAttributeRules.get_damage_bonus(2) != 1 \
			or CharacterAttributeRules.get_damage_bonus(3) != 1 \
			or CharacterAttributeRules.get_damage_bonus(8) != 4:
		_fail("RANGER_DIAG: attribute damage conversion is not one bonus per two points")
	if ranger.character_state == null \
			or ranger.character_state.get_agility_damage_bonus() \
			!= CharacterAttributeRules.get_damage_bonus(ranger.character_state.get_agility()):
		_fail("RANGER_DIAG: ranger agility damage bonus did not use the shared formula")


func _test_combo_rollover(controller: BattleController, ranger: BattleUnitState) -> void:
	ranger.ranger_state.combo_points = 9
	controller.gain_ranger_combo(ranger, 2)
	controller.resolve_effect_queue()
	if ranger.ranger_state.combo_points != 1:
		_fail("RANGER_DIAG: combo rollover did not preserve one point")
	var found_finisher := false
	for card in ranger.hand:
		if card != null and card.effect is RangerHuntMomentCardEffect:
			found_finisher = true
			break
	if not found_finisher:
		_fail("RANGER_DIAG: combo 10 did not grant Hunt Moment")


func _test_combo_bonus_cap(controller: BattleController, ranger: BattleUnitState) -> void:
	ranger.remove_status("ranger_turn_damage_bonus")
	ranger.ranger_state.combo_points = 3
	controller.gain_ranger_combo(ranger, 1)
	ranger.ranger_state.combo_points = 3
	controller.gain_ranger_combo(ranger, 1)
	var status := ranger.get_status("ranger_turn_damage_bonus")
	if status != null:
		_fail("RANGER_DIAG: combo 4 still grants an intermediate bonus")


func _test_turn_end_collection(controller: BattleController, ranger: BattleUnitState) -> void:
	ranger.ranger_state.element_inventory.clear()
	controller.surface_state.add_persistent_source(
		ranger.cell,
		BattleSurfaceState.Element.FIRE,
		"diagnostic:ranger_turn_end",
		"diagnostic"
	)
	controller._resolve_stealth_and_combo_end(ranger)
	if int(ranger.ranger_state.element_inventory.get(BattleSurfaceState.Element.FIRE, 0)) != 0:
		_fail("RANGER_DIAG: retired end-turn collection granted an element")
	controller._resolve_stealth_and_combo_end(ranger)
	if int(ranger.ranger_state.element_inventory.get(BattleSurfaceState.Element.FIRE, 0)) != 0:
		_fail("RANGER_DIAG: repeated turn end granted an element")


func _test_element_inventory(controller: BattleController, ranger: BattleUnitState) -> void:
	ranger.ranger_state.element_inventory.clear()
	ranger.ranger_state.add_element(BattleSurfaceState.Element.FIRE, 1)
	ranger.ranger_state.add_element(BattleSurfaceState.Element.WATER, 1)
	ranger.ranger_state.add_element(BattleSurfaceState.Element.EARTH, 3)
	if ranger.ranger_state.get_element_total() != 5:
		_fail("RANGER_DIAG: element inventory cap setup failed")
	if ranger.ranger_state.add_element(BattleSurfaceState.Element.AIR, 1) != 0:
		_fail("RANGER_DIAG: element inventory exceeded cap 5")
	if controller.has_method("prepare_ranger_blend"):
		_fail("RANGER_DIAG: obsolete battle brewing entry remains")


func _test_concealment(controller: BattleController, ranger: BattleUnitState) -> void:
	controller.surface_state.create_advanced_surface(ranger.cell, BattleSurfaceState.Element.STEAM, controller.battle_round)
	controller.enter_ranger_stealth(ranger, "diagnostic")
	if not ranger.is_stealthed() or controller.is_unit_concealed(ranger):
		_fail("RANGER_DIAG: steam should not turn stealth into blanket concealment")
	var near := ranger.cell + Vector2i.RIGHT
	var far := ranger.cell + 2 * Vector2i.RIGHT
	if not controller.targeting.has_line_of_sight(near, ranger.cell) or controller.targeting.has_line_of_sight(far, ranger.cell):
		_fail("RANGER_DIAG: steam must block distant sight but leave adjacent selection legal")
	controller.apply_advanced_surface(ranger.cell, BattleSurfaceState.Element.SANDSTORM)
	if not ranger.has_status("ranger_blind") or not controller.targeting.has_line_of_sight(far, ranger.cell):
		_fail("RANGER_DIAG: sandstorm should blind the ranger without obscuring them")


func _deploy_players(controller: BattleController) -> void:
	for index in range(controller.player_units.size()):
		var unit: BattleUnitState = controller.player_units[index]
		var cell := Vector2i(index % controller.map_data.player_deployment_columns, index + 2)
		if not controller.deploy_player_unit_at_cell(unit, cell):
			_fail("RANGER_DIAG: failed to deploy %s" % unit.get_display_name())


func _find_ranger(controller: BattleController) -> BattleUnitState:
	for unit in controller.player_units:
		if unit != null and unit.is_ranger():
			return unit
	return null


func _fail(message: String) -> void:
	_exit_code = 1
	push_error(message)
	print("ERROR: " + message)
