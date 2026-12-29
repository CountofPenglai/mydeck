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

const Altar := preload("res://scripts/adventure/adventure_altar_service.gd")


func _ready() -> void:
	_test_corruption()
	_test_purify()
	_test_destroy()
	print("ADVENTURE_ALTAR: %d failures" % failures)
	get_tree().quit(failures)


func _check(value: bool, label: String) -> void:
	if not value:
		failures += 1
		printerr("ADVENTURE_ALTAR: FAIL " + label)


func _session() -> AdventureSessionService:
	var session := AdventureSessionService.new()
	session.current_run = AdventureRunLifecycle.build_run(427, AdventureDefinition.new())
	session.save_store = MemoryStore.new("altar")
	var floor := session.current_run.floor_state
	var found := 0
	for room in floor.rooms:
		if room.room_type != AdventureEnums.RoomType.ALTAR:
			continue
		found += 1
		var view := AdventureMapPresentation.for_room(floor, room, "")
		_check(view.symbol_path.ends_with("altar.svg") and not view.revealed and ResourceLoader.exists(view.symbol_path), "visible dedicated symbol")
		floor.current_room_id = room.room_id
		room.visited = true
		room.content_revealed = true
	_check(found == 1, "unique altar")
	return session


func _test_corruption() -> void:
	var session := _session()
	var run := session.current_run
	var store := session.save_store as MemoryStore
	_check(run.corruption == 5, "neutral start")
	var scene := load("res://scenes/adventure_map_scene.tscn").instantiate() as AdventureMapScene
	scene.session = session
	add_child(scene)
	_check(scene.corruption_label.text == "中腐化 5/10" and scene.detail_body.text.contains("5 → 4"), "map and altar preview")
	for value in range(-1, 12):
		run.corruption = value
		var expected := PartyRunState.CorruptionBand.NEUTRAL
		if value <= 3:
			expected = PartyRunState.CorruptionBand.LOW
		elif value >= 7:
			expected = PartyRunState.CorruptionBand.HIGH
		_check(run.corruption == clampi(value, 0, 10) and run.corruption_band() == expected, "band %d" % value)
	var payload := store._serialize_run(run)
	for bad in [-1, 11, 4.5, null, "5"]:
		payload.corruption = bad
		_check(AdventureSaveSchema.get_payload_status(payload) == AdventureSaveSchema.PayloadStatus.CORRUPT and store._deserialize_run(payload) == null, "reject invalid corruption")
	payload.erase("corruption")
	_check(AdventureSaveSchema.get_payload_status(payload) == AdventureSaveSchema.PayloadStatus.CORRUPT, "missing corruption")
	run.corruption = 0
	var hero := run.party[0]
	var curse := hero.acquire_curse(CurseCatalog.find("blood"))
	var quote := Altar.quote(run, "normal", hero.adventure_character_id, curse.instance_id)
	_check(quote.ok and quote.message.contains("0 → 0") and quote.message.contains("解锁第 0 层") and hero.pending_talent_routes.is_empty(), "preview without unlocking")
	_check(Altar.execute(session, "normal", hero.adventure_character_id, curse.instance_id, "", 0, 1).ok and run.corruption == 0 and hero.blessing_progress == 0 and TalentCatalog.ready(hero, "blessing"), "purify at zero")
	_check(scene.corruption_label.text == "低腐化 0/10" and scene.detail_body.text.contains("0 → 0"), "map refresh at zero")
	# 净化先开祝福，再打出两张业，锁定后一层的诅咒并保留 1 点余量。
	var result := BattleResult.new()
	result.victory = true
	for i in 2:
		hero.acquire_curse(CurseCatalog.find("blood"))
	var remote := hero.duplicate(true) as CharacterState
	for curse_card in remote.curse_instances:
		curse_card.transform_to_report()
	result.hero_states.append(remote)
	_check(AdventureBattlePartyCommit.apply(run, result) and hero.curse_progress == 1, "two plays with bonus point")
	run.corruption = 7
	run.adventure_flags.interfloor_camp = true
	_check(session.enter_next_floor() and run.floor_index == 1 and run.corruption == 7, "corruption crosses chapters")
	_check(scene.corruption_label.text == "高腐化 7/10", "map after chapter transition")
	scene.free()
	var restored := store._deserialize_run(JSON.parse_string(JSON.stringify(store.saved)))
	_check(restored != null and restored.corruption == 7 and restored.corruption_band() == PartyRunState.CorruptionBand.HIGH, "saved high corruption")
	session.current_run = restored
	var member := restored.party[0]
	var id := member.adventure_character_id
	_check(member.pending_talent_routes == PackedStringArray(["blessing", "curse"]) and member.curse_progress == 1, "branch order and balance survive chapter change")
	_check(AdventureTalentService.learn(session, id, 0, "swap", "blessing") and AdventureTalentService.learn(session, id, 1, "bloodlust", "curse"), "two choices after reload")
	_check(member.curse_progress == 1 and member.pending_talent_routes.is_empty(), "both choices leave remainder intact")
	session.free()


