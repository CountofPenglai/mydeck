extends Node

var failures := 0


func _ready() -> void:
	_chain()
	_inspiration()
	_glow()
	_rewards()
	print("AUTO_COMBO: %d failures" % failures)
	get_tree().quit(int(failures > 0))


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _fixture() -> BattleController:
	var f := WarriorWeaponTestFixture.create("clockwork_gear_pair")
	var c: BattleController = f.c
	for u in c.units:
		u.is_deployed = u == f.e
	c.battle_objects.clear()
	c.surface_state.clear()
	var r := c.player_units[1]
	r.is_deployed = true
	r.current_ap = 10
	r.turn_serial = 1
	r.set_hex_cell(Vector2i(2, 4), c.map_data)
	r.hand.clear()
	r.discard_pile.clear()
	r.draw_pile.clear()
	c.current_unit = r
	return c


func _chain() -> void:
	var c := _fixture()
	var r := c.current_unit
	var e := c.enemy_units[0]
	var first := CardRegistry.get_card(&"ranger_016")
	var second := CardRegistry.get_card(&"ranger_016")
	var pursuit := CardRegistry.get_card(&"ranger_017")
	var paid := CardRegistry.get_card(&"ranger_017")
	var step := CardRegistry.get_card(&"ranger_025")
	r.hand.assign([first, second, pursuit, step, paid])
	_check(not c.play_card(r, first, []) and c.get_card_ap_cost(r, second) == 0, "invalid target preserves first copy")
	_check(c.play_card(r, first, [e]) and r.current_ap == 10, "first copy free")
	_check(c.get_card_ap_cost(r, second) == 1 and c.get_card_ap_cost(r, pursuit) == 0, "ID shared and previous play was combo")
	_check(c.play_card(r, pursuit, [e], {"equipment_slot": "weapon"}) and r.current_ap == 10, "automatic pursuit")
	_check(c.play_card(r, step, [r]) and not r.ranger_state.last_play_was_combo, "ordinary play breaks adjacency")
	_check(c.get_card_ap_cost(r, paid) == 0 and r.has_status("ranger_universal_combo"), "ordinary play preserves next combo")
	_check(c.play_card(r, paid, [e], {"equipment_slot": "weapon"}) and r.has_status("ranger_universal_combo"), "pursuit replaces guarantee")
	_check(c.play_card(r, second, [e]) and not r.has_status("ranger_universal_combo"), "guarantee spent once")
	_check(r.ranger_state.combo_points == 5 and r.current_ap == 9, "auto combo counts only one play")
	r.ranger_state.start_turn(2)
	r.hand.assign([first, pursuit])
	_check(c.get_card_ap_cost(r, first) == 0 and c.get_card_ap_cost(r, pursuit) == 2, "first copy and previous combo reset")
	_check(c.play_card(r, pursuit, [e], {"equipment_slot": "weapon"}) and r.current_ap == 7 and r.has_status("ranger_universal_combo"), "paid pursuit also guarantees")


func _inspiration() -> void:
	var c := _fixture()
	var r := c.current_unit
	var draw := CardRegistry.get_card(&"ranger_014")
	var kept := CardRegistry.get_card(&"ranger_025")
	r.hand.assign([draw, kept, CardRegistry.get_card(&"ranger_025")])
	_check(c.get_card_ap_cost(r, draw) == 1, "inspiration counts itself")
	r.hand.pop_back()
	for i in 4:
		r.draw_pile.append(CardRegistry.get_card(&"ranger_025"))
	_check(c.play_card(r, draw, [r]) and r.current_ap == 10 and r.hand.size() == 5, "inspiration free at two")
	var drawn := r.ranger_state.inspiration_draws.duplicate()
	_check(drawn.size() == 4, "four actual draw instances")
	if drawn.size() != 4:
		return
	r.hand.erase(drawn[0])
	r.exiled_pile.append(drawn[0])
	var limit := r.get_hand_limit(c.config)
	for i in limit:
		r.hand.append(CardRegistry.get_card(&"ranger_025"))
	c.end_current_turn()
	_check(r.hand.has(kept) and r.exiled_pile.has(drawn[0]) and r.hand.size() == limit + 1, "same ID and exiled cards untouched")
	_check(r.discard_pile.has(drawn[1]) and r.discard_pile.has(drawn[2]) and r.discard_pile.has(drawn[3]), "discard tracked instances first")
	_check(c.resolution_runner.has_pending_hand_card_choice() and r.ranger_state.inspiration_draws.is_empty(), "then offer excess discard")


func _glow() -> void:
	var c := _fixture()
	var r := c.current_unit
	var arrow := CardRegistry.get_card(&"ranger_007")
	r.hand.append(arrow)
	var slot := BattleHandCard.new()
	add_child(slot)
	var glow := slot.paper.get_node("ConditionGlow") as Panel
	for distance in [3, 4, 3]:
		c.enemy_units[0].set_hex_cell(r.cell + Vector2i.RIGHT * distance, c.map_data)
		slot.bind_card(arrow, {"controller": c, "user": r, "effective_ap_cost": c.get_card_ap_cost(r, arrow)}, true)
		_check(glow.visible == (distance == 4) and slot.face.cost_label.text.begins_with("0" if distance == 4 else "2"), "glow and AP follow distance")
	var warrior := c.player_units[0]
	warrior.is_deployed = true
	WarriorStanceService.enter_stance(c, warrior)
	for id in [&"warrior_004", &"warrior_027", &"warrior_020"]:
		slot.bind_card(CardRegistry.get_card(id), {"controller": c, "user": warrior}, true)
		_check(glow.visible == (id != &"warrior_020"), "stance glow " + str(id))
	var druid := c.player_units[2]
	var moon := CardRegistry.get_card(&"druid_009")
	for available in [false, true]:
		if available:
			druid.gain_temporary_mana(1)
		slot.bind_card(moon, {"controller": c, "user": druid}, true)
		_check(glow.visible == available, "resonance affordability")
	slot.free()


func _rewards() -> void:
	var service := AdventureRewardService.new()
	var ids := []
	for rarity in [CardEnums.Rarity.COMMON, CardEnums.Rarity.RARE, CardEnums.Rarity.EPIC]:
		var offers := service.get_card_candidates(CardEnums.CardClass.RANGER, rarity, 23, 1, 99)
		_check(offers.size() == [9, 11, 5][rarity], "ranger pool size " + str(rarity))
		for offer in offers:
			ids.append(offer.card_id)
	_check(ids.has("ranger_024") and ids.has("ranger_014"), "followup and inspiration remain in rewards")
	_check(ids.has("ranger_002") and not ids.has("ranger_007"), "tether replaces arrow in rewards")
	_check(not ids.has("ranger_010") and service.create_card_stack(&"ranger_010", "test") == null, "finisher cannot be awarded")
