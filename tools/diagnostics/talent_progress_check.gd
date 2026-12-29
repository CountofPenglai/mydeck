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
	_check(TalentCatalog.DETAILS.size() == 40, "40 talents")
	var all := {}
	for rows in TalentCatalog.TREES.values():
		var seen := {}
		for row in rows:
			_check(row.size() == 3, "exactly three options per tier")
			for key in row:
				seen[key] = true
				all[key] = true
				_check(TalentCatalog.DETAILS.has(key) and TalentCatalog.available(key), key)
		_check(seen.size() == 18, "18 per class")
	_check(all.size() == 40, "all reachable")
	_progress()
	_opening()
	_combat()
	print("TALENT_PROGRESS: %d failures" % failures)
	get_tree().quit(failures)


func _check(ok: bool, text: String) -> void:
	if not ok:
		failures += 1
		printerr("TALENT_PROGRESS: FAIL " + text)


func _progress() -> void:
	var s := AdventureSessionService.new()
	var store := MemoryStore.new("talent_progress")
	s.save_store = store
	s.current_run = AdventureRunLifecycle.build_run(1834, AdventureDefinition.new())
	var hero := s.current_run.party[0]
	var id := hero.adventure_character_id
	var rows := TalentCatalog.tree(hero)
	_check(TalentCatalog.COSTS == [1, 1, 2, 2, 3, 3], "costs")
	_check(not AdventureTalentService.learn(s, id, 0, "kick", "curse"), "no free layer")
	hero.gain_talent_progress("curse")
	hero.gain_talent_progress("blessing")
	_check(hero.pending_talent_routes == PackedStringArray(["curse", "blessing"]) and hero.learned_talents.is_empty(), "unlock in earned order")
	_check(hero.curse_progress == 0 and hero.blessing_progress == 0, "paid on unlock")
	_check(TalentCatalog.routes(hero, 0, "kick") == PackedStringArray(["curse"]) and TalentCatalog.unlocked(hero, 1, "protection"), "locked branches")
	_check(not AdventureTalentService.learn(s, id, 0, "swap", "blessing"), "opposite side locked")
	_check(not AdventureTalentService.learn(s, id, 0, "kick", "blessing"), "common cannot switch route")
	_check(not AdventureTalentService.learn(s, id, 1, "protection", "blessing"), "no skipping")
	hero.gain_talent_progress("blessing")
	hero.gain_talent_progress("curse")
	_check(TalentCatalog.unlocked_count(hero) == 2, "no combining partial progress")
	hero.gain_talent_progress("curse", 4)
	_check(hero.curse_progress == 1 and hero.blessing_progress == 1 and TalentCatalog.unlocked_count(hero) == 4, "two paid layers and remainder")
	hero.gain_talent_progress("blessing", 2)
	var expected := PackedStringArray(["curse", "blessing", "curse", "curse", "blessing"])
	_check(hero.pending_talent_routes == expected and hero.blessing_progress == 0, "opposite progress retained")
	var pending := JSON.parse_string(JSON.stringify(store._serialize_run(s.current_run))) as Dictionary
	s.current_run = store._deserialize_run(pending)
	hero = s.current_run.party[0]
	_check(hero.pending_talent_routes == expected and hero.curse_progress == 1, "reload before learning")
	for invalid in [[], ["curse", "common"], ["curse", "curse", "curse", "curse", "curse", "blessing", "curse"]]:
		var broken := pending.duplicate(true)
		broken.party[0].pending_talent_routes = invalid
		_check(AdventureSaveSchema.get_payload_status(broken) == AdventureSaveSchema.PayloadStatus.CORRUPT, "invalid branch or unspent threshold")
	s.pending_battle_scenario = BattleScenario.new()
	_check(not AdventureTalentService.learn(s, id, 0, "taunt", "curse"), "battle blocked")
	s.pending_battle_scenario = null
	s.current_run.adventure_flags["pending_reward"] = {"settled": false, "cards": [], "max_cards": 0}
	_check(not AdventureTalentService.learn(s, id, 0, "taunt", "curse"), "pending reward blocked")
	s.current_run.adventure_flags.erase("pending_reward")
	store.reject = true
	_check(not AdventureTalentService.learn(s, id, 0, "taunt", "curse") and hero.pending_talent_routes == expected and hero.learned_talents.is_empty(), "rollback")
	store.reject = false
	_check(AdventureTalentService.learn(s, id, 0, rows[0][1], "curse"), "common")
	_check(hero.curse_progress == 1 and TalentCatalog.ready(hero, "blessing"), "no second payment")
	_check(not AdventureTalentService.learn(s, id, 0, "taunt", "curse"), "stale")
	_check(AdventureTalentService.learn(s, id, 1, rows[1][2], "blessing"), "advance again")
	_check(AdventureTalentService.learn(s, id, 2, rows[2][1], "curse"), "third queued choice")
	var cards := AdventureTalentService.eligible_cards(hero).keys()
	var opts := {"source": cards[0], "targets": [cards[1], cards[1]]}
	_check(not AdventureTalentService.learn(s, id, 3, "forbidden_copy", "curse", opts) and hero.deck[1].stack_id == cards[1], "duplicate target")
	opts.targets[1] = cards[2]
	_check(AdventureTalentService.learn(s, id, 3, "forbidden_copy", "curse", opts), "copy two")
	_check(hero.deck[0].stack_id == cards[0] and hero.deck[1].stack_id not in cards and hero.deck[2].stack_id != hero.deck[1].stack_id, "instance IDs")
	var loaded := store._deserialize_run(JSON.parse_string(JSON.stringify(store.saved)))
	_check(loaded != null and loaded.party[0].learned_talents.size() == 4 and TalentCatalog.ready(loaded.party[0], "blessing"), "roundtrip")
	hero.gain_talent_progress("curse", 2)
	_check(AdventureTalentService.learn(s, id, 4, rows[4][2], "blessing") and AdventureTalentService.learn(s, id, 5, rows[5][0], "curse"), "final layers")
	hero.gain_talent_progress("curse", 3)
	_check(hero.pending_talent_routes.is_empty() and TalentCatalog.unlocked_count(hero) == 6, "no seventh tier")
	s.free()


