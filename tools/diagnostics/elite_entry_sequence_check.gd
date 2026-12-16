extends Node

class MemoryStore extends AdventureSaveStore:
	var reject := false
	var saved := {}
	func save_run(run: PartyRunState) -> Error:
		if reject:
			return ERR_FILE_CANT_WRITE
		saved = _serialize_run(run)
		return OK if AdventureSaveSchema.get_payload_status(saved) == AdventureSaveSchema.PayloadStatus.CURRENT else ERR_INVALID_DATA

var failures := 0

func _ready() -> void:
	_test_selector()
	_test_entry()
	print("ELITE_ENTRY_SEQUENCE: %s" % ("PASS" if failures == 0 else "FAIL"))
	get_tree().quit(failures)

func _test_selector() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 991
	var twin := RandomNumberGenerator.new()
	twin.seed = 991
	var pool := [{"id": "first"}, {"id": "second"}, {"id": "third"}]
	var before := pool.duplicate(true)
	for last in [&"", &"third", &"first"]:
		var chosen := ChapterOneEliteSelection.pick(pool, last, rng)
		twin.randf()
		_check(rng.state == twin.state and chosen.id != last and pool == before, "three pool consumes exactly once and excludes only last")
	var choice := ChapterOneEliteSelection.pick(pool.slice(0, 2), &"first", rng)
	twin.randf()
	_check(choice.id == "second" and rng.state == twin.state, "single remaining still consumes once")
	choice = ChapterOneEliteSelection.pick([pool[0]], &"first", rng)
	twin.randf()
	_check(choice.id == "first" and rng.state == twin.state, "a sole elite may repeat, still consuming one draw")
	var old := rng.state
	_check(ChapterOneEliteSelection.pick([], &"", rng).is_empty() and rng.state == old, "empty pool fails before draw")

func _test_entry() -> void:
	var session := AdventureSessionService.new()
	var store := MemoryStore.new("elite_entry_diagnostic")
	session.save_store = store
	session.current_run = AdventureRunLifecycle.build_run(57199, AdventureDefinition.new())
	var run := session.current_run
	var elites: Array[AdventureRoomState] = []
	for room in run.floor_state.rooms:
		if room.room_type == AdventureEnums.RoomType.ELITE_BATTLE:
			_check(ChapterOneEliteSelection.is_pending(run, room), "map generation defers elite identity")
		if room.room_type in [AdventureEnums.RoomType.NORMAL_BATTLE, AdventureEnums.RoomType.ELITE_BATTLE] and elites.size() < 3:
			room.room_type = AdventureEnums.RoomType.ELITE_BATTLE
			room.runtime_data = {"encounter_pending": true}
			room.content_revealed = true
			elites.append(room)
	AdventureDangerService.advance(run.floor_state, "", run.random_streams.get_stream(&"map_events"), 6)
	var initial := store._serialize_run(run)
	for room in elites:
		var preview := AdventureEncounterPreviewService.describe(run, room)
		_check(preview.enemies.is_empty() and preview.encounter_pending, "scout only reveals pending elite type")
	_check(store._serialize_run(run) == initial, "all previews preserve six streams and room state")
	var ids: Array[String] = []
	for room in elites:
		var before := store._serialize_run(run)
		store.reject = true
		_check(not session._activate_current_room(room), "entry save failure reported")
		_check(store._serialize_run(run) == before, "failed entry rolls back room/history/random/pending")
		store.reject = false
		_check(session._activate_current_room(room), "entry retry succeeds")
		var payload := run.pending_transaction.payload.duplicate(true)
		ids.append(payload.encounter_id)
		if ids.size() == 1:
			_check(AdventureDangerService.due(run.floor_state), "first entry advances curse once")
		if ids.size() == 2:
			_check(payload.danger_snapshot.source == "danger" and run.floor_state.curse_countdowns.is_empty(), "due elite consumes one countdown")
			_check(payload.enemy_archetypes[int(payload.danger_snapshot.empowered_slot)] in ["phalanx", "sunken_anchor"], "correct elite member")
		var after := store._serialize_run(run)
		_check(session._activate_current_room(room) and store._serialize_run(run) == after, "same pending entry does not redraw")
		var loaded := store._deserialize_run(JSON.parse_string(JSON.stringify(after)))
		_check(loaded != null and loaded.pending_transaction.payload == JSON.parse_string(JSON.stringify(payload)) and loaded.random_streams.to_dict() == run.random_streams.to_dict(), "reload preserves locked elite and RNG")
		var result := BattleResult.new()
		result.victory = true
		result.battle_id = payload.battle_id
		result.battle_rng_after = payload.battle_rng_start
		_check(session.resolve_pending_battle_result(result), "entry finishes through normal battle result")
	_check(ids.size() == 3 and not ids.has("kraken_elite"), "three active elite encounters")
	for i in range(1, ids.size()):
		if ChapterOneEliteSelection.POOL.size() == 1:
			_check(ids[i] == ids[i - 1], "sole elite remains playable across rooms")
		else:
			_check(ids[i] != ids[i - 1], "multiple elites cannot repeat consecutively")
	var corrupt := initial.duplicate(true)
	for room in corrupt.floor.rooms:
		if int(room.type) == AdventureEnums.RoomType.NORMAL_BATTLE:
			room.runtime_data = {"encounter_pending": true}
			break
	_check(AdventureSaveSchema.get_payload_status(corrupt) == AdventureSaveSchema.PayloadStatus.CORRUPT, "pending exception does not hide missing normal encounters")
	session.free()

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("ELITE_ENTRY_SEQUENCE: FAIL " + label)
