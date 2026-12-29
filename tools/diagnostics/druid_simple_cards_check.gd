extends Node

var _exit_code := 0


func _ready() -> void:
	_test_insight_both_faces()
	_test_moon_rejects_self()
	_test_moon_damage_and_mana()
	_test_basic_transform_and_strike()
	_test_rare_form_cycle()
	_test_stored_mana_hud()
	if _exit_code == 0:
		print("DRUID_SIMPLE_CARDS: PASS")
	get_tree().quit(_exit_code)


func _test_insight_both_faces() -> void:
	for inverted in [false, true]:
		var f := _fixture("druid_rooted_insight", inverted)
		f.u.discard_pile.append(CardRegistry.get_card(CardIds.DRUID_VERDANT_STRIKE))
		_expect(f.c.play_card(f.u, f.card, []), "insight must be playable")
		_expect(f.u.hand.size() == 1, "each face draws one")
		_expect(f.u.get_available_mana() == (2 if inverted else 1), "separate temporary and entry production")
		_expect(f.u.mana_zone.has(f.card) and f.u.is_druid_transformed() == inverted, "insight enters without changing form")
		_expect(not f.c.resolution_runner.has_pending_hand_card_choice(), "insight never opens a guidance search")


func _test_moon_rejects_self() -> void:
	for inverted in [false, true]:
		var f := _fixture("druid_moonlit_mend", inverted)
		f.u.set_current_health(10)
		f.u.gain_temporary_mana(1)
		_expect(not f.c.can_preview_card_targets(f.u, f.card, [f.u]), "neither face targets self")
		_expect(not f.c.play_card(f.u, f.card, [f.u], {"pay_resonance": true}), "moon cannot heal")
		_expect(f.u.current_ap == 10 and f.u.get_available_mana() == 1 and f.u.get_current_health() == 10, "illegal target spends nothing")


func _test_moon_damage_and_mana() -> void:
	for inverted in [false, true]:
		for supplied in [0, 1]:
			var f := _fixture("druid_moonlit_mend", inverted)
			f.u.character_state.weapon_equipment = null
			f.u.character_state.character_data.base_intelligence = 4
			f.u.character_state.character_data.base_strength = 12
			f.u.character_state.flat_damage_bonus = 1
			f.u.gain_temporary_mana(1)
			var health_before: int = f.enemy.get_current_health()
			_expect(f.c.play_card(f.u, f.card, [f.enemy], {"pay_resonance":supplied == 1}), "moon must target an enemy without a weapon")
			var profile: StrikeProfile = f.u.build_strike_profile_object("unarmed")
			var bonus: int = 4 + supplied * 4 if inverted else 1 + supplied * 2
			var expected := profile.primary_base_damage + profile.primary_damage_bonus + bonus
			_expect(health_before - f.enemy.get_current_health() == expected, "moon damage inverse=%s mana=%d: expected %d, got %d" % [inverted, supplied, expected, health_before - f.enemy.get_current_health()])
			_expect(f.u.get_available_mana() == 1 - supplied, "optional payment on either face")
			_expect(f.enemy.get_status("druid_root") == null and f.u.discard_pile.has(f.card), "moon damage neither applies root nor enters mana")


