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
	_reward(false)
	_reward(true)
	_devotion()
	_reports()
	print("BOSS_CURSE_REWARD: %d failures" % failures)
	get_tree().quit(failures)


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("BOSS_CURSE_REWARD: FAIL " + message)


func _reward(boss: bool) -> void:
	var session := AdventureSessionService.new()
	var store := MemoryStore.new("boss_reward_diagnostic")
	session.save_store = store
	var run := AdventureRunLifecycle.build_run(8111, AdventureDefinition.new())
	session.current_run = run
	var floor := run.floor_state
	AdventureDangerService.advance(floor, run.random_streams.get_stream(&"enemies"), 12)
	var expected := Array(floor.danger_curses)
	var type := AdventureEnums.RoomType.BOSS_BATTLE if boss else AdventureEnums.RoomType.NORMAL_BATTLE
	var room: AdventureRoomState
	for entry in floor.rooms:
		if entry.room_type == type:
			room = entry
			break
	room.content_revealed = true
	room.visited = true
	floor.current_room_id = room.room_id
	var tier := AdventureEnums.EncounterTier.BOSS if boss else AdventureEnums.EncounterTier.WEAK
	_check(session._prepare_battle_transaction(room, tier, {}), "prepare battle")
	var payload := run.pending_transaction.payload
	if boss:
		expected.append(payload.danger_snapshot.curse_id)
	var id := str(expected[0])
	_check(payload.danger_snapshot.danger_curses.size() == 3, "all crossed thresholds apply")
	_check(not boss or payload.danger_snapshot.empowered_slot == 0, "boss also carries floor curses")
	var result := BattleResult.new()
	result.battle_id = payload.battle_id
	result.battle_rng_after = payload.battle_rng_start
	result.victory = true
	store.reject = true
	_check(not session.resolve_pending_battle_result(result) and floor.offered_curse_count == 0, "failed victory preserves drops")
	store.reject = false
	_check(not id.is_empty() and session.resolve_pending_battle_result(result), "frozen victory")
	_check(session.get_pending_reward().get("curse_choices", {}).keys() == expected and floor.offered_curse_count == 3, "all new curses plus native")
	_check(session.resolve_pending_battle_result(result) and session.get_pending_reward().curse_choices.size() == expected.size(), "victory is idempotent")
	if not session.has_pending_reward():
		session.free()
		return
	var invalid := store.saved.duplicate(true)
	invalid.adventure_flags.pending_reward.curse_choices["absent"] = ""
	_check(AdventureSaveSchema.get_payload_status(invalid) == AdventureSaveSchema.PayloadStatus.CORRUPT, "invalid persisted reward")
	var pending := store.saved.duplicate(true)
	session.current_run = store._deserialize_run(pending)
	var hero := session.current_run.party[1]
	var who := hero.adventure_character_id
	var before := hero.curse_instances.size()
	var rng := session.current_run.random_streams.to_dict()
	_check(not session.claim_reward_curse("stale", id, who), "old reward")
	_check(not session.claim_reward_curse(result.battle_id, id, "absent"), "invalid recipient")
	store.reject = true
	_check(not session.claim_reward_curse(result.battle_id, id, who) and hero.curse_instances.size() == before, "rollback")
	_check(not session.settle_pending_reward() and session.has_pending_reward(), "rollback skip")
	store.reject = false
	var screen := AdventureRewardScreen.new()
	add_child(screen)
	screen.open(session)
	var count := screen._cards_left()
	screen._show_special(id)
	screen.receiver_buttons[who].pressed.emit()
	_check(hero.curse_instances.size() == before + 1 and hero.curse_instances.back().get_curse_id() == id, "UI receipt")
	_check(screen._cards_left() == count and hero.curse_progress == 0 and session.current_run.floor_state.danger == 12, "no incidental costs")
	_check(session.current_run.random_streams.to_dict() == rng, "no reroll")
	screen._show_special(expected[1])
	screen._decline_curse(result.battle_id, expected[1])
	_check(not session.claim_reward_curse(result.battle_id, expected[1], who), "declined card cannot be taken")
	var other := session.current_run.party[0]
	_check(session.claim_reward_curse(result.battle_id, expected[2], other.adventure_character_id) and other.curse_instances.size() == 1, "split drops between heroes")
	screen.free()
	session.current_run = store._deserialize_run(store.saved)
	_check(not session.decline_reward_curse(result.battle_id, expected[1]), "decline persisted")
	_check(not session.claim_reward_curse(result.battle_id, id, who), "duplicate after restore")
	_check(session.settle_pending_reward() and not session.has_pending_reward(), "finish")
	if not boss:
		var next_floor := session.current_run.floor_state
		var second: AdventureRoomState = next_floor.rooms.filter(func(r): return r.room_type == type and not r.visited)[0]
		next_floor.current_room_id = second.room_id
		second.visited = true
		second.content_revealed = true
		_check(session._activate_current_room(second), "second fight")
		var second_payload := session.current_run.pending_transaction.payload
		_check(second_payload.danger_snapshot.danger_curses == expected, "buffs repeat")
		result.battle_id = second_payload.battle_id
		result.battle_rng_after = second_payload.battle_rng_start
		_check(session.resolve_pending_battle_result(result) and not session.get_pending_reward().has("curse_choices"), "drops do not repeat")
	session.current_run = store._deserialize_run(pending)
	_check(session.settle_pending_reward() and session.current_run.party[1].curse_instances.size() == before, "decline")
	session.free()


