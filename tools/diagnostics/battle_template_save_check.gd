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
		var legacy := payload.duplicate(true)
		legacy.erase("battlefield_layout")
		legacy.battlefield_generation_version = 1
		check(AdventureBattleScenarioBuilder.build(run, legacy).map_data.layout_rows.is_empty(), "version one keeps rectangle")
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
