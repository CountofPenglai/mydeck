extends Node
var failures := 0

func _ready() -> void:
	for seed in [20260921, 777]:
		_run_journey(seed)
	print("HEX_JOURNEY: %s" % ("PASS" if failures == 0 else "FAIL"))
	get_tree().quit(0 if failures == 0 else 1)

func _run_journey(seed: int) -> void:
	var session := AdventureSessionService.new()
	session.save_store = AdventureSaveStore.new("hex_diagnostic_journey_v7")
	session.start_new_demo(seed)
	for chapter_index in range(2):
		var run := session.current_run
		_check(run.floor_state.danger == 0, "each map resets danger")
		_check(run.floor_index == chapter_index, "chapter advances")
		var initial_shop_rng := run.random_streams.get_stream(&"shop").state
		var shop_seed := run.random_streams.get_stream(&"shop").seed
		var saw_scout := false
		var restocked := false
		var chests := 0
		var altar_id := ""
		# Explore a deterministic frontier, settling actual generated content.
		for step in range(46):
			run = session.current_run
			var target: AdventureRoomState
			for room in run.floor_state.rooms:
				if room.visited or room.room_type == AdventureEnums.RoomType.BOSS_BATTLE:
					continue
				if not AdventureTravelService.plan(run.floor_state, room.room_id).is_empty():
					target = room
					break
			if target == null:
				break
			var before := run.floor_state.danger
			_check(session.request_move(target.room_id).get("ok", false), "frontier move")
			_check(run.floor_state.danger == before + 1, "explore charges once")
			_settle(session)
			var room := run.floor_state.get_current_room()
			if room.room_type == AdventureEnums.RoomType.CHEST:
				chests += 1
				_check(room.completed, "chest settles once")
			if room.room_type == AdventureEnums.RoomType.ALTAR:
				altar_id = room.room_id
			if room.room_type == AdventureEnums.RoomType.SHELTER and not saw_scout:
				var candidates := session.get_scout_candidates()
				if not candidates.is_empty():
					var selected: Array[String] = [candidates[0]]
					_check(session.request_scout(selected).get("ok", false), "camp scouts")
					saw_scout = true
			if room.room_type == AdventureEnums.RoomType.SHOP and not restocked:
				var shop_id := room.room_id
				var neighbor: AdventureRoomState
				for adjacent in run.floor_state.get_adjacent_rooms(shop_id):
					if adjacent.visited:
						neighbor = adjacent
						break
				if neighbor != null:
					_check(session.request_move(neighbor.room_id).get("ok", false), "leave shop")
					_settle(session)
					var danger := run.floor_state.danger
					_check(session.request_move(shop_id).get("ok", false), "physically revisit shop")
					_check(run.floor_state.danger == danger, "shop arrival itself free")
					_check(session.request_shop_restock().get("ok", false), "confirm paid restock")
					_check(run.floor_state.danger == danger + 1, "explicit restock dangerous")
					restocked = true
		run = session.current_run
		_check(chests == 3, "three hidden chests per map")
		if chapter_index == 0:
			_learn(session, altar_id)
		_check(run.floor_state.danger >= 24, "journey reaches final danger tier")
		_check(run.floor_state.triggered_thresholds.has(6) and run.floor_state.triggered_thresholds.has(12), "both chest reveals triggered")
		_check(saw_scout and restocked, "journey includes camp and shop")
		_check(run.random_streams.get_stream(&"shop").state != initial_shop_rng, "shop stream progresses")
		var boss: AdventureRoomState
		for room in run.floor_state.rooms:
			if room.room_type == AdventureEnums.RoomType.BOSS_BATTLE:
				boss = room
				break
		# Expose an explored route naturally, without changing topology.
		for step in range(48):
			if not AdventureTravelService.plan(run.floor_state, boss.room_id).is_empty():
				break
			var closest: AdventureRoomState
			for room in run.floor_state.rooms:
				if room.visited or AdventureTravelService.plan(run.floor_state, room.room_id).is_empty():
					continue
				if closest == null or BattleHexGrid.distance(room.cell, boss.cell) < BattleHexGrid.distance(closest.cell, boss.cell):
					closest = room
			_check(closest != null, "boss reachable frontier")
			if closest == null:
				break
			session.request_move(closest.room_id)
			_settle(session)
		_check(session.request_move(boss.room_id).get("ok", false), "boss entered")
		_check(session.has_pending_battle(), "boss immediately starts")
		_check(int(run.pending_transaction.payload.danger_snapshot.bonus_percent) == 60, "boss uses capped danger")
		_settle(session)
		if chapter_index == 0:
			var rng_before_next := run.random_streams.get_stream(&"shop").state
			_check(session.enter_next_floor(), "boss reward allows next map")
			_check(run.party[0].learned_talents.size() == 1, "talent persists on chapter change")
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
		var option := "nature_resolve" if room.content_id == "nature_blessing" else "leave"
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