func _opening() -> void:
	var s := AdventureSessionService.new()
	s.save_store = MemoryStore.new("divine")
	s.current_run = AdventureRunLifecycle.build_run(1834, AdventureDefinition.new())
	var hero := s.current_run.party[1]
	var copies := hero.deck.filter(func(stack): return stack.card_data.card_id == hero.deck[0].card_data.card_id)
	var ids := {}
	for stack in copies:
		ids[stack.stack_id] = true
	_check(copies.size() == 4 and ids.size() == 4, "four distinct initial attacks")
	hero.learned_talents = PackedStringArray(["swap", "protection", TalentCatalog.tree(hero)[2][1]])
	hero.gain_talent_progress("blessing", 2)
	var id := hero.deck[0].stack_id
	_check(AdventureTalentService.learn(s, hero.adventure_character_id, 3, "revelation", "blessing", {"source": id}), "bind")
	hero.remove_permanent_card(hero.deck[1])
	hero.deck.reverse()
	var loaded := s.save_store._deserialize_run(JSON.parse_string(JSON.stringify(s.save_store._serialize_run(s.current_run))))
	_check(loaded != null, "reload reordered deck")
	if loaded == null:
		s.free()
		return
	hero = loaded.party[1]
	_check(hero.deck.back().stack_id == id and hero.card_adventure_modifiers.has(id), "same card bound after removing a copy")
	var c := EnemyReworkFixture.create([&"phalanx"])
	var u := BattleUnitState.new()
	u.setup_player(99, hero, 18.0)
	u.battle_controller = c
	u.prepare_battle_deck(c.rng)
	BattleTalentRules.collect(u, ["revelation", "protection"])
	c.resolution_runner.resolve_effect_queue()
	_check(u.hand.size() == 1 and u.get_card_runtime_state(u.hand[0]).adventure_stack_id == id, "bound instance")
	if not u.hand.is_empty():
		var first := u.hand[0]
		BattleTalentRules.collect(u, ["revelation"])
		c.resolution_runner.resolve_effect_queue()
		u.draw_opening_hand(c.config, c.rng)
		_check(u.hand.size() == u.get_starting_hand_size(c.config) + 1, "no duplicate, normal draw")
		var cost := u.get_card_ap_cost(first)
		u.notify_card_ap_cost_paid(first)
		_check(cost == maxi(0, u.get_card_ap_cost(first) - 1) and not u.get_card_runtime_state(first).has("revelation"), "spent once")
	hero.remove_permanent_card(hero.deck.back())
	_check(not hero.card_adventure_modifiers.has(id) and hero.learned_talents.has("revelation"), "no rebind")
	s.free()


func _combat() -> void:
	var c := EnemyReworkFixture.create([&"phalanx"])
	var u := c.player_units[0]
	c.current_unit = u
	u.character_state.learned_talents = PackedStringArray(["bloodlust", "swap_training"])
	u.start_turn(c.config)
	var ap := u.current_ap
	var hp := u.get_current_health()
	BattleTalentRules.collect(u, ["bloodlust"])
	u.notify_equipment_switched({})
	u.notify_equipment_switched({})
	c.resolution_runner.resolve_effect_queue()
	_check(u.current_ap == ap + 2 and u.get_current_health() == hp - 2 and u.preview_draw_phase_count(c.config) == 3, "bloodlust and swap once")
	u.start_turn(c.config)
	_check(u.preview_draw_phase_count(c.config) == 2, "draw phase reset")
	u.character_state.learned_talents = PackedStringArray(["initiative", "ambidextrous"])
	u.ranger_state.melee_struck_this_turn = true
	u.ranger_state.ranged_struck_this_turn = true
	BattleTalentRules.after_strike(u)
	BattleTalentRules.after_strike(u)
	c.resolution_runner.resolve_effect_queue()
	_check(u.current_ap == ap + 1, "mixed strike once")
	u.character_state.learned_talents = PackedStringArray(["inspiration", "regrowth"])
	u.prepare_battle_deck(c.rng)
	var before := u.hand.size()
	u.add_card_to_mana_zone(CardData.new())
	u.add_card_to_mana_zone(CardData.new())
	c.resolution_runner.resolve_effect_queue()
	_check(u.hand.size() == before + 1, "first mana entry only")
