extends Node

var exit_code := 0


func _ready() -> void:
	_test_required_48_cell_contract()
	_test_spawn_boundaries()
	_test_validator_rejects_invalid_shape_positions_and_content()
	if exit_code != 0:
		print("ADVENTURE_HEX_MAP_CHECK: FAIL")
		get_tree().quit(exit_code)
		return
	_test_generated_maps_are_valid_for_all_sizes_and_chapters()
	if exit_code == 0:
		print("ADVENTURE_HEX_MAP_CHECK: PASS")
	else:
		print("ADVENTURE_HEX_MAP_CHECK: FAIL")
	get_tree().quit(exit_code)


func _test_required_48_cell_contract() -> void:
	var definition := AdventureDefinition.new()
	definition.min_rooms = 48
	definition.max_rooms = 48
	var floor := AdventureMapGenerator.new().generate(20260921, 0, definition)
	_expect(floor.rooms.size() == 48, "48-cell definition must generate exactly 48 rooms")
	_expect(AdventureMapValidator.validate(floor).is_empty(), "48-cell floor must satisfy the hex-map validator")
	_expect(floor.rooms.size() >= 2 and floor.rooms[0] != floor.rooms[1], "each room must be a distinct state object")
	var clone := AdventureFloorState.from_dict(floor.to_dict())
	if clone.rooms.is_empty() or floor.rooms.is_empty():
		_fail("room serialization must retain rooms")
		return
	clone.rooms[0].content_revealed = not floor.rooms[0].content_revealed
	_expect(clone.rooms[0].content_revealed != floor.rooms[0].content_revealed, "floor serialization must deep-copy room state")


func _test_generated_maps_are_valid_for_all_sizes_and_chapters() -> void:
	var seed_bounds := _seed_bounds()
	var sizes := range(40, 56)
	if "--map-smoke" in OS.get_cmdline_user_args():
		sizes = [40, 44, 48, 52, 55]
		seed_bounds = Vector2i(0, 1)
	for target_size in sizes:
		for floor_index in [0, 1]:
			for seed_offset in range(seed_bounds.x, seed_bounds.y):
				var definition := AdventureDefinition.new()
				definition.min_rooms = target_size
				definition.max_rooms = target_size
				var floor := AdventureMapGenerator.new().generate(20260921 + seed_offset, floor_index, definition)
				_expect(floor.rooms.size() == target_size, "%d-cell floor %d seed %d has an exact room count" % [target_size, floor_index, seed_offset])
				_expect(AdventureMapValidator.validate(floor).is_empty(), "%d-cell floor %d seed %d validates" % [target_size, floor_index, seed_offset])
				_expect(_has_unique_ids_and_cells(floor), "%d-cell floor %d seed %d has unique IDs and cells" % [target_size, floor_index, seed_offset])
				_expect(_valid_walks(floor), "%d-cell floor %d seed %d is connected and respects spawn limits" % [target_size, floor_index, seed_offset])
				_expect(_count_actual_shops(floor) == 2, "%d-cell floor %d seed %d has two shops" % [target_size, floor_index, seed_offset])
				_check_public_sites(floor)


