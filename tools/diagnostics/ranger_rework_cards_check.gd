extends Node

var failures := 0

func _ready() -> void:
	var starter := load("res://resources/characters/battle_ranger_state.tres") as CharacterState
	_check(starter.deck.size() == 4 and starter.get_deck_card_count() == 12, "starter deck has 12 cards in 4 stacks")
	_check(starter.deck[0].count == 5 and starter.deck[1].count == 2 and starter.deck[2].count == 1 and starter.deck[3].count == 4, "starter counts are 5/2/1/4")
	var state := RangerCombatState.new()
	state.melee_struck_this_turn = true
	state.ranged_struck_this_turn = true
	state.used_consumable_this_turn = true
	state.combo_points = 5
	state.start_turn(1)
	_check(not state.melee_struck_this_turn and not state.ranged_struck_this_turn and not state.used_consumable_this_turn and state.combo_points == 5, "turn records reset while combo persists")
	var owner := BattleUnitState.new()
	owner.ranger_state = state
	var combo := load("res://resources/cards/ranger_consumable_combo_condition.tres") as CardPlayCondition
	_check(not combo.can_pay({"user": owner}), "consumable condition starts false")
	state.used_consumable_this_turn = true
	_check(combo.can_pay({"user": owner}) and combo.can_pay({"user": owner}), "consumable condition is reusable")
	var bottle := load("res://resources/cards/ranger_exotic_bottle.tres") as CardData
	var ctx := {"user": owner, "card": bottle}
	var options := bottle.get_ranger_recipe_options(ctx)
	_check(options.size() == 1 and options[0].bottle_payload.is_empty(), "bottle allows zero elements")
	state.element_inventory[BattleSurfaceState.Element.FIRE] = 1
	state.element_inventory[BattleSurfaceState.Element.WATER] = 1
	options = bottle.get_ranger_recipe_options(ctx)
	_check(options.size() == 5, "bottle offers each ordered selection of up to two distinct elements")
	_check(not bottle.effect.can_pay_play_cost({"user": owner, "bottle_payload": [BattleSurfaceState.Element.FIRE, BattleSurfaceState.Element.FIRE]}), "duplicate materials rejected")
	_check(bottle.effect.can_pay_play_cost({"user": owner, "bottle_payload": []}), "empty selection accepted")
	var full := load("res://resources/cards/ranger_full_flavor.tres") as CardData
	var inspiration := load("res://resources/cards/ranger_overdrawn_inspiration.tres") as CardData
	_check(full.ap_cost == 2 and full.has_combo and inspiration.rarity == CardEnums.Rarity.RARE, "card costs and rarity")
	_test_live_cards()
	_test_combo_and_dissection()
	_test_passage_bonus_lifecycle()
	print("RANGER_REWORK_CARDS: %d failures" % failures)
	get_tree().quit(1 if failures else 0)

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", message)


func _test_live_cards() -> void:
	var scenario := (load("res://resources/battle/sample_battle_scenario.tres") as BattleScenario).duplicate(true) as BattleScenario
	var controller := BattleController.new()
	controller.setup(scenario)
	var ranger: BattleUnitState
	for unit in controller.player_units:
		if unit.is_ranger():
			ranger = unit
	var enemy := controller.enemy_units[0]
	controller.phase = BattleController.Phase.BATTLE
	controller.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	controller.current_unit = ranger
	ranger.current_ap = 20
	ranger.turn_serial = 1
	ranger.is_deployed = true
	enemy.is_deployed = true
	ranger.set_hex_cell(Vector2i(1, 3), controller.map_data)
	enemy.set_hex_cell(Vector2i(3, 3), controller.map_data)
	ranger.hand.clear()
	var card := (load("res://resources/cards/ranger_exotic_bottle.tres") as CardData).duplicate(true) as CardData
	ranger.hand.append(card)
	var health := enemy.get_current_health()
	_check(controller.play_card(ranger, card, [enemy.cell], {"bottle_payload": []}), "zero material bottle plays through controller")
	_check(enemy.get_current_health() < health and ranger.ranger_state.combo_points == 1, "bottle deals damage and counts once")
	_check(ranger.ranger_state.ranged_struck_this_turn, "thrown attack counts as ranged")
	card = (load("res://resources/cards/ranger_exotic_bottle.tres") as CardData).duplicate(true) as CardData
	ranger.hand.append(card)
	ranger.ranger_state.element_inventory[BattleSurfaceState.Element.FIRE] = 1
	_check(controller.play_card(ranger, card, [enemy.cell], {"bottle_payload": [BattleSurfaceState.Element.FIRE]}), "one material bottle plays through controller")
	_check(int(ranger.ranger_state.element_inventory.get(BattleSurfaceState.Element.FIRE, 0)) == 0, "bottle consumes inventory once")
	_check(controller.surface_state.get_element(enemy.cell) != BattleSurfaceState.Element.NONE, "bottle places selected element after damage")


