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

func _check(ok: bool, text: String) -> void:
	if not ok:
		failures += 1
		printerr("TALENT_RITUAL: FAIL " + text)


func _ready() -> void:
	var s := AdventureSessionService.new()
	var store := MemoryStore.new("ritual_check")
	s.save_store = store
	s.current_run = AdventureRunLifecycle.build_run(361, AdventureDefinition.new())
	var run := s.current_run
	var u: CharacterState
	for hero in run.party:
		if hero.character_data.character_class == CardEnums.CardClass.DRUID:
			u = hero
	var id := u.adventure_character_id
	var size := u.deck.size()
	var removed := u.deck[0].stack_id
	u.learned_talents = PackedStringArray(["kick", "inspiration", "regrowth"])
	u.gain_talent_progress("curse", 2)
	u.gain_talent_progress("blessing", 2)
	_check(AdventureTalentService.learn(s, id, 3, "cycle_ritual", "curse"), "unlock")
	_check(u.ritual_choices == 1 and u.curse_progress == 0 and u.blessing_progress == 2 and u.pending_talent_routes.is_empty(), "keep next layer progress")
	var old := run.random_streams.to_dict()
	store.reject = true
	_check(not AdventureRitualService.resolve(s, id, 1, removed), "failed save")
	_check(run.random_streams.to_dict() == old and u.ritual_choices == 1 and u.deck.size() == size, "revert removal and randomness")
	store.reject = false
	_check(AdventureRitualService.resolve(s, id, 1, removed), "commit")
	_check(run.random_streams.to_dict() != old and u.ritual_choices == 0 and u.deck.size() == size - 1, "single removal")
	_check(not AdventureRitualService.resolve(s, id, 1, removed), "no replay")
	var reward := s.get_pending_event_reward()
	var seen := {}
	for candidate in reward.get("cards", []):
		var card := CardRegistry.get_card(candidate.card_id)
		_check(card.card_class == CardEnums.CardClass.DRUID and card.can_appear_in_rewards(), "druid only")
		seen[card.card_id] = true
	_check(seen.size() == 3, "unique candidates")
	if seen.size() == 3:
		s.current_run = store._deserialize_run(JSON.parse_string(JSON.stringify(store.saved)))
		u = s._get_hero(id)
		_check(s.get_pending_event_reward().removed.id == removed and s.current_run.random_streams.to_dict() == run.random_streams.to_dict(), "reload frozen")
		_check(not s.settle_pending_event_reward().ok, "cannot skip after removal")
		var pick := str(reward.cards[1].id)
		_check(not s.claim_pending_event_reward("card", run.party[0].adventure_character_id, pick).ok, "recipient locked")
		store.reject = true
		_check(not s.claim_pending_event_reward("card", id, pick).ok and s.has_pending_event_reward(), "rollback claim")
		store.reject = false
		_check(s.claim_pending_event_reward("card", id, pick).ok, "claim")
		_check(not s.has_pending_event_reward() and u.deck.size() == size and u.deck.back().card_data.card_id == reward.cards[1].card_id, "chosen once")
		_check(not s.claim_pending_event_reward("card", id, pick).ok, "no double claim")
		u.ritual_choices = 1
		_check(AdventureRitualService.resolve(s, id, 1, "", true) and u.deck.size() == size and u.ritual_choices == 0, "decline before removal")
	s.free()
	print("TALENT_RITUAL: %d failures" % failures)
	get_tree().quit(failures)