func _test_basic_transform_and_strike() -> void:
	var f := _fixture("druid_verdant_strike", false)
	f.u.character_state.weapon_equipment = null
	var other := CardRegistry.get_card(CardIds.DRUID_VERDANT_STRIKE)
	var insight := CardRegistry.get_card(CardIds.DRUID_ROOTED_INSIGHT)
	f.u.draw_pile.append(other)
	f.u.discard_pile.append(insight)
	_expect(f.c.play_card(f.u, f.card, [f.u]), "basic transform needs no weapon or enemy target")
	_expect(f.u.is_druid_transformed() and f.u.get_available_mana() == 1, "basic transform grants one mana and transforms")
	_expect(f.u.current_ap == 9 and f.u.discard_pile.has(f.card), "basic upright costs one AP and discards")
	var runner: BattleResolutionRunner = f.c.resolution_runner
	_expect(not runner.submit_hand_card_choice([insight]), "insight is no longer a dawn card")
	_expect(runner.submit_hand_card_choice([other]) and f.u.hand.has(other), "another awakening is a dawn card")

	f = _fixture("druid_verdant_strike", true)
	# Isolate the card bonus from the bear's armor-based first strike.
	var weapon := EquipmentData.new()
	weapon.base_damage = 3
	weapon.attack_range = 1
	f.u.character_state.weapon_equipment = weapon
	f.u.gain_temporary_mana(4)
	f.enemy.set_hex_cell(Vector2i(6, 4), f.c.map_data)
	var moon := CardRegistry.get_card(CardIds.DRUID_VERDANT_STRIKE)
	f.u.discard_pile.append(moon)
	var context := {"user": f.u, "controller": f.c, "card": f.card}
	var plain := BattleDamagePreview.weapon(context, f.enemy)
	var preview := BattleDamagePreview.single(context, f.enemy)
	_expect(plain.health - preview.health == 3, "the preview includes +3 over the beast weapon")
	_expect(f.c.play_card(f.u, f.card, [f.enemy]), "beast strike reaches one beyond weapon range")
	_expect(f.enemy.get_current_health() == preview.health, "deal the previewed damage before reverting")
	_expect(f.u.get_armor_stacks() == 4 and not f.u.is_druid_transformed(), "gain four armor and return before search")
	_expect(f.u.current_ap == 9 and f.u.get_available_mana() == 4, "beast strike spends one AP without mana")
	runner = f.c.resolution_runner
	_expect(not runner.submit_hand_card_choice([f.card]), "beast strike cannot retrieve itself")
	_expect(runner.submit_hand_card_choice([moon]) and f.u.hand.has(moon) and f.u.discard_pile.has(f.card), "retrieve a different moon copy")

	f = _fixture("druid_verdant_strike", true)
	f.u.character_state.weapon_equipment = weapon
	var pillar: BattleObjectState = f.c.spawn_battle_object(BattleObjectDefinition.Kind.UNSTABLE_PILLAR, Vector2i(3, 4))
	pillar.current_health = 50
	var profile := BattleDamagePreview.profile_for({"user": f.u, "controller": f.c, "card": f.card, "target_object": pillar})
	_expect(f.c.play_card(f.u, f.card, [pillar]), "attack a destructible object")
	_expect(50 - pillar.current_health == profile.primary_base_damage + profile.primary_damage_bonus + 3, "object strike gains the same bonus")
	_expect(f.u.get_armor_stacks() == 4 and not f.u.is_druid_transformed(), "object strike also grants armor and returns")


func _test_rare_form_cycle() -> void:
	var f := _fixture("druid_wild_shape", false)
	_expect(f.c.play_card(f.u, f.card, []), "rare transform must play")
	_expect(f.u.is_druid_transformed() and f.u.get_available_mana() == 2, "rare transform grants two mana before form change")
	_expect(f.u.hand.is_empty() and f.u.discard_pile.has(f.card), "rare transform does not draw and discards")
	f = _fixture("druid_wild_shape", true)
	f.u.set_current_health(10)
	f.u.gain_temporary_mana(3)
	var draw := CardRegistry.get_card(CardIds.DRUID_ROCKFALL)
	f.u.draw_pile.append(draw)
	_expect(f.c.play_card(f.u, f.card, []), "return instinct must play")
	_expect(not f.u.is_druid_transformed(), "return instinct must return to human")
	_expect(f.u.get_current_health() == 18 and f.u.get_available_mana() == 3, "return heals eight without mana fee or grant")
	_expect(f.u.hand == [draw] and f.u.discard_pile.has(f.card), "return draws and discards despite form change")


func _test_stored_mana_hud() -> void:
	var f := _fixture("druid_rooted_insight", false)
	f.u.gain_mana(3)
	f.u.add_card_to_mana_zone(CardData.new())
	var hud := (load("res://scripts/battle/ui/battle_bottom_hud.gd") as Script).new() as Control
	var summary: String = hud.call("_build_resource_summary", f.u)
	_expect(summary.contains("法力 4") and summary.contains("法力区 1/1") and summary.contains("临时 3"), "HUD shows balances")
	hud.free()


func _fixture(card_id: String, inverted: bool) -> Dictionary:
	var scenario := (load("res://resources/battle/sample_battle_scenario.tres") as BattleScenario).duplicate(true) as BattleScenario
	var controller := BattleController.new()
	controller.setup(scenario)
	var unit: BattleUnitState
	for player in controller.player_units:
		if player.is_druid():
			unit = player
	controller.phase = BattleController.Phase.BATTLE
	controller.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	controller.current_unit = unit
	unit.is_deployed = true
	unit.set_hex_cell(Vector2i(4, 4), controller.map_data)
	unit.current_ap = 10
	unit.hand.clear()
	unit.draw_pile.clear()
	unit.discard_pile.clear()
	unit.mana_zone.clear()
	unit.statuses.clear()
	unit.set_druid_transformed(inverted)
	for i in range(5):
		var drawn := CardData.new()
		drawn.card_name = "可抽牌%d" % i
		unit.draw_pile.append(drawn)
	var card := (load("res://resources/cards/%s.tres" % card_id) as CardData).duplicate(true) as CardData
	unit.hand.append(card)
	var enemy: BattleUnitState = controller.enemy_units[0]
	enemy.statuses.clear()
	enemy.set_hex_cell(Vector2i(5, 4), controller.map_data)
	enemy.set_current_health(enemy.get_max_health())
	return {"c": controller, "u": unit, "card": card, "enemy": enemy}


func _expect(value: bool, message: String) -> void:
	if not value:
		_exit_code = 1
		push_error("DRUID_SIMPLE_CARDS: " + message)
