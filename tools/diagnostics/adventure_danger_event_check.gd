extends Node

var failures: int = 0

func _ready() -> void:
	var service := AdventureRewardService.new()
	_check(service.has_method("create_cards_only_reward"), "cards-only reward entry point missing")
	var resolver_path := "res://scripts/adventure/adventure_event_variant_service.gd"
	_check(ResourceLoader.exists(resolver_path), "danger event resolver missing")
	if failures > 0:
		get_tree().quit(1)
		return
	var resolver: Script = load(resolver_path)
	for event_id in ["hermit_house", "nature_blessing"]:
		var normal: Dictionary = resolver.resolve(event_id, 17)
		var dangerous: Dictionary = resolver.resolve(event_id, 18)
		_check(not normal.auto_battle and dangerous.auto_battle, "event threshold must replace only at 18")
		_check(dangerous.reward_mode == "cards_only", "danger reward policy")
		_check(not dangerous.normal_text.is_empty() and not dangerous.danger_text.is_empty(), "both rulings visible")
		var copy: Dictionary = resolver.resolve(event_id, 18)
		copy["normal_text"] = "changed"
		_check(resolver.resolve(event_id, 18).normal_text != "changed", "no shared mutable event definition")
	var untouched: Array = AdventureContentCatalog.EVENT_DEFINITIONS.keys().filter(func(id): return id not in ["hermit_house", "nature_blessing"])
	untouched.append("unknown")
	for event_id in untouched:
		_check(not resolver.resolve(event_id, 24).auto_battle, "unlisted event must not be converted")
	var run := PartyRunState.new()
	var hero := (load("res://resources/characters/battle_warrior_state.tres") as CharacterState).duplicate(true) as CharacterState
	hero.ensure_initialized()
	run.initialize_adventure(71239, [hero], AdventureDefinition.new())
	var room := AdventureRoomState.new()
	room.room_id = "danger_event"
	room.room_type = AdventureEnums.RoomType.EVENT
	room.content_id = "hermit_house"
	for tier in [AdventureEnums.EncounterTier.WEAK, AdventureEnums.EncounterTier.MIXED, AdventureEnums.EncounterTier.STRONG]:
		var flags_before := run.adventure_flags.duplicate(true)
		var random_before := run.random_streams.to_dict()
		var gold_before := run.gold
		var reward: Dictionary = service.call("create_cards_only_reward", run, room, tier)
		_check(not (reward.cards as Array).is_empty(), "ordinary card candidates required")
		_check(reward.max_cards == run.party.size() and reward.cards.size() == 3 * run.party.size() and reward.max_equipment == 0, "normal selection limits")
		for key in ["gold", "provisions", "camp_supplies", "ritual_points"]:
			_check(int(reward.get(key, 0)) == 0, "unexpected reward "+key)
		_check((reward.equipment as Array).is_empty(), "no equipment")
		_check(run.gold == gold_before and run.adventure_flags == flags_before, "reward construction cannot grant event effects")
		var ordinary := room.duplicate(true) as AdventureRoomState
		ordinary.room_type = AdventureEnums.RoomType.NORMAL_BATTLE
		# 对比同一序列起点的分布规则，而非两次连续抽取的具体牌。
		run.random_streams = RunRandomStreams.from_dict(random_before)
		var expected := service.create_battle_reward(run, ordinary, tier)
		_check(reward.cards == expected.cards, "same normal encounter card distribution")
		_check(not room.completed, "constructing reward cannot complete event")
	_test_session_cards_only()
	print("HEX_DANGER_EVENT: %s" % ("PASS" if failures == 0 else "FAIL"))
	get_tree().quit(0 if failures == 0 else 1)

func _check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		printerr("HEX_DANGER_EVENT: " + message)

