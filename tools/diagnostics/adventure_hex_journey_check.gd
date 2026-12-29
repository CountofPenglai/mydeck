extends Node
var failures := 0

func _ready() -> void:
	for seed in [20260921, 777]:
		_run_journey(seed)
	print("HEX_JOURNEY: %s" % ("PASS" if failures == 0 else "FAIL"))
	get_tree().quit(0 if failures == 0 else 1)

func _run_journey(seed: int) -> void:
	var session := AdventureSessionService.new()
	session.save_store = DiagnosticArtifacts.chapter_store("hex_diagnostic_journey_v7")
	session.start_new_demo(seed)
	for chapter_index in range(2):
		var run := session.current_run
		_check(run.floor_state.danger == 0, "each map resets danger")
		_check(run.floor_index == chapter_index, "chapter advances")
		_check(run.floor_state.mystery_battle_chance == 10, "each map resets mystery odds")
		var shop_seed := run.random_streams.get_stream(&"shop").seed
		var budget := (12 if chapter_index == 0 else 15) if seed == 20260921 else 19
		var boss: AdventureRoomState = run.floor_state.rooms.filter(func(r): return r.room_type == AdventureEnums.RoomType.BOSS_BATTLE)[0]
		var distances := run.floor_state.graph_distances(boss.room_id)
		var altar_id := ""
		var chests := 0
		var interceptions := 0
		# 只从可到达的新格中选路，余下步数刚好够时转向首领。
		for step in range(budget - 1):
			var floor := run.floor_state
			var left := AdventureTravelService.remaining_to_boss(floor)
			var target: AdventureRoomState
			for room in floor.rooms:
				if room.visited or room.room_id == boss.room_id:
					continue
				if left == budget - step and distances[room.room_id] >= left:
					continue
				if AdventureTravelService.plan(floor, room.room_id).is_empty():
					continue
				target = room
				if room.room_type == AdventureEnums.RoomType.ALTAR or step >= 16 and room.room_type != AdventureEnums.RoomType.SHELTER:
					break
			_check(target != null, "reachable frontier")
			if target == null:
				break
			_check(session.request_move(target.room_id).ok, "frontier move")
			_check(floor.danger == step + 1, "explore charges once")
			var room := floor.get_current_room()
			if room.is_overrun():
				interceptions += 1
				_check(step >= 16 and session.has_pending_battle() and not session.pending_battle_grants_reward(), "intercept after sixteen")
			_settle(session)
			if room.is_overrun():
				continue
			match room.room_type:
				AdventureEnums.RoomType.CHEST:
					chests += 1
					_check(room.completed, "chest settles once")
				AdventureEnums.RoomType.ALTAR:
					altar_id = room.room_id
				AdventureEnums.RoomType.SHELTER:
					if not AdventureRevealService.targets(floor).is_empty():
						_check(session.use_camp_activity("scout"), "camp scouts")
		_check((interceptions > 0) == (budget > 16), "interception route")
		_check(AdventureRevealService.chest_count(run.floor_state) == chests, "only real chests count")
		if chapter_index == 0 and not altar_id.is_empty() and not run.party[0].curse_instances.is_empty():
			_learn(session, altar_id)
		var talents := run.party[0].learned_talents.size()
		_check(AdventureTravelService.remaining_to_boss(run.floor_state) == 1, "free return to boss approach")
		_check(session.request_move(boss.room_id).ok and run.floor_state.danger == budget, "boss reached on planned step")
		_check(session.has_pending_battle() and session.pending_battle_grants_reward(), "boss immediately starts")
		_check(int(run.pending_transaction.payload.danger_snapshot.bonus_percent) == (60 if budget > 16 else 40), "boss danger tier")
		print("HEX_JOURNEY: chapter %d, %d steps, %d interceptions" % [chapter_index + 1, budget, interceptions])
		_settle(session)
		if chapter_index == 0:
			var rng_before_next := run.random_streams.get_stream(&"shop").state
			_check(session.enter_next_floor(), "boss reward allows next map")
			_check(run.party[0].learned_talents.size() == talents, "talent persists on chapter change")
			_check(run.random_streams.get_stream(&"shop").state != rng_before_next and run.random_streams.get_stream(&"shop").seed == shop_seed, "next-map stocks continue global stream")
		else:
			_check(run.run_complete, "second boss completes run")
	session.save_store.delete_save()
	session.free()

func _settle(session: AdventureSessionService) -> void:
	var run := session.current_run
	if session.has_pending_battle():
		var payload := run.pending_transaction.payload.duplicate(true)
		session._save_only()
		var restored := session.save_store.load_run()
		# JSON restores numeric values as floats and StringName as String.
		var normalized: Dictionary = JSON.parse_string(JSON.stringify(payload))
		_check(restored != null and restored.pending_transaction.payload == normalized, "battle snapshot roundtrip")
		# 重开使用冻结的敌人与战斗序列。这里模拟胜利，真实首领行动另由各自专项检查覆盖。
		var scenario := session.consume_pending_battle_scenario()
		if scenario == null:
			scenario = AdventureBattleScenarioBuilder.build(restored, restored.pending_transaction.payload)
		var c := BattleController.new()
		c.setup(scenario)
		var result := BattleResult.from_controller(c, true)
		_check(session.resolve_pending_battle_result(result), "battle victory processed")
	elif run.pending_transaction.transaction_type == AdventureEnums.TransactionType.EVENT:
		var room := run.floor_state.get_current_room()
		var option: String = {"volley": "bypass", "armory": "withdraw", "salvage": "deck"}.get(room.content_id, "leave")
		_check(session.resolve_current_event(option).get("ok", false), "declared event choice resolved before travel")

	if session.has_pending_event_reward():
		_check(session.settle_pending_event_reward().ok, "resolve optional event rewards")
	if session.has_pending_reward():
		var reward: Dictionary = run.adventure_flags.pending_reward
		if not str(reward.get("curse_id", "")).is_empty():
			_check(session.claim_reward_curse(reward.curse_battle, reward.curse_id, run.party[0].adventure_character_id), "collect actual curse")
		_check(session.settle_pending_reward(), "release pending reward")


func _learn(session: AdventureSessionService, altar_id: String) -> void:
	var run := session.current_run
	var hero := run.party[0]
	if altar_id.is_empty() or hero.curse_instances.is_empty():
		_check(false, "altar and curse from exploration required")
		return
	if run.floor_state.current_room_id != altar_id:
		_check(session.request_move(altar_id).ok, "revisit altar")
	var id := hero.adventure_character_id
	var curse := hero.curse_instances[0]
	_check(AdventureAltarService.execute(session, "normal", id, curse.instance_id, "", 0, 1).ok, "purify earned curse")
	_check(AdventureTalentService.learn(session, id, 0, TalentCatalog.tree(hero)[0][1], "blessing"), "spend blessing")
	var restored := session.save_store.load_run()
	_check(restored != null and restored.party[0].learned_talents == hero.learned_talents and hero.blessing_progress == 0, "talent and spent route roundtrip")


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("HEX_JOURNEY: " + label)
