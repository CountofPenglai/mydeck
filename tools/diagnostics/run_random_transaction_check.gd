extends Node

class MemoryStore extends AdventureSaveStore:
	var reject := true
	var saved := {}
	func save_run(run: PartyRunState) -> Error:
		if reject:
			return ERR_FILE_CANT_WRITE
		saved = _serialize_run(run)
		return OK if AdventureSaveSchema.get_payload_status(saved) == AdventureSaveSchema.PayloadStatus.CURRENT else ERR_INVALID_DATA

var failures := 0

func _ready() -> void:
	var session := AdventureSessionService.new()
	var store := MemoryStore.new("rng_transaction_diagnostic")
	session.save_store = store
	session.current_run = AdventureRunLifecycle.build_run(817331, AdventureDefinition.new())
	var original := session.current_run
	var hero := original.party[0]
	var before := store._serialize_run(original)
	var adjacent := original.floor_state.get_adjacent_rooms(original.floor_state.current_room_id)[0]
	var rejected_move := session.request_move(adjacent.room_id, "failed_move")
	_check(not rejected_move.ok and store._serialize_run(original) == before, "unsaved move leaves no partial command metadata")
	var first := {}
	var operation := func() -> Dictionary:
		var room := session.current_run.floor_state.rooms.filter(func(r): return r.is_combat_room())[0] as AdventureRoomState
		var reward := AdventureRewardService.new().create_battle_reward(session.current_run, room, AdventureEnums.EncounterTier.ELITE)
		first["reward"] = reward.duplicate(true)
		session.current_run.adventure_flags["test_reward"] = reward
		session.current_run.gold += 7
		return {"ok": true}
	var failed: Dictionary = AdventureRunCommand.execute(session, operation)
	_check(not failed.ok and store._serialize_run(original) == before, "failed save leaves content and all streams unchanged")
	var first_reward: Dictionary = first.reward.duplicate(true)
	store.reject = false
	var applied: Dictionary = AdventureRunCommand.execute(session, operation)
	_check(applied.ok and first.reward == first_reward, "retry produces identical reward")
	_check(session.current_run == original and original.party[0] == hero, "published run preserves live references")
	_check(store.saved == store._serialize_run(original), "published content matches committed snapshot")
	var restored := store._deserialize_run(JSON.parse_string(JSON.stringify(store.saved)))
	for id in RunRandomStreams.IDS:
		_check(restored.random_streams.get_stream(id).randi() == original.random_streams.get_stream(id).randi(), "reload resumes " + str(id))
	# 使用真实可领取的补给事件检查准备阶段写入与回滚。
	var event_room: AdventureRoomState = original.floor_state.rooms.filter(func(r): return r.room_type == AdventureEnums.RoomType.MYSTERY)[0]
	event_room.room_type = AdventureEnums.RoomType.EVENT
	event_room.content_id = "case"
	original.floor_state.current_room_id = event_room.room_id
	event_room.completed = false
	store.reject = true
	before = store._serialize_run(original)
	_check(not session._save_only() and store._serialize_run(original) == before, "failed event preparation rolls back choices and RNG")
	store.reject = false
	_check(session._save_only(), "event candidates prepared and saved")
	before = store._serialize_run(original)
	var choices: Array = event_room.runtime_data.supplies
	_check(choices.size() == mini(3, AdventureRewardService.REWARD_CATALOG.consumables.size()), "event locks available consumable choices without inventing items")
	for i in range(3):
		_check(event_room.runtime_data.supplies == choices, "event query reads locked choices")
	_check(store._serialize_run(original) == before, "event getters preserve all state")
	restored = store._deserialize_run(JSON.parse_string(JSON.stringify(before)))
	_check(restored.floor_state.get_current_room().runtime_data.supplies == choices, "event candidates survive reload")
	if not choices.is_empty():
		var choice := [choices[0]]
		var count := hero.get_inventory_item_count()
		store.reject = true
		_check(not session.resolve_current_event("single", choice).ok and store._serialize_run(original) == before, "failed shared claim is rolled back")
		store.reject = false
		_check(session.resolve_current_event("single", choice).ok, "smuggler supply goes directly to shared bag")
		_check(not session.resolve_current_event("single", choice).ok, "supply cannot be claimed twice")
		var saved := store._deserialize_run(JSON.parse_string(JSON.stringify(store.saved)))
		for member in saved.party:
			_check(member.get_inventory_item_count() == count + 1 and is_same(member.inventory, saved.party[0].inventory), "shared item survives reload")
	session.free()
	_check_curse_atomicity()
	_check_scout_and_equipment()
	print("RUN_RANDOM_TRANSACTION: %s" % ("PASS" if failures == 0 else "FAIL"))
	get_tree().quit(0 if failures == 0 else 1)

