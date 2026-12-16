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
	_check(not Altar.execute(session, "normal", id, instances[0], "", 0, 1).ok and hero.current_health == hp and hero.curse_instances.size() == 6, "save rollback")
	store.reject = false
	hero.current_health = 3
	_check(not Altar.execute(session, "normal", id, instances[0], "", 0, 1).ok, "lethal cost")
	hero.current_health = hp
	_check(Altar.execute(session, "normal", id, instances[0], "", 0, 1).ok, "first")
	_check(hero.find_curse_instance(instances[0]) == null and hero.find_curse_instance(instances[1]) != null and hero.current_health == hp - 3, "identity")
	_check(not Altar.execute(session, "normal", id, instances[1], "", 0, 1).ok, "stale bill")
	_check(not Altar.execute(session, "destroy", id, "", "", 0, 2).ok, "no destruction after use")
	_check(Altar.execute(session, "normal", id, instances[1], "", 0, 2).ok, "second")
	_check(Altar.execute(session, "sacrifice", id, instances[2], payer, 0, 3).ok, "third paid by druid")
	_check(hero.current_health == hp - 9 and druid.get_max_health() == max_hp - 4 and druid.current_health == max_hp - 4 and run.floor_state.danger == 0, "replace entire bill")
	_check(not Altar.execute(session, "sacrifice", id, instances[3], payer, 0, 4).ok and run.random_streams.to_dict() == rng, "shared limit and no rolls")
	_check(Altar.execute(session, "normal", id, instances[3], "", 0, 4).ok, "fourth")
	_check(hero.current_health == hp - 21 and hero.blessing_progress == 4 and hero.deck.size() == deck + 3 and run.floor_state.danger == 3, "escalating costs")
	var junk := hero.deck.back().card_data as CardData
	_check(junk.card_id == CardIds.ALTAR_JUNK and not junk.is_curse_card() and not junk.can_play({}) and not junk.can_appear_in_rewards(), "junk rules")
	druid.learned_talents = PackedStringArray(["inspiration", "regrowth", Altar.RITUAL])
	_check(Altar.execute(session, "backlash", id, instances[4], payer, 0, 5).ok, "ritual")
	var restored := store._deserialize_run(store.saved)
	_check(Altar.next_number(restored.floor_state.get_current_room()) == 6 and Altar.alternatives_left(restored, restored.floor_state.get_current_room()) == 0, "saved uses")
	_check(druid.next_battle_ap_penalty == 1 and druid.ritual_choices == 1 and hero.blessing_progress == 5, "ritual benefits")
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
	_check(run.floor_state.danger == 0 and hero.curse_progress == 0 and hero.blessing_progress == 0, "no immediate progress")
	for i in 2:
		_check(hero.curse_instances[i].get_curse_id() == expected[i], "independent roll")
	session.current_run = store._deserialize_run(store.saved)
	_check(not Altar.execute(session, "destroy", id, "", "", 0, 1).ok and not Altar.execute(session, "normal", id, hero.curse_instances[0].instance_id, "", 0, 1).ok, "destroy persists")
	session.free()
