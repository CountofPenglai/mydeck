extends Node

var failures := 0

class FailingStore extends AdventureSaveStore:
	func save_run(_run: PartyRunState) -> Error:
		return ERR_CANT_CREATE
	func replace_with_new_run(_run: PartyRunState) -> Error:
		return ERR_CANT_CREATE

func _ready() -> void:
	if "--limited-save-child" in OS.get_cmdline_user_args():
		_check_limited_write_child()
		get_tree().quit(0 if failures == 0 else 1)
		return
	var session := AdventureSessionService.new()
	session.save_store = AdventureSaveStore.new("main_menu_diagnostic_session", "main_menu_diagnostic_legacy")
	session.save_store.delete_save()
	if not session.has_method("get_menu_state"):
		_check(false, "menu lifecycle API is missing")
	else:
		_check_lifecycle(session)
		_check_real_write_failure()
	session.save_store.delete_save()
	session.free()
	print("MAIN_MENU_SESSION: %s" % ("PASS" if failures == 0 else "FAIL"))
	get_tree().quit(0 if failures == 0 else 1)

func _check_real_write_failure() -> void:
	if OS.get_name() not in ["macOS", "Linux"]:
		print("MAIN_MENU_SESSION: file-size-limit probe skipped on this platform")
		return
	var store := AdventureSaveStore.new("main_menu_diagnostic_write_limit", "main_menu_diagnostic_legacy")
	store.delete_save()
	var session := AdventureSessionService.new()
	session.save_store = store
	_check(session.start_new_game(701, true).ok, "write-limit fixture created")
	_check(store.save_run(session.current_run) == OK, "write-limit backup created")
	var primary_bytes := FileAccess.get_file_as_string(store.save_path)
	var backup_bytes := FileAccess.get_file_as_string(store.backup_path)
	var output: Array = []
	# Restrict only a child process: opening succeeds, writes over 512/1024 bytes fail.
	var result := OS.execute("/bin/sh", PackedStringArray([
		ProjectSettings.globalize_path("res://tools/diagnostics/run_with_file_limit.sh"),
		OS.get_executable_path(), "--headless", "--path", ProjectSettings.globalize_path("res://"),
		"tools/diagnostics/main_menu_session_check.tscn", "--",
		"--main-menu-diagnostics", "--limited-save-child",
	]), output, true)
	_check(result == 0, "real partial write is rejected: %s" % str(output))
	_check(FileAccess.get_file_as_string(store.save_path) == primary_bytes, "partial write preserves primary")
	_check(FileAccess.get_file_as_string(store.backup_path) == backup_bytes, "partial write preserves backup")
	store.delete_save()
	session.free()

func _check_limited_write_child() -> void:
	var session := AdventureSessionService.new()
	session.save_store = AdventureSaveStore.new("main_menu_diagnostic_write_limit", "main_menu_diagnostic_legacy")
	session.current_run = session.save_store.load_run()
	var original := session.current_run
	_check(original != null, "limited child loads original run")
	var result := session.start_new_game(702, true)
	_check(not result.ok, "partial write reports failure")
	_check(session.current_run == original, "partial write never publishes candidate")
	# 合法完整存档才能进入写入阶段；空 Run 现在会先被 schema 拒绝。
	var small_run := session.save_store._deserialize_run(session.save_store._serialize_run(original))
	small_run.adventure_flags["write_limit_padding"] = "x".repeat(1500)
	_check(session.save_store.save_run(small_run) != OK, "buffered write flushed incompletely is rejected")
	_check(FileAccess.file_exists(session.save_store.temp_path), "failure occurred after temporary file opened")
	session.free()