func _devotion() -> void:
	var run := AdventureRunLifecycle.build_run(336, AdventureDefinition.new())
	var hero := run.party[0]
	for i in 2:
		hero.acquire_curse(CurseCatalog.find("devotion"))
	var scenario := load("res://resources/battle/sample_battle_scenario.tres").duplicate(true) as BattleScenario
	scenario.players.assign([hero])
	var c := BattleController.new()
	c.setup(scenario)
	var u := c.player_units[0]
	c.current_unit = u
	c.phase = BattleController.Phase.BATTLE
	c.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	u.is_deployed = true
	u.current_ap = 4
	u.set_hex_cell(Vector2i(2, 4), c.map_data)
	u.prepare_battle_deck(c.rng)
	var cards := u.draw_pile.filter(func(card): return card.bound_curse_instance != null)
	_check(cards.size() == 2, "two devotion cards")
	if cards.size() != 2:
		return
	var first := cards[0] as CardData
	var second := cards[1] as CardData
	for card in cards:
		u.draw_pile.erase(card)
		u.hand.append(card)
	var scene := BattleScene.new()
	# 裸场景没有 _ready，手动挂载选择界面以随父节点释放。
	scene._create_manifest_popup()
	scene.controller = c
	for key in BattleMiracleRules.IDS:
		var direct := scene._is_direct_card_target(first, CardEnums.CardPlayMode.NORMAL, {"card_choice": key})
		_check(direct == (key in ["martyrdom", "alms"]), "UI target mode " + key)
	scene.free()
	var hp := u.get_current_health()
	_check(first.get_card_choice_options({"user":u}).size() == 4, "four miracles")
	_check(not c.play_card(u, first, [], {"card_choice": "unknown"}), "bad choice")
	RangerRootedStatus.apply(c, u)
	var cell := Vector2i(3, 4)
	_check(not c.play_card(u, first, [cell], {"card_choice":"ascension"}), "rooted wings")
	u.remove_status("ranger_rooted")
	_check(c.play_card(u, first, [], {"card_choice":"martyrdom"}), "shield")
	_check(c.play_card(u, second, [cell], {"card_choice":"judgment"}), "sword")
	_check(u.get_current_health() == hp and u.current_ap == 4 and u.curse_zone.size() == 2, "free and no premature report")
	_check(AdventureBattlePartyCommit.apply(run, BattleResult.from_controller(c, true)), "commit")
	var store := MemoryStore.new("devotion_roundtrip")
	var restored := store._deserialize_run(store._serialize_run(run))
	var badges := []
	for curse in restored.party[0].curse_instances:
		badges.append(curse.persistent_data.get("miracle"))
	_check(badges.has("judgment") and badges.has("martyrdom") and hero.get_max_health() == hp - 12, "independent saved badges")
	var session := AdventureSessionService.new()
	session.save_store = store
	session.current_run = restored
	restored.adventure_flags.interfloor_camp = true
	_check(session.enter_next_floor() and restored.party[0].get_max_health() == hp - 12 and restored.party[0].get_active_curses().size() == 2, "badges persist across chapters")
	session.free()


func _reports() -> void:
	var c := EnemyReworkFixture.create([&"phalanx"])
	var u := c.player_units[0]
	var t := c.enemy_units[0]
	c.current_unit = u
	u.current_ap = 1
	var ap := u.get_max_ap(c.config)
	var distance := u.get_move_distance(c.config)
	var reduction := u.get_damage_reduction()
	for badge in ["alms", "ascension", "martyrdom", "judgment", "", ""]:
		var curse := u.character_state.acquire_curse(CurseCatalog.find("gluttony" if badge == "" else "devotion"))
		curse.transform_to_report()
		curse.report_active = true
		curse.persistent_data["miracle"] = badge
		u.add_curse_to_zone(curse)
	_check(u.get_max_ap(c.config) == ap + 1 and u.get_move_distance(c.config) == distance + 1, "wing movement")
	_check(u.get_damage_reduction() == reduction + 2, "shield passive")
	_check(BattleReportRules.claim_judgment(c, u, true) == 1 and BattleReportRules.claim_judgment(c, u, true) == 0, "sword first hit")
	u.set_current_health(5)
	c.push_action_frame(BattleActionFrame.create(u.notify_zone_turn_start))
	_check(u.get_current_health() == 9, "cup at start")
	c.push_action_frame(BattleActionFrame.create(u.notify_zone_turn_end))
	_check(u.get_current_health() == 5, "two gluttony costs")
	t.set_current_health(1)
	c.push_action_frame(BattleActionFrame.create(func(): c.perform_strike(u, t)))
	_check(t.is_death_confirmed() and u.current_ap == 3 and u.get_current_health() == mini(u.get_max_health(), 17), "two gluttony kill rewards")
