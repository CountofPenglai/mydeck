extends Node

var _exit_code := 0

func _ready() -> void:
	for inverse in [false, true]:
		var f := DruidExpansionFixture.make("druid_wild_shape", inverse)
		var u: BattleUnitState = f.u
		var runner: BattleResolutionRunner = f.c.resolution_runner
		var match_id := CardIds.DRUID_VERDANT_STRIKE if inverse else CardIds.DRUID_WILD_WANDER
		var wanted := CardRegistry.get_card(match_id)
		var another := CardRegistry.get_card(match_id)
		u.discard_pile.append(another)
		u.draw_pile.append(wanted)
		if inverse:
			u.draw_pile.append(CardRegistry.get_card(CardIds.DRUID_ROCKFALL))
		_expect(f.c.play_card(u, f.card, []), "play")
		_expect(u.current_ap == (9 if inverse else 10) and u.is_druid_transformed() != inverse, "paid and forced switch")
		_expect(not runner.submit_hand_card_choice([f.card]), "cannot retrieve source")
		var chosen := wanted if inverse else another
		_expect(runner.submit_hand_card_choice([chosen]), "opposite from either pile")
		_expect(u.hand.has(chosen) and u.discard_pile.has(f.card) and u.mana_zone.is_empty(), "one instance")
		_expect(not DruidGuidance.can_retrieve(u, CardData.Guidance.DAWN if inverse else CardData.Guidance.MOON), "either pile spends the search")
	_test_search_limits()
	print("twin_spell: ", _exit_code)
	get_tree().quit(_exit_code)


func _test_search_limits() -> void:
	var f := DruidExpansionFixture.make("druid_wild_shape", false)
	var u: BattleUnitState = f.u
	var c: BattleController = f.c
	var runner := c.resolution_runner
	var dawn := CardData.Guidance.DAWN
	var moon := CardData.Guidance.MOON
	_expect(c.play_card(u, f.card, []) and u.is_druid_transformed() and not runner.has_pending_hand_card_choice(), "no eligible card")
	_expect(DruidGuidance.can_retrieve(u, moon), "empty search leaves moon available")
	var other := CardRegistry.get_card(CardIds.DRUID_WILD_SHAPE)
	u.hand.append(other)
	u.draw_pile.append(CardRegistry.get_card(CardIds.DRUID_ROCKFALL))
	u.draw_pile.append(CardRegistry.get_card(CardIds.DRUID_ROCKFALL))
	_expect(c.play_card(u, other, []) and runner.has_pending_hand_card_choice(), "optional dawn search")
	runner.cancel_pending_hand_card_choice()
	_expect(not u.is_druid_transformed() and DruidGuidance.can_retrieve(u, dawn), "cancel leaves dawn available")

	var awake := CardRegistry.get_card(CardIds.DRUID_VERDANT_STRIKE)
	u.hand.append(awake)
	_expect(c.play_card(u, awake, [u]) and runner.submit_hand_card_choice([other]), "moon searches the discard pile")
	_expect(not DruidGuidance.can_retrieve(u, moon) and DruidGuidance.can_retrieve(u, dawn), "independent allowances")
	_expect(c.play_card(u, other, []) and runner.submit_hand_card_choice([f.card]), "dawn searches after moon")
	u.start_turn(c.config)
	_expect(c.play_card(u, f.card, []) and u.is_druid_transformed() and not runner.has_pending_hand_card_choice(), "moon spent across cards and turns")
	var again := CardRegistry.get_card(CardIds.DRUID_WILD_SHAPE)
	u.hand.append(again)
	_expect(again.get_resolution_rules_for_context({"user": u}).contains("已用完"), "spent search is visible")
	_expect(c.play_card(u, again, []) and not u.is_druid_transformed() and not runner.has_pending_hand_card_choice(), "spent dawn still changes form")

	var ally := BattleUnitState.new()
	ally.setup_player(99, u.character_state.duplicate(true), 16)
	_expect(DruidGuidance.can_retrieve(ally, dawn) and DruidGuidance.can_retrieve(ally, moon), "each druid has separate searches")
	u.setup_player(u.unit_id, u.character_state, 16)
	_expect(DruidGuidance.can_retrieve(u, dawn) and DruidGuidance.can_retrieve(u, moon), "new battle resets both searches")


func _expect(condition: bool, message: String) -> void:
	if condition:
		return
	_exit_code = 1
	push_error("DRUID_TWIN_SPELL FAILURE: %s" % message)