func _check_lifecycle(session: AdventureSessionService) -> void:
	var state: Dictionary = session.call("get_menu_state")
	_check(not state.can_continue and state.can_start, "empty slot allows only new game")
	_check(session.current_run == null and not session.save_store.has_save(), "query has no creation side effect")
	var result: Dictionary = session.call("start_new_game", 777, false)
	_check(result.ok, "first game saved")
	if not result.ok:
		return
	var original := session.current_run
	var bytes := FileAccess.get_file_as_string(session.save_store.save_path)
	result = session.call("start_new_game", 888, false)
	_check(not result.ok and session.current_run == original, "overwrite requires confirmation")
	_check(FileAccess.get_file_as_string(session.save_store.save_path) == bytes, "cancel keeps saved run")
	state = session.call("get_menu_state")
	_check(state.can_continue and state.requires_confirmation, "valid unfinished run is continuable")
	original.run_failed = true
	_check(not session.call("get_menu_state").can_continue, "failed run cannot continue")
	original.run_failed = false
	original.run_complete = true
	_check(not session.call("get_menu_state").can_continue, "completed run cannot continue")
	original.run_complete = false
	var store := session.save_store
	var bad_store := FailingStore.new("main_menu_diagnostic_session", "main_menu_diagnostic_legacy")
	session.save_store = bad_store
	result = session.call("start_new_game", 999, true)
	_check(not result.ok and session.current_run == original, "failed save never publishes new run")
	result = session.call("prepare_return_to_menu", false)
	_check(not result.ok, "map return refuses failed save")
	session.save_store = store
	_check(FileAccess.get_file_as_string(store.save_path) == bytes, "failed operations keep disk bytes")
	_check_checkpoint(session)
	# Incompatible backups block Continue, never a confirmed fresh adventure.
	_write(store.backup_path, '{"version":999}')
	_check(session.call("get_menu_state").can_start, "future backup must not block new-game entry")
	_check(not session.call("start_new_game", 123, false).ok, "future backup replacement requires confirmation")
	_check(FileAccess.get_file_as_string(store.backup_path) == '{"version":999}', "cancel preserves future backup")
	result = session.call("start_new_game", 123, true)
	_check(result.ok, "confirmed new game replaces future backup")
	_check(not FileAccess.file_exists(store.backup_path), "previous adventure backup removed")
	_check(session.call("get_menu_state").can_continue, "fresh adventure immediately continuable")
	store.delete_save()
	_write(store.save_path, "broken")
	session.current_run = store.load_run()
	state = session.call("get_menu_state")
	_check(not state.can_continue and state.requires_confirmation, "corrupt slot requires explicit rebuilding")
	_check(not session.call("start_new_game", 123, false).ok, "corrupt save cannot silently be replaced")
	_check(session.call("start_new_game", 123, true).ok, "confirmed corrupt slot can start fresh")
	store.delete_save()
	_write(store.legacy_save_path, '{"version":6}')
	session.current_run = store.load_run()
	_check(not session.call("start_new_game", 123, false).ok, "legacy requires explicit new slot")
	_check(session.call("start_new_game", 123, true).ok, "legacy allows confirmed new slot")
	_check(not FileAccess.file_exists(store.legacy_save_path), "confirmed new adventure removes legacy progress")
	# Make valid backup then corrupt primary; restoration remains continuable.
	store.save_run(session.current_run)
	_write(store.save_path, "broken")
	session.current_run = store.load_run()
	_check(session.current_run != null and session.call("get_menu_state").can_continue, "valid backup can continue")

func _check_checkpoint(session: AdventureSessionService) -> void:
	var run := session.current_run
	var room := run.floor_state.get_adjacent_rooms(run.floor_state.current_room_id)[0]
	room.room_type = AdventureEnums.RoomType.NORMAL_BATTLE
	var payload := AdventureBattleSetupService.create_payload(run, room, AdventureEnums.EncounterTier.WEAK)
	run.begin_transaction(AdventureEnums.TransactionType.BATTLE, "battle_test", payload)
	_check(session.save_store.save_run(run) == OK, "battle fixture saved")
	var health := run.party[0].current_health
	var gold := run.gold
	var rng := run.random_streams.get_stream(&"shop").state
	var bytes := FileAccess.get_file_as_string(session.save_store.save_path)
	run.party[0].current_health = 1
	run.gold = 999
	var result: Dictionary = session.call("prepare_return_to_menu", true)
	_check(result.ok, "battle returns by reload")
	_check(session.current_run != run and session.current_run.party[0] != run.party[0], "fresh hero references")
	_check(session.current_run.party[0].current_health == health and session.current_run.gold == gold, "midbattle changes discarded")
	_check(session.current_run.random_streams.get_stream(&"shop").state == rng, "shop RNG unchanged")
	_check(FileAccess.get_file_as_string(session.save_store.save_path) == bytes, "battle return never writes partial state")
	result = session.call("prepare_continue")
	_check(result.ok and result.scene_path == AdventureSessionService.BATTLE_SCENE_PATH, "continue routes checkpoint to battle")
	_check(session.pending_battle_scenario != null, "battle scenario rebuilt")
	_check(JSON.stringify(session.current_run.pending_transaction.payload.danger_snapshot) == JSON.stringify(JSON.parse_string(JSON.stringify(payload.danger_snapshot))), "danger snapshot locked")
	# Committed result on disk wins over stale battle memory.
	var saved := session.save_store.load_run()
	saved.commit_transaction()
	saved.adventure_flags["interfloor_camp"] = true
	session.save_store.save_run(saved)
	result = session.call("prepare_return_to_menu", true)
	_check(result.ok and not session.has_pending_battle(), "submitted result cannot revive battle")
	result = session.call("prepare_continue")
	_check(result.ok and result.scene_path == AdventureSessionService.MAP_SCENE_PATH, "postbattle continues on map")

func _write(path: String, value: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(value)
	file.close()

func _check(value: bool, label: String) -> void:
	if not value:
		failures += 1
		printerr("MAIN_MENU_SESSION: " + label)
