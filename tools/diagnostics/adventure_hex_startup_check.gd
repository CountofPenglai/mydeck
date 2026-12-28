extends Node
var failures := 0

func _ready() -> void:
	var packed := load("res://scenes/adventure_map_scene.tscn") as PackedScene
	for status in [AdventureSaveSchema.LoadStatus.UNSUPPORTED_SCHEMA, AdventureSaveSchema.LoadStatus.LEGACY_SAVE_DETECTED]:
		var session := AdventureSessionService.new()
		session.save_store = DiagnosticArtifacts.chapter_store("hex_diagnostic_startup_ui", "hex_diagnostic_startup_ui_legacy")
		session.save_store.delete_save()
		var previous_path := session.save_store.save_path if status == AdventureSaveSchema.LoadStatus.UNSUPPORTED_SCHEMA else session.save_store.legacy_save_path
		var backup := session.save_store.backup_path if status == AdventureSaveSchema.LoadStatus.UNSUPPORTED_SCHEMA else session.save_store.legacy_backup_path
		var old_data := JSON.stringify({"version": AdventureSaveSchema.VERSION - 1})
		for path in [previous_path, backup]:
			var old_file := FileAccess.open(path, FileAccess.WRITE)
			old_file.store_string(old_data)
			old_file.close()
		session.current_run = session.save_store.load_run()
		_check(session.save_store.load_status == status and not AdventureRunLifecycle.get_menu_state(session).can_continue, "detect incompatible run and disable continue")
		var scene := packed.instantiate() as AdventureMapScene
		scene.session = session
		add_child(scene)
		await get_tree().process_frame
		_check(session.current_run == null and scene.modal_layer.visible, "incompatible save waits for an explicit choice")
		_check(scene.map_view.room_nodes.is_empty(), "incompatible save cannot silently generate map")
		scene._copy_seed()
		_check(scene._can_start_new_demo(), "map new-adventure entry ignores version mismatch")
		scene._begin_new_run_from_gate()
		_check(session.current_run == null, "map entry opens confirmation without creating progress")
		_check(FileAccess.get_file_as_string(previous_path) == old_data, "map confirmation preserves files until accepted")
		scene._confirm_new_run(99)
		_check(session.current_run != null and scene.run_state != null, "map confirmation starts despite incompatible save")
		_check(scene.map_view.room_nodes.size() == 48, "explicit new run appears immediately")
		var store := session.save_store
		for path in [store.backup_path, store.temp_path, store.legacy_save_path, store.legacy_backup_path]:
			_check(not FileAccess.file_exists(path), "removed old file " + path.get_file())
		var resumed := store.load_run()
		_check(resumed != null and resumed.run_seed == 99 and AdventureRunLifecycle.get_menu_state(session).can_continue, "reload replacement save")
		scene.free()
		session.save_store.delete_save()
		session.free()
	print("HEX_STARTUP: %s" % ("PASS" if failures == 0 else "FAIL"))
	get_tree().quit(0 if failures == 0 else 1)

func _check(value: bool, label: String) -> void:
	if not value:
		failures += 1
		printerr("HEX_STARTUP: " + label)
