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
	# Preparation is a write boundary, but a failed save must not publish its choices.
	hero.distortion_progress = 100
	before = store._serialize_run(original)
	store.reject = true
	_check(not session._save_only(), "preparation save failure reported")
	_check(store._serialize_run(original) == before, "failed preparation does not consume map RNG or cache choices")
	store.reject = false
	_check(session._save_only(), "preparation save succeeds")
	before = store._serialize_run(original)
	var options := session.get_distortion_reward_options(hero.adventure_character_id)
	_check(not options.is_empty(), "milestone choices prepared before display")
	for i in range(3):
		_check(session.get_distortion_reward_options(hero.adventure_character_id) == options, "repeat choices identical")
	_check(store._serialize_run(original) == before, "getters preserve every stream and cache")
	# 使用正式生成的危险事件，保留地图阶段冻结的遭遇快照。
	var event_room: AdventureRoomState = original.floor_state.rooms.filter(func(r): return r.runtime_data.has("danger_encounter"))[0]
	event_room.content_id = "hermit_house"
	original.floor_state.current_room_id = event_room.room_id
	event_room.completed = false
	_check(session._save_only(), "event candidates prepared and saved")
	before = store._serialize_run(original)
	var choices := session._get_locked_event_consumables(event_room, "take_supply")
	_check(choices.size() == mini(3, AdventureRewardService.REWARD_CATALOG.consumables.size()), "event locks available consumable choices without inventing items")
	for i in range(3):
		_check(session._get_locked_event_consumables(event_room, "take_supply") == choices, "event query reads locked choices")
	_check(store._serialize_run(original) == before, "event getters preserve all state")
	restored = store._deserialize_run(JSON.parse_string(JSON.stringify(before)))
	_check(restored.floor_state.get_current_room().runtime_data.event_consumables_take_supply == choices, "event candidates survive reload")
	session.free()
	_check_camp_milestone_atomicity(false)
	_check_camp_milestone_atomicity(true)
	print("RUN_RANDOM_TRANSACTION: %s" % ("PASS" if failures == 0 else "FAIL"))
	get_tree().quit(0 if failures == 0 else 1)

func _check_camp_milestone_atomicity(transfer: bool) -> void:
	var label := "transfer" if transfer else "seal"
	var session := AdventureSessionService.new()
	var store := MemoryStore.new("rng_camp_diagnostic")
	session.save_store = store
	session.current_run = AdventureRunLifecycle.build_run(7441, AdventureDefinition.new())
	var run := session.current_run
	run.adventure_flags["interfloor_camp"] = true
	run.camp_points = 5
	run.ritual_points = 5
	var hero := run.party[0]
	var receiver := run.party[1]
	for character in [hero, receiver]:
		character.curse_instances.clear()
		character.sealed_curse_id = ""
		character.claimed_distortion_milestones.clear()
		character.distortion_progress = 0
	hero.distortion_progress = 2
	var curse := CurseInstance.new()
	curse.definition = load("res://resources/curses/counterfeit.tres")
	curse.state = CurseInstance.State.REPORT
	curse.depth = 1
	hero.curse_instances.append(curse)
	var operation := session.transfer_curse_at_camp.bind(hero.adventure_character_id, "counterfeit", receiver.adventure_character_id) if transfer else session.seal_curse_at_camp.bind(hero.adventure_character_id, "counterfeit")
	var before := store._serialize_run(run)
	_check(not hero.has_pending_distortion_reward(), label + " fixture has not reached raised threshold")
	_check(not bool(operation.call()), label + " reports failed save")
	_check(store._serialize_run(run) == before, label + " failed save preserves both heroes, costs, caches and RNG")
	# 从同一输入一次成功，和失败后重试必须得到完全相同的结果。
	var twin := AdventureSessionService.new()
	var twin_store := MemoryStore.new("rng_camp_twin_diagnostic")
	twin_store.reject = false
	twin.save_store = twin_store
	twin.current_run = twin_store._deserialize_run(before)
	var twin_ok := twin.transfer_curse_at_camp(hero.adventure_character_id, "counterfeit", receiver.adventure_character_id) if transfer else twin.seal_curse_at_camp(hero.adventure_character_id, "counterfeit")
	_check(twin_ok, label + " clean attempt succeeds")
	store.reject = false
	_check(bool(operation.call()), label + " retry succeeds")
	_check(store._serialize_run(run) == twin_store._serialize_run(twin.current_run), label + " retry matches clean attempt including RNG and choices")
	_check(run.party[0] == hero and run.party[1] == receiver, label + " keeps live hero references")
	_check(hero.has_pending_distortion_reward(), label + " unlocks milestone")
	_check(run.camp_points == (4 if transfer else 3) and run.ritual_points == (4 if transfer else 3), label + " charges exactly once")
	if transfer:
		_check(hero.get_curse("counterfeit") == null and receiver.get_curse("counterfeit") != null, "transfer publishes both owners")
	else:
		_check(hero.get_curse("counterfeit").sealed, "seal publishes curse state")
	var options := session.get_distortion_reward_options(hero.adventure_character_id)
	_check(options.size() == 3, label + " prepares all random milestone options")
	before = store._serialize_run(run)
	_check(not bool(operation.call()) and store._serialize_run(run) == before, label + " repeated invalid action does not charge or draw")
	twin.current_run = twin_store._deserialize_run(JSON.parse_string(JSON.stringify(store.saved)))
	_check(twin.get_distortion_reward_options(hero.adventure_character_id) == options, label + " saved options survive reload")
	_check(store._serialize_run(run) == before, label + " query does not consume RNG")
	twin.free()
	session.free()

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("RUN_RANDOM_TRANSACTION: FAIL " + message)
