extends Node

var failures := 0

func _ready() -> void:
	var isolated := AdventureSaveStore.new("new_run_isolated_test")
	_check(isolated.legacy_save_path == "user://new_run_isolated_test_legacy.json", "custom slots must not inherit global legacy progress")
	_check(AdventureSaveStore.new().legacy_save_path == "user://adventure_run.json", "default gameplay slot retains its own legacy path")
	for previous in ['{"version":7}', '{"version":999}', 'broken']:
		_test_confirmed_replacement(previous)
	_test_failed_rotation_restores_progress()
	_test_temporary_only_requires_confirmation()
	if failures == 0: print("NEW_ADVENTURE_SAVE: PASS")
	get_tree().quit(failures)

func _test_confirmed_replacement(previous: String) -> void:
	var session := AdventureSessionService.new()
	var store := AdventureSaveStore.new("new_run_replace_test", "new_run_replace_legacy_test")
	session.save_store = store
	var paths: Array[String] = [store.save_path, store.backup_path, store.temp_path, store.legacy_save_path, store.legacy_backup_path]
	for path in paths: _write(path, previous)
	session.current_run = store.load_run()
	_check(session.get_menu_state().can_start, "old data must not disable Start")
	_check(not session.start_new_game(444, false).ok, "existing progress requires confirmation")
	for path in paths:
		_check(FileAccess.get_file_as_string(path) == previous, "cancel preserves each previous file")
	_check(session.start_new_game(444, true).ok, "confirmed replacement succeeds")
	var loaded := store.load_run()
	_check(loaded != null and loaded.run_seed == 444, "only new adventure is loadable")
	for path in paths:
		if path != store.save_path:
			_check(not FileAccess.file_exists(path), "previous backups and temporary files removed")
	# No abandoned adventure should resurrect via the fallback path.
	_write(store.save_path, "broken")
	_check(store.load_run() == null, "cannot restore previous adventure after starting fresh")
	for path in paths:
		if FileAccess.file_exists(path): DirAccess.remove_absolute(path)
	session.free()

func _test_failed_rotation_restores_progress() -> void:
	var session := AdventureSessionService.new()
	var store := AdventureSaveStore.new("new_run_rollback_test", "new_run_rollback_legacy_test")
	session.save_store = store
	_check(session.start_new_game(333, true).ok, "rollback fixture starts")
	var original := session.current_run
	var old_bytes := FileAccess.get_file_as_string(store.save_path)
	_write(store.backup_path, "old backup bytes")
	_write(store.temp_path, "old temporary bytes")
	# A directory forces failure after backup/temp were held; primary must stay untouched.
	_check(DirAccess.make_dir_absolute(store.legacy_save_path) == OK, "directory collision fixture created")
	var result := session.start_new_game(444, true)
	_check(not result.ok and session.current_run == original, "failed rotation keeps old in-memory run")
	_check(FileAccess.get_file_as_string(store.save_path) == old_bytes, "failed rotation restores primary bytes")
	_check(FileAccess.get_file_as_string(store.backup_path) == "old backup bytes", "failed rotation restores backup bytes")
	_check(FileAccess.get_file_as_string(store.temp_path) == "old temporary bytes", "failed rotation restores temporary bytes")
	_check(DirAccess.dir_exists_absolute(store.legacy_save_path), "replacement never removes directories")
	DirAccess.remove_absolute(store.legacy_save_path)
	store.delete_save()
	session.free()

func _test_temporary_only_requires_confirmation() -> void:
	var session := AdventureSessionService.new()
	var store := AdventureSaveStore.new("new_run_temp_test", "new_run_temp_legacy_test")
	session.save_store = store
	_write(store.temp_path, "unclassified previous temp")
	_check(session.get_menu_state().can_start and session.get_menu_state().requires_confirmation, "temporary-only slot still warns")
	_check(not session.start_new_game(444, false).ok, "temporary-only progress is not silently removed")
	_check(FileAccess.get_file_as_string(store.temp_path) == "unclassified previous temp", "cancel preserves temporary-only file")
	_check(session.start_new_game(444, true).ok and not FileAccess.file_exists(store.temp_path), "confirmed new run clears temporary-only progress")
	store.delete_save()
	session.free()

func _write(path: String, contents: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(contents)
	file.close()

func _check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		printerr("NEW_ADVENTURE_SAVE: FAIL " + message)
