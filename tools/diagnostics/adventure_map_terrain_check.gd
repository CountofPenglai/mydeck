extends Node

## 补充地图生成检查，覆盖章节轮廓、旧坐标读档和真实鼠标预览。存读档在内存中经过 JSON。
var failures := 0
var generator := AdventureMapGenerator.new()
var view := AdventureMapView.new()


func _ready() -> void:
	add_child(view)
	await get_tree().process_frame
	for chapter in [0, 1]:
		_check_chapter(chapter)
		_check_save(chapter, false)
		_check_save(chapter, true)
	_check_preview()
	_check_event()
	view.set_floor_state(null)
	_expect(view.preview_path.is_empty() and view.room_nodes.is_empty(), "clear stale preview and nodes")
	print("ADVENTURE_TERRAIN: %s" % ("PASS" if failures == 0 else "FAIL"))
	get_tree().quit(0 if failures == 0 else 1)


func _check_chapter(chapter: int) -> void:
	var layouts := {}
	for count in [40, 48, 55]:
		var definition := AdventureDefinition.new()
		definition.min_rooms = count
		definition.max_rooms = count
		for seed_value in [404, 1113, 6071]:
			var streams := RunRandomStreams.create(seed_value)
			var before := streams.to_dict()
			var floor := generator.generate(seed_value, chapter, definition, streams)
			var after := streams.to_dict()
			var duplicate_streams := RunRandomStreams.from_dict(before)
			var replay := generator.generate(seed_value, chapter, definition, duplicate_streams)
			_expect(floor.to_dict() == replay.to_dict() and after == duplicate_streams.to_dict(), "seeded floor and cursors")
			for key in [&"shop", &"battle", &"card_rewards", &"equipment_rewards"]:
				_expect(before.streams[key] == after.streams[key], "map RNG isolation " + str(key))
			var cells := []
			for room in floor.rooms:
				cells.append(room.cell)
			if count == 48:
				layouts[str(cells)] = true
			if chapter == 0:
				_expect(floor.get_room_at(Vector2i(2, 4)) == null and floor.get_room_at(Vector2i(5, 7)) != null, "inlet and lower cape")
				_expect(floor.get_room_at(Vector2i(0, 0)) != null and floor.get_room_at(Vector2i(10, 4)) != null, "upper cape and outer bank")
			else:
				_expect(floor.get_room_at(Vector2i(8, 1)) == null and floor.get_room_at(Vector2i(6, 2)) != null, "open field and approach")
				for x in range(7, 11):
					for y in range(3, 7):
						_expect(floor.get_room_at(Vector2i(x, y)) != null, "complete stronghold")
			var broken := AdventureFloorState.from_dict(floor.to_dict())
			var from_cell := Vector2i(6, 4) if chapter == 0 else Vector2i(8, 4)
			var into_cell := Vector2i(2, 4) if chapter == 0 else Vector2i(8, 1)
			broken.get_room_at(from_cell).cell = into_cell
			_expect(not AdventureMapValidator.validate(broken).is_empty(), "reject water tiles and missing fort cells")
			if seed_value == 404:
				_check_layout(floor)
	_expect(layouts.size() > 1, "seed changes the playable boundary")


func _check_layout(floor: AdventureFloorState) -> void:
	view.set_floor_state(floor)
	for extent in [Vector2(360, 280), Vector2(930, 555), Vector2(1395, 833), Vector2(1780, 555)]:
		view.size = extent
		for tile: AdventureHexTile in view.room_nodes.values():
			_expect(Rect2(Vector2.ZERO, extent).encloses(tile.get_rect()), "tile fits %s" % extent)
			_expect(not tile._has_point(Vector2.ZERO) and tile._has_point(tile.size * 0.5), "polygon hit testing")
			for adjacent in floor.get_adjacent_rooms(tile.room.room_id):
				var other := view.room_nodes[adjacent.room_id] as AdventureHexTile
				var distance := other.position.distance_to(tile.position)
				_expect(is_equal_approx(distance, tile.size.y * AdventureHexTile.HEX_HEIGHT_RATIO * sqrt(3.0) / 2.0), "neighbors share an edge")