func _test_validator_rejects_invalid_shape_positions_and_content() -> void:
	var definition := AdventureDefinition.new()
	definition.min_rooms = 48
	definition.max_rooms = 48
	var floor := AdventureMapGenerator.new().generate(20260921, 0, definition)

	var invalid_shape := AdventureFloorState.from_dict(floor.to_dict())
	invalid_shape.grid_size.x -= 1
	_expect(not AdventureMapValidator.validate(invalid_shape).is_empty(), "validator must reject bounds that exclude occupied cells")

	var invalid_start := AdventureFloorState.from_dict(floor.to_dict())
	var start := _room_with_back(invalid_start, AdventureEnums.BackType.START)
	var adjacent := invalid_start.get_room_at(Vector2i(0, 1))
	_swap_cells(start, adjacent)
	_expect(not AdventureMapValidator.validate(invalid_start).is_empty(), "validator must reject a start outside cell 0,0")

	var invalid_boss := AdventureFloorState.from_dict(floor.to_dict())
	var boss := _room_with_back(invalid_boss, AdventureEnums.BackType.BOSS)
	var near_start := invalid_boss.get_room_at(Vector2i(1, 0))
	_swap_cells(boss, near_start)
	_expect(not AdventureMapValidator.validate(invalid_boss).is_empty(), "validator must reject a boss outside the diagonal candidate area")

	var invalid_shop := AdventureFloorState.from_dict(floor.to_dict())
	var visible_shop := _room_with_back(invalid_shop, AdventureEnums.BackType.SHOP)
	var edge_room := invalid_shop.get_room_at(Vector2i(0, 1))
	_swap_cells(visible_shop, edge_room)
	_expect(not AdventureMapValidator.validate(invalid_shop).is_empty(), "validator must reject a visible shop outside the central candidate area")

	var invalid_altar := AdventureFloorState.from_dict(floor.to_dict())
	_swap_cells(_room_with_back(invalid_altar, AdventureEnums.BackType.ALTAR), invalid_altar.get_room_at(Vector2i(0, 1)))
	_expect(not AdventureMapValidator.validate(invalid_altar).is_empty(), "reject remote altar")

	var invalid_chest := AdventureFloorState.from_dict(floor.to_dict())
	var chest := invalid_chest.rooms.filter(func(r): return r.room_type == AdventureEnums.RoomType.CHEST and r.content_revealed).front() as AdventureRoomState
	_swap_cells(chest, invalid_chest.get_room_at(Vector2i(0, 1)))
	_expect(not AdventureMapValidator.validate(invalid_chest).is_empty(), "reject remote public chest")
	chest.content_revealed = false
	_expect(not AdventureMapValidator.validate(invalid_chest).is_empty(), "reject all-hidden chests")

	var invalid_content := AdventureFloorState.from_dict(floor.to_dict())
	var hidden_shop := _hidden_shop(invalid_content)
	hidden_shop.content_id = "shop_visible"
	_expect(not AdventureMapValidator.validate(invalid_content).is_empty(), "validator must reject a hidden shop with visible-shop content")

	var invalid_back_type := AdventureFloorState.from_dict(floor.to_dict())
	var mystery := _room_with_back(invalid_back_type, AdventureEnums.BackType.MYSTERY)
	mystery.room_type = AdventureEnums.RoomType.ELITE_BATTLE
	_expect(not AdventureMapValidator.validate(invalid_back_type).is_empty(), "validator must reject a mystery with an incompatible actual type")


func _has_unique_ids_and_cells(floor: AdventureFloorState) -> bool:
	var ids := {}
	var cells := {}
	for room in floor.rooms:
		if room == null or room.room_id.is_empty() or ids.has(room.room_id) or cells.has(room.cell):
			return false
		ids[room.room_id] = true
		cells[room.cell] = true
	return true


## 从出生点逐层走到所有实际房间，独立检查分配后的结果。
func _valid_walks(floor: AdventureFloorState) -> bool:
	var start := floor.get_current_room()
	var boss := _room_with_back(floor, AdventureEnums.BackType.BOSS)
	var seen := {start.room_id: true}
	var layer: Array[AdventureRoomState] = [start]
	var steps := 0
	var boss_camps := 0
	while not layer.is_empty():
		var next: Array[AdventureRoomState] = []
		for room in layer:
			if room.room_type == AdventureEnums.RoomType.ELITE_BATTLE and steps <= 4:
				return false
			if room.room_type == AdventureEnums.RoomType.SHELTER:
				if steps <= 1:
					return false
				if floor.are_connected(room.room_id, boss.room_id):
					boss_camps += 1
			for neighbor in floor.get_adjacent_rooms(room.room_id):
				if not seen.has(neighbor.room_id):
					seen[neighbor.room_id] = true
					next.append(neighbor)
		layer = next
		steps += 1
	return seen.size() == floor.rooms.size() and boss_camps == 1