func _test_combo_and_dissection() -> void:
	var scenario := (load("res://resources/battle/sample_battle_scenario.tres") as BattleScenario).duplicate(true) as BattleScenario
	var c := BattleController.new()
	c.setup(scenario)
	var ranger: BattleUnitState
	for unit in c.player_units:
		if unit.is_ranger(): ranger = unit
	var target := c.enemy_units[0]
	c.phase = BattleController.Phase.BATTLE
	c.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	c.current_unit = ranger
	ranger.is_deployed = true
	target.is_deployed = true
	ranger.turn_serial = 1
	ranger.current_ap = 20
	ranger.set_hex_cell(Vector2i(1, 3), c.map_data)
	target.set_hex_cell(Vector2i(2, 3), c.map_data)
	ranger.hand.clear()
	ranger.ranger_state.combo_points = 9
	var card := (load("res://resources/cards/ranger_overdrawn_inspiration.tres") as CardData).duplicate(true) as CardData
	ranger.hand.append(card)
	_check(c.play_card(ranger, card, [ranger], {}, CardEnums.CardPlayMode.COMBO), "first card can use free combo")
	_check(ranger.ranger_state.combo_points == 0, "free card rolls 9 to 0 once")
	var finishers := 0
	for held in ranger.hand:
		if held.card_id == &"ranger_010": finishers += 1
	_check(finishers == 1, "rollover grants one finisher")
	card = (load("res://resources/cards/ranger_tri_phase_dissection.tres") as CardData).duplicate(true) as CardData
	ranger.hand.append(card)
	_check(c.play_card(ranger, card, [target], {"equipment_slot": "weapon"}), "three strikes play through controller")
	var debuff := target.get_status("ranger_dissection")
	_check(debuff != null and debuff.stacks == 3, "three strikes apply three target damage bonuses")
	_check(ranger.ranger_state.combo_points == 1, "three strikes count as one card")


func _test_passage_bonus_lifecycle() -> void:
	var unit := BattleUnitState.new()
	unit.add_turn_weapon_action_damage_bonus(2)
	unit.add_turn_weapon_action_damage_bonus(2)
	unit.add_next_weapon_action_damage_bonus(2, true)
	var context := {"attack_action_id": 42, "equipment_slot": "weapon"}
	unit.reserve_weapon_strike(context, EquipmentData.WeaponRangeType.MELEE)
	_check(int(context.get("weapon_action_damage_bonus", 0)) == 6, "same turn passage bonuses stack with melee bonus")
	unit.finish_weapon_action_bonus(42)
	unit.add_turn_weapon_action_damage_bonus(2)
	unit.add_next_weapon_action_damage_bonus(2, true)
	var controller := BattleController.new()
	controller._advance_after_turn_end_action(unit)
	_check(unit.pending_turn_weapon_action_bonus == 0 and unit.pending_melee_action_bonus == 2, "unused passage bonus expires but melee bonus persists")
