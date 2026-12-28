extends Node

var failures := 0

func _ready() -> void:
	var service := AdventureRewardService.new()
	var candidates := service.get_card_candidates(CardEnums.CardClass.WARRIOR, CardEnums.Rarity.COMMON, 45, 12)
	_check(not candidates.is_empty(), "real candidates exist")
	for candidate in candidates:
		_check(candidate.has("card_id") and not candidate.has("path"), "card offers use ID, not path")
	if failures == 0:
		var first := service.create_card_stack(candidates[0].card_id, "first", CardEnums.CardClass.WARRIOR)
		var second := service.create_card_stack(candidates[0].card_id, "second", CardEnums.CardClass.WARRIOR)
		_check(first != null and second != null and first.card_data != second.card_data, "same kind creates independent stacks")
		_check(first.stack_id == "first" and second.stack_id == "second", "stack IDs remain distinct")
		_check(service.create_card_stack(&"unknown_999", "bad") == null, "unknown ID cannot grant a card")
		_test_shop_and_rewards()
	if failures == 0:
		print("CARD_IDENTITY_ADVENTURE: PASS")
	get_tree().quit(failures)

func _test_shop_and_rewards() -> void:
	var session := AdventureSessionService.new()
	session.save_store = AdventureSaveStore.new("id_adventure_test", "id_adventure_legacy_test")
	session.save_store.delete_save()
	session.current_run = AdventureRunLifecycle.build_run(2468, AdventureDefinition.new())
	var run := session.current_run
	var hero := run.party[0]
	var before := run.random_streams.get_stream(&"shop").state
	var room: AdventureRoomState
	for value in run.floor_state.rooms:
		if value.room_type == AdventureEnums.RoomType.SHOP:
			room = value
			break
	run.floor_state.current_room_id = room.room_id
	room.visited = true
	room.shop_initialized = true
	room.shop_stock.assign([
		{"kind": "card", "card_id": CardIds.WARRIOR_UNFINISHED_GUARD, "name": "旧显示名", "hero_id": hero.adventure_character_id, "price": 1, "sold": false},
		{"kind": "card", "card_id": CardIds.WARRIOR_UNFINISHED_GUARD, "name": "旧显示名", "hero_id": hero.adventure_character_id, "price": 2, "sold": false},
	])
	var count := hero.deck.size()
	_check(session.buy_shop_entry(0), "buy first same-kind entry")
	_check(session.save_store.save_run(run) == OK, "valid purchase must persist successfully")
	session.current_run = session.save_store.load_run()
	_check(session.current_run != null, "shop save reloads through schema")
	if session.current_run == null:
		session.save_store.delete_save()
		session.free()
		return
	run = session.current_run
	hero = run.party[0]
	room = run.floor_state.get_current_room()
	_check(room.shop_stock[0].sold and not room.shop_stock[1].sold, "only selected entry sold")
	_check(room.shop_stock[0].price == 1 and room.shop_stock[1].price == 2, "order and distinct prices survive reload")
	_check(room.shop_stock[0].name == CardRegistry.get_card(CardIds.WARRIOR_UNFINISHED_GUARD).card_name, "labels refresh without changing card identity")
	_check(not session.buy_shop_entry(0), "sold entry cannot be bought after reload")
	_check(session.buy_shop_entry(1) and hero.deck.size() == count + 2, "second same-kind item remains purchasable")
	_check(hero.deck[-1].card_data != hero.deck[-2].card_data and hero.deck[-1].stack_id != hero.deck[-2].stack_id, "purchased entities stay distinct across reload")
	# Invalid references are isolated: they must never poison the valid roundtrip fixture.
	room.shop_stock.append({"kind": "card", "card_id": &"unknown_999", "name": "无效", "hero_id": hero.adventure_character_id, "price": 1, "sold": false})
	var gold := run.gold
	_check(not session.buy_shop_entry(2) and run.gold == gold and not room.shop_stock[2].sold, "unknown item has no cost/stock side effects")
	_check(session.save_store.save_run(run) == ERR_INVALID_DATA, "unknown stock reference rejects save")
	room.shop_stock.pop_back()
	run.adventure_flags["pending_reward"] = {"cards": [
		{"id": "a", "card_id": CardIds.WARRIOR_UNFINISHED_GUARD, "hero_id": hero.adventure_character_id},
		{"id": "b", "card_id": CardIds.WARRIOR_UNFINISHED_GUARD, "hero_id": hero.adventure_character_id}],
		"equipment": [], "claimed_cards": [], "claimed_equipment": [], "max_cards": 2, "max_equipment": 0, "settled": false}
	_check(session.claim_reward_candidate("a"), "claim first candidate")
	_check(run.adventure_flags.pending_reward.claimed_cards == ["a"], "same ID does not merge candidate state")
	_check(session.save_store.save_run(run) == OK, "partially claimed reward persists")
	session.current_run = session.save_store.load_run()
	_check(session.current_run != null, "reward save reloads")
	if session.current_run == null:
		session.save_store.delete_save()
		session.free()
		return
	run = session.current_run
	_check(run.adventure_flags.pending_reward.claimed_cards == ["a"], "claimed candidate ID survives reload")
	_check(not session.claim_reward_candidate("a"), "cannot reclaim candidate after reload")
	_check(not session.claim_reward_candidate("b"), "same hero cannot choose a second card after reload")
	_check(run.random_streams.get_stream(&"shop").state == before, "retrieving/claiming does not advance shop RNG")
	_test_event_roundtrips(session)
	session.save_store.delete_save()
	session.free()

