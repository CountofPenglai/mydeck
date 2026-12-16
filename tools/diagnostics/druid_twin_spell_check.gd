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
		_expect(f.c.play_card(u, f.card, []), "play")
		_expect(u.current_ap == 9 and u.is_druid_transformed() != inverse, "paid and forced switch")
		_expect(not runner.submit_hand_card_choice([f.card]), "cannot retrieve source")
		var chosen := wanted if inverse else another
		_expect(runner.submit_hand_card_choice([chosen]), "opposite from either pile")
		_expect(u.hand.has(chosen) and u.discard_pile.has(f.card) and u.mana_zone.is_empty(), "one instance")
	print("twin_spell: ", _exit_code)
	get_tree().quit(_exit_code)


func _expect(condition: bool, message: String) -> void:
	if condition:
		return
	_exit_code = 1
	push_error("DRUID_TWIN_SPELL FAILURE: %s" % message)