func _test_purify() -> void:
	var session := _session()
	var store := session.save_store as MemoryStore
	var run := session.current_run
	var hero := run.party[0]
	var id := hero.adventure_character_id
	var druid: CharacterState
	for member in run.party:
		if member.character_data.character_class == CardEnums.CardClass.DRUID:
			druid = member
	_check(druid != null, "druid fixture")
	if druid == null:
		session.free()
		return
	var payer := druid.adventure_character_id
	var instances := PackedStringArray()
	for i in 6:
		instances.append(hero.acquire_curse(CurseCatalog.find("blood")).instance_id)
	hero.curse_instances.back().transform_to_report()
	var panel := AdventureAltarPanel.new()
	add_child(panel)
	panel.open(session, false)
	_check(panel.get_child_count() == 6, "only five unplayed instances")
	panel._methods(id, instances[0])
	panel.free()
	var hp := hero.current_health
	var max_hp := druid.get_max_health()
	var deck := hero.deck.size()
	var rng := run.random_streams.to_dict()
	_check(not Altar.execute(session, "normal", id, instances[5], "", 0, 1).ok, "report protected")
	store.reject = true
	_check(not Altar.execute(session, "normal", id, instances[0], "", 0, 1).ok and hero.current_health == hp and hero.curse_instances.size() == 6 and hero.pending_talent_routes.is_empty() and run.corruption == 5, "save rollback")
	store.reject = false
	hero.current_health = 3
	_check(not Altar.execute(session, "normal", id, instances[0], "", 0, 1).ok, "lethal cost")
	hero.current_health = hp
	_check(Altar.execute(session, "normal", id, instances[0], "", 0, 1).ok, "first")
	_check(hero.find_curse_instance(instances[0]) == null and hero.find_curse_instance(instances[1]) != null and hero.current_health == hp - 3, "identity")
	_check(not Altar.execute(session, "normal", id, instances[1], "", 0, 1).ok, "stale bill")
	_check(not Altar.execute(session, "destroy", id, "", "", 0, 2).ok, "no destruction after use")
	_check(Altar.execute(session, "normal", id, instances[1], "", 0, 2).ok, "second")
	_check(run.corruption == 3 and run.corruption_band() == PartyRunState.CorruptionBand.LOW, "second enters low band")
	_check(Altar.execute(session, "sacrifice", id, instances[2], payer, 0, 3).ok, "third paid by druid")
	_check(hero.current_health == hp - 9 and druid.get_max_health() == max_hp - 4 and druid.current_health == max_hp - 4 and run.floor_state.danger == 0, "replace entire bill")
	_check(not Altar.execute(session, "sacrifice", id, instances[3], payer, 0, 4).ok and run.random_streams.to_dict() == rng, "shared limit and no rolls")
	_check(Altar.execute(session, "normal", id, instances[3], "", 0, 4).ok, "fourth")
	_check(hero.current_health == hp - 21 and hero.blessing_progress == 0 and hero.pending_talent_routes == PackedStringArray(["blessing", "blessing", "blessing"]) and run.corruption == 1, "escalating health only")
	_check(hero.deck.size() == deck and run.floor_state.danger == 0 and run.floor_state.curse_countdowns.is_empty(), "no junk or danger")
	druid.learned_talents = PackedStringArray(["kick", "inspiration", "regrowth", Altar.RITUAL])
	_check(Altar.execute(session, "backlash", id, instances[4], payer, 0, 5).ok, "ritual")
	var restored := store._deserialize_run(store.saved)
	_check(restored.corruption == 0 and restored.random_streams.to_dict() == rng, "ritual lowers corruption without a roll")
	_check(Altar.next_number(restored.floor_state.get_current_room()) == 6 and Altar.alternatives_left(restored, restored.floor_state.get_current_room()) == 0, "saved uses")
	_check(druid.next_battle_ap_penalty == 1 and druid.ritual_choices == 1 and hero.blessing_progress == 1 and druid.pending_talent_routes.is_empty(), "ritual benefits")
	var scenario := load("res://resources/battle/sample_battle_scenario.tres").duplicate(true) as BattleScenario
	scenario.players.assign([druid])
	var c := BattleController.new()
	c.setup(scenario)
	_check(c.player_units[0].get_max_ap(c.config) == druid.get_max_ap(c.config) - 1, "full battle penalty")
	_check(AdventureBattlePartyCommit.apply(run, BattleResult.from_controller(c, true)) and druid.next_battle_ap_penalty == 0, "penalty cleared")
	session.free()


func _test_destroy() -> void:
	var session := _session()
	var run := session.current_run
	var hero := run.party[1]
	var id := hero.adventure_character_id
	var saved := run.random_streams.to_dict()
	var rng := RunRandomStreams.from_dict(saved).get_stream(&"map_events")
	var expected := [AdventureCursePool.draw(1, rng), AdventureCursePool.draw(1, rng)]
	var store := session.save_store as MemoryStore
	store.reject = true
	_check(not Altar.execute(session, "destroy", id, "", "", 0, 1).ok and run.random_streams.to_dict() == saved, "failed destruction atomic")
	store.reject = false
	_check(Altar.execute(session, "destroy", id, "", "", 0, 1).ok and hero.curse_instances.size() == 2, "destruction")
	_check(run.corruption == 5 and run.floor_state.danger == 0 and hero.curse_progress == 0 and hero.blessing_progress == 0, "no immediate progress")
	for i in 2:
		_check(hero.curse_instances[i].get_curse_id() == expected[i], "independent roll")
	session.current_run = store._deserialize_run(store.saved)
	_check(not Altar.execute(session, "destroy", id, "", "", 0, 1).ok and not Altar.execute(session, "normal", id, hero.curse_instances[0].instance_id, "", 0, 1).ok, "destroy persists")
	session.free()