func _test_event_roundtrips(session: AdventureSessionService) -> void:
	for event_kind in ["chaos_gate", "single_card"]:
		var run := session.current_run
		var hero := run.party[0]
		var room := run.floor_state.get_current_room()
		if event_kind == "chaos_gate":
			session._create_pending_event_reward(room, event_kind, true)
		else:
			session._create_pending_card_event_reward(room, hero, CardEnums.Rarity.COMMON, "测试事件", "选择卡牌", false)
		var pending := session.get_pending_event_reward()
		_check(not pending.cards.is_empty(), "real event generates card candidates")
		if pending.cards.is_empty(): continue
		var candidate: Dictionary = pending.cards[0]
		var rng_before := run.random_streams.get_stream(&"shop").state
		_check(session.save_store.save_run(run) == OK, "real nested event saves")
		session.current_run = session.save_store.load_run()
		_check(session.current_run != null, "real nested event loads")
		if session.current_run == null: return
		var loaded := session.get_pending_event_reward()
		# Normalize the expected JSON numbers/containers before comparing the whole payload.
		var expected: Dictionary = JSON.parse_string(JSON.stringify(pending))
		_check(loaded.cards == expected.cards and loaded.equipment == expected.equipment, "event candidate identities and equipment survive reload")
		_check(session.claim_pending_event_reward("card", candidate.hero_id, candidate.id).ok, "loaded event card can be claimed")
		_check(session.save_store.save_run(session.current_run) == OK, "event claim saves")
		session.current_run = session.save_store.load_run()
		_check(session.current_run != null, "claimed event reloads")
		if session.current_run == null: return
		_check(not session.claim_pending_event_reward("card", candidate.hero_id, candidate.id).ok, "event claim cannot repeat across reload")
		_check(session.current_run.random_streams.get_stream(&"shop").state == rng_before, "event reload and claim preserve shop RNG")
		var payload := session.save_store._serialize_run(session.current_run)
		payload.adventure_flags.pending_event_reward.cards[0].card_id = "unknown_999"
		_check(session.save_store._deserialize_run(payload) == null, "unknown nested event card rejects whole load")

func _check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		printerr("CARD_IDENTITY_ADVENTURE: FAIL " + message)
