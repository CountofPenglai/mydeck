extends Node
var failures := 0
class FailedSaveSession extends AdventureSessionService:
	func _save_only() -> bool:
		return false
func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + label)
func _ready() -> void:
	var exists := ResourceLoader.exists("res://scripts/battle/battle_layout_snapshot.gd")
	check(exists, "layout snapshot codec exists")
	if exists:
		var codec: Script = load("res://scripts/battle/battle_layout_snapshot.gd")
		var template := BattleMapTemplateService.get_template(&"reef_pass")
		var map := BattleMapTemplateService.build(template, 73, true)
		var enemies: Array[EnemyState] = [ChapterOneEnemyCatalog.create_enemy(&"bandit_bow", 5)]
		var spawns := BattleMapTemplateService.plan_spawns(map, enemies, 4)
		var snapshot: Dictionary = codec.call("encode", map, template.template_id, 1, spawns.cells)
		var parsed: Dictionary = JSON.parse_string(JSON.stringify(snapshot))
		check(codec.call("validate", parsed).is_empty(), "JSON integer coordinates are accepted")
		var restored: BattleMapData = codec.call("decode", parsed)
		check(restored != null and restored.layout_rows == map.layout_rows, "layout roundtrip")
		check(JSON.stringify(codec.call("encode", restored, template.template_id, 1, spawns.cells)) == JSON.stringify(snapshot), "all initial placements roundtrip")
		var corrupt := parsed.duplicate(true)
		corrupt.player_cells[0][0] += 0.5
		check(codec.call("decode", corrupt) == null, "fractional coordinate rejected")
		corrupt = parsed.duplicate(true)
		corrupt.version = 99
		check(codec.call("decode", corrupt) == null, "unknown snapshot rejected")
		corrupt = parsed.duplicate(true)
		corrupt.template_id = "removed_template"
		corrupt.theme_id = "removed_theme"
		check(codec.call("decode", corrupt) != null, "materialized layout survives catalog removal")
		var run := AdventureRunLifecycle.build_run(90210, AdventureDefinition.new())
		var room := AdventureRoomState.new()
		room.room_id = "template_test"
		room.room_type = AdventureEnums.RoomType.NORMAL_BATTLE
		var payload := AdventureBattleSetupService.create_payload(run, room, AdventureEnums.EncounterTier.STRONG)
		check(payload.get("battlefield_generation_version") == 2, "new battle locks template snapshot")
		var first := AdventureBattleScenarioBuilder.build(run, payload)
		var second := AdventureBattleScenarioBuilder.build(run, JSON.parse_string(JSON.stringify(payload)))
		check(first != null and second != null and first.map_data.layout_rows == second.map_data.layout_rows, "saved battle restores same map")
		check(not first.generate_battlefield_features, "materialized features are loaded once")
		_test_roster_recovery(run, payload)
		var legacy := payload.duplicate(true)
		legacy.erase("battlefield_layout")
		legacy.battlefield_generation_version = 1
		check(AdventureBattleScenarioBuilder.build(run, legacy) == null, "adventure rejects obsolete battlefield without a snapshot")
		var bad := payload.duplicate(true)
		bad.battlefield_layout.version = 99
		check(AdventureBattleScenarioBuilder.build(run, bad) == null, "invalid saved battle never rerolls")
		var session := FailedSaveSession.new()
		session.current_run = run
		run.adventure_flags.tactical_rehearsal = true
		var flags := run.adventure_flags.duplicate(true)
		var pending := run.pending_transaction
		check(not bool(session.call("_prepare_battle_transaction", room, AdventureEnums.EncounterTier.STRONG)), "failed save prevents battle start")
		check(run.adventure_flags == flags and run.pending_transaction == pending and session.pending_battle_scenario == null, "failed start restores flags and transaction")
		session.free()
	print("BATTLE_TEMPLATE_SAVE_CHECK: %s" % ("PASS" if failures == 0 else "FAIL"))
	get_tree().quit(0 if failures == 0 else 1)

func _test_roster_recovery(run: PartyRunState, payload: Dictionary) -> void:
	var pending := run.pending_transaction
	# 本用例不应改写调用方用于模拟保存失败的原事务。
	run.pending_transaction = PendingAdventureTransaction.new()
	run.begin_transaction(AdventureEnums.TransactionType.BATTLE, "template_save_check", payload)
	var store := AdventureSaveStore.new("battle_template_save_check")
	var valid := store._serialize_run(run)
	check(AdventureSaveSchema.get_payload_status(valid) == AdventureSaveSchema.PayloadStatus.CURRENT, "template save fixture is current")
	for field in ["enemy_cells", "player_cells"]:
		var corrupt := valid.duplicate(true)
		if field == "enemy_cells":
			corrupt.pending.payload.battlefield_layout.enemy_cells.pop_back()
			check(AdventureSaveSchema.get_payload_status(corrupt) == AdventureSaveSchema.PayloadStatus.CORRUPT, "missing enemy placement rejects primary before restore")
		else:
			corrupt.pending.payload.battlefield_layout.player_cells.resize(1)
		for entry in [{"path": store.save_path, "data": corrupt}, {"path": store.backup_path, "data": valid}]:
			var file := FileAccess.open(entry.path, FileAccess.WRITE)
			file.store_string(JSON.stringify(entry.data))
			file.close()
		var restored := store.load_run()
		check(restored != null and store.load_status == AdventureSaveSchema.LoadStatus.RESTORED_BACKUP, "%s mismatch restores valid backup" % field)
		check(restored != null and AdventureBattleScenarioBuilder.build(restored, restored.pending_transaction.payload) != null, "recovered template battle can resume")
	for path in store.get_slot_paths():
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	run.pending_transaction = pending