func _test_spawn_boundaries() -> void:
	var floor := AdventureMapGenerator.new().generate(20260921, 0)
	var steps := floor.graph_distances(floor.current_room_id)
	var elite := _room_with_back(floor, AdventureEnums.BackType.ELITE)
	var boss := _room_with_back(floor, AdventureEnums.BackType.BOSS)
	var camps := floor.get_adjacent_rooms(boss.room_id).filter(func(room): return room.back_type == AdventureEnums.BackType.CAMP)
	_expect(camps.size() == 1, "boss needs exactly one adjacent camp")
	if camps.size() != 1:
		return
	var camp: AdventureRoomState = camps[0]
	for room in floor.rooms:
		if steps[room.room_id] in [4, 5]:
			_swap_cells(elite, room)
			var too_near := AdventureMapValidator.validate(floor).has("elite too close to start")
			_swap_cells(elite, room)
			_expect(too_near == (steps[room.room_id] == 4), "step four is protected, step five permits elites")
	_swap_cells(camp, floor.get_adjacent_rooms()[0])
	var errors := AdventureMapValidator.validate(floor)
	_expect(errors.has("camp too close to start") and errors.has("expected exactly one camp next to boss"), "swapped camp violates both limits")


func _count_actual_shops(floor: AdventureFloorState) -> int:
	var count := 0
	for room in floor.rooms:
		if room.room_type == AdventureEnums.RoomType.SHOP:
			count += 1
	return count


func _check_public_sites(floor: AdventureFloorState) -> void:
	var shop := _room_with_back(floor, AdventureEnums.BackType.SHOP)
	var altar := _room_with_back(floor, AdventureEnums.BackType.ALTAR)
	var boss := _room_with_back(floor, AdventureEnums.BackType.BOSS)
	var entry := floor.current_room_id
	var to_shop := floor.graph_distance(entry, shop.room_id)
	var remaining := floor.graph_distance(shop.room_id, boss.room_id)
	_expect(to_shop + remaining == floor.graph_distance(entry, boss.room_id) and absi(to_shop - remaining) <= 2, "shop on a shortest route near its midpoint")
	_expect(shop.content_revealed and altar.content_revealed and floor.are_connected(shop.room_id, altar.room_id), "public altar beside shop")
	var visible := 0
	for room in floor.rooms:
		if room.room_type != AdventureEnums.RoomType.CHEST:
			continue
		_expect(not room.scouted and not room.visited and not room.completed, "fresh chest")
		if room.content_revealed:
			visible += 1
			_expect(floor.are_connected(shop.room_id, room.room_id), "public chest beside shop")
	_expect(visible == 1 and AdventureRevealService.chest_count(floor, true) == 2, "one visible and two hidden chests")


func _room_with_back(floor: AdventureFloorState, back_type: int) -> AdventureRoomState:
	for room in floor.rooms:
		if room.back_type == back_type:
			return room
	return null


func _hidden_shop(floor: AdventureFloorState) -> AdventureRoomState:
	for room in floor.rooms:
		if room.back_type == AdventureEnums.BackType.MYSTERY and room.room_type == AdventureEnums.RoomType.SHOP:
			return room
	return null


func _swap_cells(first: AdventureRoomState, second: AdventureRoomState) -> void:
	var cell := first.cell
	first.cell = second.cell
	second.cell = cell


func _seed_bounds() -> Vector2i:
	var start := 0
	var end := 100
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--seed-start="):
			start = int(argument.trim_prefix("--seed-start="))
		elif argument.begins_with("--seed-end="):
			end = int(argument.trim_prefix("--seed-end="))
	return Vector2i(clampi(start, 0, 100), clampi(end, start, 100))


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_fail(message)


func _fail(message: String) -> void:
	exit_code = 1
	push_error("ADVENTURE_HEX_MAP_CHECK: %s" % message)
