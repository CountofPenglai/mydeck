extends Node

class MemoryStore extends AdventureSaveStore:
	var reject := false
	func save_run(run: PartyRunState) -> Error:
		if reject:
			return ERR_FILE_CANT_WRITE
		return OK if AdventureSaveSchema.get_payload_status(_serialize_run(run)) == AdventureSaveSchema.PayloadStatus.CURRENT else ERR_INVALID_DATA

var failures := 0

func _ready() -> void:
	_test_party_result_atomicity()
	var run := AdventureRunLifecycle.build_run(713519, AdventureDefinition.new())
	var session := AdventureSessionService.new()
	var store := MemoryStore.new("battle_rng_diagnostic")
	session.save_store = store
	session.current_run = run
	var rooms: Array = run.floor_state.rooms.filter(func(room): return room.room_type == AdventureEnums.RoomType.NORMAL_BATTLE)
	var room: AdventureRoomState = rooms[0]
	var initial := run.random_streams.to_dict()
	store.reject = true
	_check(not session._prepare_battle_transaction(room, AdventureEnums.EncounterTier.WEAK), "entry save rejected")
	_check(run.random_streams.to_dict() == initial, "entry rollback restores streams")
	store.reject = false
	_check(session._prepare_battle_transaction(room, AdventureEnums.EncounterTier.WEAK), "entry committed")
	var clean := AdventureRunLifecycle.build_run(713519, AdventureDefinition.new())
	var clean_entry := AdventureBattleSetupService.try_create_payload(clean, clean.floor_state.get_room(room.room_id), AdventureEnums.EncounterTier.WEAK)
	_check(clean_entry.ok and clean_entry.payload == run.pending_transaction.payload and clean.random_streams.to_dict() == run.random_streams.to_dict(), "failed entry retry equals clean generation")
	var payload := run.pending_transaction.payload.duplicate(true)
	var locked := run.random_streams.to_dict()
	_check(locked.streams.battle == payload.battle_rng_start, "entry cursor equals runtime start")
	_check(locked.streams.battle != initial.streams.battle, "layout consumes battle stream")
	for id in [&"shop", &"card_rewards", &"equipment_rewards", &"map_events"]:
		_check(locked.streams[str(id)] == initial.streams[str(id)], "entry stream isolation " + str(id))
	for i in range(3):
		var scenario := AdventureBattleScenarioBuilder.build(run, payload)
		_check(scenario != null and scenario.battle_rng_start == payload.battle_rng_start, "rebuild uses frozen start")
		AdventureEncounterPreviewService.describe(run, room)
	_check(run.random_streams.to_dict() == locked, "read-only rebuild/preview")
	var working := BattleRandomContext.from_snapshot(payload.battle_rng_start)
	var replay := BattleRandomContext.from_snapshot(payload.battle_rng_start)
	for i in range(12):
		_check(working.get_rng().randi() == replay.get_rng().randi(), "same battle restart replay")
	_check(run.random_streams.to_dict() == locked, "working RNG not published early")
	var result := BattleResult.new()
	result.victory = true
	result.battle_id = "different_battle"
	result.battle_rng_after = working.to_snapshot()
	_check(not session.resolve_pending_battle_result(result), "wrong battle result rejected")
	result.battle_id = payload.battle_id
	store.reject = true
	_check(not session.resolve_pending_battle_result(result), "result save rejected")
	_check(run.floor_state.battle_victories == 0 and run.random_streams.to_dict() == locked and run.pending_transaction.payload == payload, "failed result rolls back victory and streams")
	store.reject = false
	_check(session.resolve_pending_battle_result(result), "result committed")
	_check(BattleRandomContext.capture(run.random_streams.get_stream(&"battle")) == working.to_snapshot(), "final cursor published")
	var after := run.random_streams.to_dict()
	_check(session.resolve_pending_battle_result(result) and run.random_streams.to_dict() == after, "duplicate result idempotent")
	var resumed := store._deserialize_run(JSON.parse_string(JSON.stringify(store._serialize_run(run))))
	_check(resumed != null and resumed.random_streams.to_dict() == after, "save/load keeps all six cursors")
	_check(resumed.floor_state.battle_victories == 1 and run.floor_state.battle_victories == 1, "duplicate result and reload still count just one victory")
	var next: AdventureRoomState = rooms[1] if rooms.size() > 1 else room
	_check(session._prepare_battle_transaction(next, AdventureEnums.EncounterTier.WEAK), "second battle prepared")
	_check(run.pending_transaction.payload.battle_id != payload.battle_id, "battle IDs distinct")
	_check(run.pending_transaction.payload.battle_rng_start != payload.battle_rng_start, "next battle continues run stream")
	var snapshot := store._serialize_run(run)
	snapshot.pending.payload.erase("battle_rng_start")
	_check(AdventureSaveSchema.get_payload_status(snapshot) == AdventureSaveSchema.PayloadStatus.CORRUPT, "missing battle snapshot rejected")
	snapshot = store._serialize_run(run)
	snapshot.pending.payload.battlefield_generation_version = 1
	snapshot.pending.payload.erase("battlefield_layout")
	_check(AdventureSaveSchema.get_payload_status(snapshot) != AdventureSaveSchema.PayloadStatus.CURRENT, "current adventure cannot restore runtime-generated legacy layout")
	var bosses: Array = clean.floor_state.rooms.filter(func(candidate): return candidate.room_type == AdventureEnums.RoomType.BOSS_BATTLE)
	var boss := AdventureBattleSetupService.try_create_payload(clean, bosses[0], AdventureEnums.EncounterTier.BOSS)
	_check(boss.ok and boss.payload.has("battlefield_layout"), "boss freezes full layout and spawns")
	_check(AdventureBattleScenarioBuilder.build(clean, boss.payload) != null, "boss layout restores")
	session.free()
	print("BATTLE_RANDOM_STREAM: %s" % ("PASS" if failures == 0 else "FAIL"))
	get_tree().quit(0 if failures == 0 else 1)

func _test_party_result_atomicity() -> void:
	var session := AdventureSessionService.new()
	var store := MemoryStore.new("battle_party_atomic_diagnostic")
	session.save_store = store
	session.current_run = AdventureRunLifecycle.build_run(9190, AdventureDefinition.new())
	var run := session.current_run
	var room: AdventureRoomState = run.floor_state.rooms.filter(func(r): return r.room_type == AdventureEnums.RoomType.NORMAL_BATTLE)[0]
	_check(session._prepare_battle_transaction(room, AdventureEnums.EncounterTier.WEAK), "party fixture enters battle")
	var c := BattleController.new()
	c.setup(session.pending_battle_scenario)
	var before := store._serialize_run(run)
	var local := c.player_units[0].character_state
	local.current_health -= 3
	var expected := local.current_health
	c._commit_battle_result(true)
	var result := BattleResult.from_controller(c, true)
	_check(store._serialize_run(run) == before, "battle completion does not publish live hero changes")
	store.reject = true
	_check(not session.resolve_pending_battle_result(result) and store._serialize_run(run) == before, "failed result preserves heroes, random and pending battle")
	store.reject = false
	_check(session.resolve_pending_battle_result(result), "party result retry commits")
	_check(run.party[0].current_health == expected, "successful result applies runtime health once")
	session.free()

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("BATTLE_RANDOM_STREAM: FAIL " + label)
