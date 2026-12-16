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
	for key in ["the_fall", "creation_ascetic"]:
		_check(_trade(key, true) == _trade(key, false), "same seed across scout and entry")
	_single_and_order()
	_remains()
	print("ADVENTURE_EVENT_CURSES: %d failures" % failures)
	get_tree().quit(failures)


func _check(ok: bool, text: String) -> void:
	if not ok:
		failures += 1
		printerr("ADVENTURE_EVENT_CURSES: FAIL " + text)


func _trade(key: String, scout: bool) -> Array:
	var session := AdventureSessionService.new()
	var store := MemoryStore.new("event_curses")
	session.save_store = store
	var run := AdventureRunLifecycle.build_run(98932, AdventureDefinition.new())
	session.current_run = run
	var floor := run.floor_state
	var rooms := floor.rooms.filter(func(room): return room.content_id == key)
	var target := rooms[0] as AdventureRoomState
	var option := str(AdventureEventCurses.OFFERS[key].option)
	var frozen: Array = target.runtime_data.event_curses[option].duplicate()
	var origin := floor.get_adjacent_rooms(target.room_id).filter(func(r): return not r.runtime_data.has("encounter_pending"))[0] as AdventureRoomState
	origin.visited = true
	origin.content_revealed = true
	origin.completed = true
	floor.current_room_id = origin.room_id
	var cursor := run.random_streams.get_stream(&"map_events").state
	if scout:
		_check(AdventureRevealService.reveal(floor, [target.room_id, rooms[1].room_id], 50), "scout")
		_check(session.get_current_event_options(target)[0].preview.contains(CurseCatalog.find(frozen[1]).report_description), "second effect in scout preview")
	var move := session.request_move(target.room_id)
	_check(move.ok, "enter " + key + str(move.get("message", "")))
	if not move.ok:
		session.free()
		return []
	_check(session.resolve_current_event("leave").ok, "decline")
	_check(session.request_move(origin.room_id).ok and session.request_move(target.room_id).ok, "revisit")
	run = store._deserialize_run(JSON.parse_string(JSON.stringify(store.saved)))
	session.current_run = run
	target = run.floor_state.get_current_room()
	var before := session.get_current_event_options()
	var preview := str(before[0].preview)
	_check(target.scouted == scout and target.content_revealed, "separate stored scout flag")
	for id in frozen:
		var definition := CurseCatalog.find(id)
		_check(preview.contains(definition.display_name + "之业") == scout and preview.contains(definition.report_description) == scout, "no leaks")
	_check(session.get_current_event_options() == before, "read-only display")
	var hero := run.party[0]
	var request := {"hero_id":hero.adventure_character_id}
	if key == "creation_ascetic":
		request.stack_ids = [hero.deck[0].stack_id, hero.deck[1].stack_id]
	store.reject = true
	_check(not session.resolve_current_event(option, request).ok and hero.curse_instances.is_empty(), "rejected save")
	store.reject = false
	var result := session.resolve_current_event(option, request)
	_check(result.ok and hero.curse_instances.size() == 2, "two curse transaction " + key)
	var ids := []
	for curse in hero.curse_instances:
		ids.append(curse.get_curse_id())
		_check(result.message.contains(curse.get_display_name() + "之业"), "identity after acceptance")
	_check(ids == frozen and hero.curse_progress == 0, "exact frozen cards")
	_check(not session.resolve_current_event(option, request).ok, "no second trade")
	_check(run.random_streams.get_stream(&"map_events").state == cursor, "no extra map draws")
	session.free()
	return ids


func _single_and_order() -> void:
	var session := AdventureSessionService.new()
	var store := MemoryStore.new("order")
	session.save_store = store
	var run := AdventureRunLifecycle.build_run(88765, AdventureDefinition.new())
	session.current_run = run
	var a := run.floor_state
	var b := AdventureFloorState.from_dict(a.to_dict())
	var rooms := a.rooms.filter(func(r): return r.content_id == "creation_ascetic")
	var first := rooms[0] as AdventureRoomState
	var second := rooms[1] as AdventureRoomState
	_check(AdventureRevealService.reveal(a, [first.room_id, second.room_id], 50), "forward")
	_check(AdventureRevealService.reveal(b, [second.room_id, first.room_id], 50), "reverse")
	_check(a.to_dict() == b.to_dict(), "scouting order does not affect offers")
	first.visited = true
	a.current_room_id = first.room_id
	var hero := run.party[0]
	var result := session.resolve_current_event("remove_card", {"hero_id": hero.adventure_character_id, "stack_ids": [hero.deck[0].stack_id]})
	_check(result.ok and hero.curse_instances.size() == 1 and hero.curse_instances[0].get_curse_id() == first.runtime_data.event_curses.remove_card[0], "first offer only")
	session.free()


func _remains() -> void:
	var session := AdventureSessionService.new()
	var store := MemoryStore.new("remains")
	session.save_store = store
	var run := AdventureRunLifecycle.build_run(14660, AdventureDefinition.new())
	session.current_run = run
	var floor := run.floor_state
	var room := floor.rooms.filter(func(r): return r.content_id == "adventurer_remains")[0] as AdventureRoomState
	_check(AdventureRevealService.reveal(floor, [room.room_id], 40), "remains scout")
	var id := str(room.runtime_data.event_curses.take_remains[0])
	floor.danger = 17
	_check(session.get_current_event_options(room).is_empty(), "danger 18 replaces offer")
	floor.danger = 0
	room.visited = true
	floor.current_room_id = room.room_id
	var rng := run.random_streams.get_stream(&"map_events")
	for i in 100:
		var state := rng.state
		if rng.randi_range(1, 6) >= 5:
			rng.state = state
			break
	var hero := run.party[0]
	var who := hero.adventure_character_id
	_check(session.resolve_current_event("take_remains", {"hero_id": who}).ok and session.has_pending_event_reward(), "carrier")
	_check(not session.settle_pending_event_reward().ok and not session.claim_pending_event_reward("arcanist_pendant", who).ok, "cannot bypass curse")
	_check(session.claim_pending_event_reward("remains_curse", who).ok and hero.curse_instances[0].get_curse_id() == id, "remains frozen")
	session.free()
