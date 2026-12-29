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
	for key in ["weaver", "ward"]:
		_check(_trade(key, true) == _trade(key, false), "same seed across scout and entry")
	_test_quest_delivery()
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
	if key == "ward":
		run.floor_index = 1
		floor = AdventureMapGenerator.new().generate(run.run_seed, 1, null, run.random_streams)
		run.floor_state = floor
	var target: AdventureRoomState = floor.rooms.filter(func(r): return r.room_type == AdventureEnums.RoomType.MYSTERY)[0]
	var option := str(AdventureEventCurses.OFFERS[key].option)
	var origin: AdventureRoomState = floor.get_adjacent_rooms(target.room_id).filter(func(r): return r.room_type != AdventureEnums.RoomType.MYSTERY and not r.runtime_data.has("encounter_pending"))[0]
	origin.visited = true
	origin.content_revealed = true
	origin.completed = true
	floor.current_room_id = origin.room_id
	if scout:
		_check(AdventureRevealService.scout(run).has(target.room_id), "scout")
		_check(target.content_id == "mystery" and target.runtime_data.is_empty(), "scout leaves contents open")
	# 固定本次测试要检查的事件，实际抽取由 danger_event 检查。
	target.room_type = AdventureEnums.RoomType.EVENT
	target.content_id = key
	AdventureEventCurses.freeze(target, run.floor_index + 1, run.random_streams.get_stream(&"map_events"))
	var frozen: Array = target.runtime_data.event_curses[option].duplicate()
	var cursor := run.random_streams.get_stream(&"map_events").state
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
	var preview := str(session.get_event_definition(target).rules)
	_check(target.scouted == scout and target.content_revealed, "separate stored scout flag")
	for id in frozen:
		var definition := CurseCatalog.find(id)
		_check(preview.contains(definition.display_name + "之业") == scout and preview.contains(definition.report_description) == scout, "no leaks")
	_check(session.get_current_event_options() == before, "read-only display")
	var hero := run.party[0]
	var request := [hero.adventure_character_id]
	store.reject = true
	_check(not session.resolve_current_event(option, request).ok and hero.curse_instances.is_empty(), "rejected save")
	store.reject = false
	var result := session.resolve_current_event(option, request)
	_check(result.ok and hero.curse_instances.size() == 1, "one curse transaction " + key)
	var ids := []
	for curse in hero.curse_instances:
		ids.append(curse.get_curse_id())
		_check(result.message.contains(curse.get_display_name() + "之业"), "identity after acceptance")
	_check(ids == frozen and hero.curse_progress == 0, "exact frozen cards")
	_check(not session.resolve_current_event(option, request).ok, "no second trade")
	_check(run.random_streams.get_stream(&"map_events").state == cursor, "no extra map draws")
	session.free()
	return ids


func _test_quest_delivery() -> void:
	var session := AdventureSessionService.new()
	var store := MemoryStore.new("delivery")
	session.save_store = store
	var run := AdventureRunLifecycle.build_run(8111, AdventureDefinition.new())
	session.current_run = run
	var floor := run.floor_state
	var room := floor.rooms.filter(func(r): return r.room_type == AdventureEnums.RoomType.SHELTER)[0] as AdventureRoomState
	floor.current_room_id = room.room_id
	room.visited = true
	room.content_revealed = true
	var bag := session.shared_bag()
	var ids := PackedStringArray()
	for i in 3:
		var id := bag.allocate_instance_id()
		ids.append(id)
		bag.inventory.append(session.reward_service.create_item_stack("res://tools/diagnostics/fixtures/delivery_item.tres", id))
	room.shelter_type = AdventureEnums.ShelterType.SANCTUARY
	_check(session.deliverable_items().is_empty() and not session.begin_item_delivery(ids[0]).ok, "wrong delivery site")
	room.shelter_type = AdventureEnums.ShelterType.OUTPOST
	var cursor := run.random_streams.get_stream(&"equipment_rewards").state
	_check(session.deliverable_items().size() == 3 and not session.begin_item_delivery("missing").ok, "delivery checks exact item")
	_check(session.discard_bag_item(ids[0]) and session.deliverable_items().size() == 2, "discard only one matching item")
	for slot in range(bag.get_inventory_item_count(), bag.inventory_capacity):
		bag.inventory.append(session.reward_service.create_item_stack("res://resources/items/training_sword.tres", bag.allocate_instance_id()))
	store.reject = true
	_check(not session.begin_item_delivery(ids[2]).ok and not session.has_pending_event_reward(), "failed save rolls back delivery")
	_check(run.random_streams.get_stream(&"equipment_rewards").state == cursor, "browse and failed save preserve equipment stream")
	store.reject = false
	var begin := session.begin_item_delivery(ids[2])
	var reward := session.get_pending_event_reward()
	var choices: Array = reward.get("equipment", [])
	_check(begin.ok and choices.size() == 3, "three offers per delivery " + str(begin))
	if choices.is_empty():
		session.free()
		return
	_check(not session.discard_bag_item(ids[2]) and not session.begin_item_delivery(ids[1]).ok, "cannot lose or replace pending item")
	_check(not session.settle_pending_event_reward().ok and not session.claim_pending_event_reward("equipment", "", "other").ok, "must choose a valid reward")
	var restored := store._deserialize_run(JSON.parse_string(JSON.stringify(store.saved)))
	_check(restored != null, "delivery reload")
	if restored == null:
		session.free()
		return
	session.current_run = restored
	bag = session.shared_bag()
	var selected := str(choices[0].id)
	_check(session.get_pending_event_reward().equipment[0].id == selected and not session.has_bag_space() and session.can_store_equipment_reward(), "reload retains full bag and reward")
	bag.inventory.reverse()
	var index := AdventureQuestDelivery.pending_slot(bag, restored.floor_state.get_current_room(), reward)
	store.reject = true
	_check(not session.claim_pending_event_reward("equipment", "", selected).ok and bag.inventory[index].stack_id == ids[2], "exchange rollback")
	store.reject = false
	_check(session.claim_pending_event_reward("equipment", "", selected).ok and bag.inventory[index].item_data.resource_path == choices[0].path, "replace selected item in place after reorder")
	_check(not session.claim_pending_event_reward("equipment", "", selected).ok and session.settle_pending_event_reward().ok, "claim once")
	var remaining := session.deliverable_items()
	_check(remaining.size() == 1 and remaining[0].stack_id == ids[1] and not session.has_bag_space(), "other copy still available")
	_check(session.begin_item_delivery(ids[1]).ok and session.get_pending_event_reward().equipment[0].id != selected, "separate reward for other copy")
	session.free()