func _test_session_cards_only() -> void:
	for event_id in ["hermit_house", "nature_blessing"]:
		var session := AdventureSessionService.new()
		session.save_store = AdventureSaveStore.new("hex_diagnostic_event_reward_v7")
		var run := AdventureRunLifecycle.build_run(734, AdventureDefinition.new())
		var hero := run.party[0]
		hero.current_health = 7
		var room := run.floor_state.get_adjacent_rooms(run.floor_state.current_room_id)[0]
		room.room_type = AdventureEnums.RoomType.EVENT
		room.runtime_data.clear()
		room.content_id = event_id
		if AdventureEventCurses.OFFERS.has(event_id):
			AdventureEventCurses.freeze(room, 1, run.random_streams.get_stream(&"map_events"))
		room.visited = true
		room.content_revealed = true
		run.floor_state.current_room_id = room.room_id
		run.floor_state.danger = 18
		run.floor_state.curse_countdowns = PackedInt32Array([1])
		AdventureEncounterContent.populate(run.floor_state, run.random_streams.get_stream(&"enemies"))
		session.current_run = run
		_check(session._prepare_battle_transaction(room, AdventureEnums.EncounterTier.WEAK, {
			"event_id": event_id, "event_battle": true, "reward_mode": "cards_only",
		}), "freeze actual event payload")
		var curse_id := str(run.pending_transaction.payload.danger_snapshot.curse_id)
		var pending := session.save_store._serialize_run(run)
		_check(session.pending_battle_grants_reward(), "danger event card-choice preview enabled")
		var gold_before := run.gold
		var result := BattleResult.new()
		result.victory = true
		result.battle_id = run.pending_transaction.payload.battle_id
		result.battle_rng_after = run.pending_transaction.payload.battle_rng_start
		_check(session.resolve_pending_battle_result(result), "danger event victory accepted")
		_check(session.has_pending_reward(), "victory creates card choice")
		_check(not curse_id.is_empty() and session.get_pending_reward().get("curse_id") == curse_id, "cards-only includes frozen curse")
		_check(run.pending_transaction.transaction_type == AdventureEnums.TransactionType.REWARD, "reward transaction retained")
		_check(not room.completed, "card choice precedes event completion")
		_check(run.gold == gold_before and hero.current_health == 7, "no fixed loot or original healing")
		_check(not session.has_pending_event_reward(), "no original callback")
		var reloaded := session.save_store.load_run()
		_check(reloaded != null, "pending reward restorable")
		if reloaded != null:
			session.current_run = reloaded
			_check(session.has_pending_reward(), "restored card choice")
			var candidate: Dictionary = session.get_pending_reward().cards[0]
			var deck_size := reloaded.party[0].deck.size()
			var who := reloaded.party[0].adventure_character_id
			if event_id == "hermit_house":
				_check(session.claim_reward_curse(result.battle_id, curse_id, who), "take curse first")
			_check(session.claim_reward_candidate(str(candidate.id)), "cards-only card can be claimed")
			_check(not session.claim_reward_candidate(str(candidate.id)), "cannot claim same card twice")
			_check(reloaded.party[0].deck.size() == deck_size + 1, "one card granted")
			_check(not session.claim_reward_candidate(str(session.get_pending_reward().cards[1].id)), "cannot reuse one hero's pick")
			for index in range(1, reloaded.party.size()):
				_check(session.claim_reward_candidate(str(session.get_pending_reward().cards[index * 3].id)), "other heroes can still claim")
			if event_id != "hermit_house":
				_check(session.claim_reward_curse(result.battle_id, curse_id, who), "take curse last")
			session.settle_pending_reward()
			_check(reloaded.floor_state.get_room(room.room_id).completed, "skip completes event")
			_check(not session.has_pending_reward(), "skip settles once")
			session.settle_pending_reward()
			_check(reloaded.gold == gold_before, "repeat settlement no loot")
		# 从同一个已冻结的进战快照单独验证失败分支。
		run = session.save_store._deserialize_run(pending)
		session.current_run = run
		var defeat := BattleResult.new()
		defeat.battle_id = run.pending_transaction.payload.battle_id
		defeat.battle_rng_after = run.pending_transaction.payload.battle_rng_start
		defeat.victory = false
		_check(session.resolve_pending_battle_result(defeat) and run.run_failed, "defeat ends run")
		_check(not session.has_pending_reward() and run.gold == gold_before, "defeat grants nothing")
		session.save_store.delete_save()
		session.free()
