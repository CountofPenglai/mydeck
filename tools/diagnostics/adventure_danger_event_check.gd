extends Node

## 旧港只能替换尚未发现的事件。危险分档不会将已知事件改成战斗。
func _ready() -> void:
	var failures := 0
	var run := AdventureRunLifecycle.build_run(34573, AdventureDefinition.new())
	var floor := run.floor_state
	var room: AdventureRoomState = floor.rooms.filter(func(r): return r.room_type == AdventureEnums.RoomType.EVENT and r.content_id != "weaver")[0]
	room.content_revealed = true
	var original := room.content_id
	AdventureDangerService.advance(floor, "", null, 17)
	if floor.rooms.any(func(r): return r.content_id == "harbor"):
		failures += 1
	AdventureDangerService.advance(floor, "")
	var sites := floor.rooms.filter(func(r): return r.content_id == "harbor")
	if sites.size() != 1 or room.content_id != original:
		failures += 1
	else:
		var site: AdventureRoomState = sites.front()
		floor.current_room_id = site.room_id
		site.visited = true
		site.content_revealed = true
		ChapterEvents.prepare(run, site)
		var options := ChapterChoices.new(run, site)
		if not options.valid("loot", []) or options.find("family").is_empty() or options.find("channel").is_empty():
			failures += 1
		AdventureDangerService.advance(floor, "", null, 10)
		if not options.valid("loot", []) or room.content_id != original:
			failures += 1
	print("DANGER_EVENTS: %d failures" % failures)
	get_tree().quit(failures)