func _check_scout_and_equipment() -> void:
	var session := AdventureSessionService.new()
	var store := MemoryStore.new("rng_scout_diagnostic")
	session.save_store = store
	var run := AdventureRunLifecycle.build_run(1852, AdventureDefinition.new())
	session.current_run = run
	for room in run.floor_state.rooms:
		if room.room_type == AdventureEnums.RoomType.SHELTER:
			run.floor_state.current_room_id = room.room_id
			break
	var camp := run.floor_state.get_current_room()
	camp.rest_used = true
	camp.runtime_data.actions = []
	camp.runtime_data.supplies = ChapterEvents.supplies(run, 3)
	var before := store._serialize_run(run)
	_check(not session.use_camp_activity("scout") and before == store._serialize_run(run), "failed scout restores map and actions")
	store.reject = false
	_check(session.use_camp_activity("scout") and AdventureCamp.remaining(camp) == 2 and AdventureRevealService.targets(run.floor_state).is_empty(), "retry spends one action")
	var service := session.reward_service
	service._ensure_catalog()
	for equipment in service._equipment_pool:
		run.equipment_reward_drawn_paths.append(equipment.resource_path)
	var choices := service.get_equipment_candidates(run, 73, 3, 1, true)
	before = store._serialize_run(run)
	_check(not choices.is_empty() and service.get_equipment_candidates(run, 73, 3, 1, true) == choices and before == store._serialize_run(run), "required equipment remains available and locked")
	run.floor_index = 1
	run.floor_state = AdventureMapGenerator.new().generate(run.run_seed, 1, null, run.random_streams)
	var gate: AdventureRoomState = run.floor_state.rooms.filter(func(r): return r.room_type == AdventureEnums.RoomType.MYSTERY)[0]
	gate.room_type = AdventureEnums.RoomType.EVENT
	gate.content_id = "nail"
	gate.runtime_data.clear()
	AdventureEncounterContent.populate(run.floor_state, run.random_streams.get_stream(&"enemies"))
	run.floor_state.current_room_id = gate.room_id
	gate.visited = true
	gate.content_revealed = true
	session._activate_current_room(gate)
	before = store._serialize_run(run)
	store.reject = true
	_check(not session.resolve_current_event("fight").ok and session.pending_battle_scenario == null and before == store._serialize_run(run), "failed fight transition keeps decision and RNG")
	store.reject = false
	_check(session.resolve_current_event("fight").ok and session.has_pending_battle(), "retry commits encounter")
	session.free()


func _check_curse_atomicity() -> void:
	var session := AdventureSessionService.new()
	var store := MemoryStore.new("rng_curse_diagnostic")
	session.save_store = store
	session.current_run = AdventureRunLifecycle.build_run(7441, AdventureDefinition.new())
	var run := session.current_run
	var hero := run.party[0]
	AdventureDangerService.advance(run.floor_state, run.random_streams.get_stream(&"enemies"), 5)
	hero.acquire_curse(CurseCatalog.find("blood"))
	hero.acquire_curse(CurseCatalog.find("blood"))
	var before := store._serialize_run(run)
	var result := BattleResult.new()
	result.victory = true
	var snapshot := hero.duplicate(true) as CharacterState
	snapshot.curse_instances[1].transform_to_report()
	result.hero_states.append(snapshot)
	var operation := func(): return AdventureBattlePartyCommit.apply(session.current_run, result)
	_check(not AdventureRunCommand.execute(session, operation), "failed write")
	_check(store._serialize_run(run) == before, "rollback includes danger, reports and random cursor")
	store.reject = false
	_check(AdventureRunCommand.execute(session, operation), "retry succeeds")
	_check(hero.curse_progress == 0 and hero.pending_talent_routes == PackedStringArray(["curse"]) and run.corruption == 6 and run.floor_state.danger == 5 and run.floor_state.danger_curses.size() == 1, "one corruption, no danger")
	_check(hero.curse_instances[1].report_active and hero.create_industry_cards().size() == 1, "same-name copy remains")
	before = store._serialize_run(run)
	_check(AdventureRunCommand.execute(session, operation) and store._serialize_run(run) == before, "duplicate commit adds nothing")
	var twin := store._deserialize_run(JSON.parse_string(JSON.stringify(store.saved)))
	_check(twin != null and twin.party[0].curse_instances[1].instance_id == hero.curse_instances[1].instance_id and twin.party[0].get_active_curses().size() == 1, "active copy survives reload")
	session.free()


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("RUN_RANDOM_TRANSACTION: FAIL " + message)