func _check_save(chapter: int, legacy: bool) -> void:
	var definition := AdventureDefinition.new()
	var run := AdventureRunLifecycle.build_run(777, definition)
	run.floor_index = chapter
	run.floor_state = _legacy_floor(run) if legacy else generator.generate(run.run_seed, chapter, definition, run.random_streams)
	AdventureShopService.initialize_map(run)
	_expect(AdventureMapValidator.validate(run.floor_state).is_empty(), "new and legacy maps validate")
	# 在起点外存档，避免只验证新图初始化时的状态。
	var next := run.floor_state.get_adjacent_rooms()[0]
	next.visited = true
	next.content_revealed = true
	run.floor_state.current_room_id = next.room_id
	var store := AdventureSaveStore.new("diagnostic_map_terrain")
	var data: Dictionary = JSON.parse_string(JSON.stringify(store._serialize_run(run)))
	_expect(AdventureSaveSchema.get_payload_status(data) == AdventureSaveSchema.PayloadStatus.CURRENT, "save schema accepts topology")
	var loaded := store._deserialize_run(data)
	_expect(loaded != null, "restore run")
	if loaded == null:
		return
	_expect(loaded.floor_state.get_current_room().cell == next.cell, "restore position away from start")
	# JSON 解码将运行时数据里的整型字段读作浮点数，按相同的 JSON 表示比较完整内容。
	_expect(JSON.parse_string(JSON.stringify(loaded.floor_state.to_dict())) == data.floor, "rooms and positions persisted")
	_expect(loaded.random_streams.to_dict() == run.random_streams.to_dict(), "restore random streams")
	_check_layout(loaded.floor_state)
	if legacy:
		var tile := view.room_nodes[loaded.floor_state.current_room_id] as AdventureHexTile
		_expect(tile.presentation.terrain.is_empty(), "no new chapter decorations on old saves")


func _legacy_floor(run: PartyRunState) -> AdventureFloorState:
	var floor := AdventureFloorState.new()
	floor.floor_index = run.floor_index
	floor.floor_seed = AdventureMapGenerator.derive_seed(run.run_seed, "hex_map", run.floor_index)
	floor.grid_size = Vector2i(8, 6)
	for index in 48:
		var room := AdventureRoomState.new()
		room.room_id = "hex_%02d" % index
		room.cell = Vector2i(index % 8, index / 8)
		floor.rooms.append(room)
	var start := floor.get_room_at(Vector2i.ZERO)
	AdventureContentAllocator.assign_roles(floor, start, floor.get_room_at(Vector2i(7, 5)),
		floor.get_room_at(Vector2i(4, 3)), run.random_streams.get_stream(&"map_events"), floor.graph_distances(start.room_id))
	floor.current_room_id = start.room_id
	start.visited = true
	start.completed = true
	start.content_revealed = true
	AdventureEncounterContent.populate(floor, run.random_streams.get_stream(&"enemies"))
	return floor


func _check_preview() -> void:
	var run := AdventureRunLifecycle.build_run(1113, AdventureDefinition.new())
	var floor := run.floor_state
	view.size = Vector2(930, 555)
	view.set_floor_state(floor)
	var between := floor.get_room_at(Vector2i(1, 0))
	var target := floor.get_room_at(Vector2i(2, 0))
	var adjacent := floor.get_room_at(Vector2i(0, 1))
	view.set_selected_room(target.room_id)
	_expect(view.preview_path.is_empty(), "cannot cross unvisited room")
	between.visited = true
	between.completed = true
	between.content_revealed = true
	var snapshot := floor.to_dict()
	var cursors := run.random_streams.to_dict()
	view.set_floor_state(floor)
	view.set_selected_room(adjacent.room_id)
	var destination := (view.room_nodes[target.room_id] as AdventureHexTile).get_global_rect().get_center()
	var expected := [between.room_id, target.room_id]
	for i in 3:
		_hover(destination)
		_expect(view.preview_path == expected and view.selected_room_id == adjacent.room_id, "hover without selecting")
		_hover(Vector2(8, 8))
		_expect(view.preview_path == [adjacent.room_id], "restore selected path")
	_hover(destination)
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = destination
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		get_viewport().push_input(click, true)
	_hover(Vector2(8, 8))
	_expect(view.selected_room_id == target.room_id and view.preview_path == expected, "click retains preview")
	_expect(floor.to_dict() == snapshot and run.random_streams.to_dict() == cursors, "previews are read-only")
	var move := AdventureMapOperationService.prepare_move(run, target.room_id, "terrain_travel")
	_expect(move.ok and move.path == view.preview_path and move.danger == 1, "preview matches actual travel and cost")


func _check_event() -> void:
	var floor := generator.generate(472, 0)
	for room in floor.rooms:
		if room.room_type == AdventureEnums.RoomType.MYSTERY:
			var back := AdventureMapPresentation.for_room(floor, room, "")
			_expect(back.symbol_path.ends_with("mystery.svg") and back.title == "?", "unscouted event remains unknown")
			room.content_revealed = true
			room.scouted = true
			var front := AdventureMapPresentation.for_room(floor, room, "")
			_expect(front.symbol_path.ends_with("event.svg") and front.scouted and not front.visited, "scouted event has a distinct face")
			return
	_expect(false, "expected at least one event")


func _hover(point: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	get_viewport().push_input(event, true)


func _expect(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("ADVENTURE_TERRAIN: " + message)
