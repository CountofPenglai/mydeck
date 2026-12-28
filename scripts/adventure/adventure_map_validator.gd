extends RefCounted
class_name AdventureMapValidator

const Terrain := preload("res://scripts/adventure/adventure_map_terrain.gd")


static func validate(floor: AdventureFloorState) -> PackedStringArray:
	var errors := PackedStringArray()
	if floor == null:
		errors.append("floor is null")
		return errors
	if floor.rooms.size() < 40 or floor.rooms.size() > 55:
		errors.append("room count outside 40-55")
	var ids := {}
	var cells := {}
	var counts := {}
	var actual_shops := 0
	var hidden_shops := 0
	var chest_count := 0
	var curse_count := 0
	var near_curse := false
	for room in floor.rooms:
		if room == null:
			errors.append("null room")
			continue
		if room.room_id.is_empty() or ids.has(room.room_id):
			errors.append("duplicate or empty room id")
		ids[room.room_id] = true
		if cells.has(room.cell):
			errors.append("duplicate room cell")
		cells[room.cell] = true
		if room.content_id.is_empty():
			errors.append("room content is not fixed")
		counts[room.back_type] = int(counts.get(room.back_type, 0)) + 1
		if room.room_type == AdventureEnums.RoomType.SHOP:
			actual_shops += 1
			if room.back_type == AdventureEnums.BackType.MYSTERY:
				hidden_shops += 1
		if room.room_type == AdventureEnums.RoomType.EVENT and AdventureEventCurses.OFFERS.has(room.content_id):
			curse_count += 1
			near_curse = near_curse or AdventureHexGeometry.distance(room.cell, Vector2i.ZERO) <= 3
			if not AdventureEventCurses.valid(room.to_dict(), EnemyCatalogRouter.chapter_for_floor(floor.floor_index)):
				errors.append("invalid event curse offer " + room.room_id)
		if room.room_type == AdventureEnums.RoomType.CHEST:
			chest_count += 1
		_validate_back_and_content(room, errors)
	_validate_shape(floor, cells, errors)
	var quotas := AdventureContentAllocator.back_quotas(floor.rooms.size())
	for back_type in quotas:
		if int(counts.get(back_type, 0)) != int(quotas[back_type]):
			errors.append("back-type quota mismatch")
	if actual_shops != 2 or hidden_shops != 1:
		errors.append("expected one visible and one hidden actual shop")
	if curse_count != 1 or (floor.floor_index == 0 and not near_curse):
		errors.append("expected one curse event, with the weaver near the start")
	if chest_count != AdventureContentAllocator.CHEST_COUNT:
		errors.append("expected exactly three hidden chests")
	var start := _single_room(floor, AdventureEnums.BackType.START)
	var boss := _single_room(floor, AdventureEnums.BackType.BOSS)
	var visible_shop := _single_room(floor, AdventureEnums.BackType.SHOP)
	_validate_role_positions(floor, start, boss, visible_shop, errors)
	if start != null and floor.current_room_id != start.room_id:
		errors.append("current room must start at start")
	return errors


static func _validate_shape(floor: AdventureFloorState, cells: Dictionary, errors: PackedStringArray) -> void:
	var bounds := Vector2i.ZERO
	for cell: Vector2i in cells:
		if cell.x < 0 or cell.y < 0:
			errors.append("negative map coordinate")
			return
		bounds = bounds.max(cell + Vector2i.ONE)
	if bounds != floor.grid_size:
		errors.append("map bounds do not match saved grid size")
		return
	# 首版矩形地图允许最后一行未填满，仍按原坐标和原角色位置校验。
	if Terrain.is_legacy(floor):
		for index in floor.rooms.size():
			if not cells.has(Vector2i(index % Terrain.LEGACY_COLUMNS, index / Terrain.LEGACY_COLUMNS)):
				errors.append("incomplete legacy map rows")
				return
		return
	var mask := Terrain.shape(floor.floor_index)
	if bounds.x > mask[0].length() or bounds.y > mask.size():
		errors.append("map extends beyond chapter terrain")
		return
	for y in mask.size():
		var last := -1
		for x in mask[y].length():
			var filled := cells.has(Vector2i(x, y))
			if filled:
				if floor.floor_index == 0 and last >= 0 and last + 1 != x:
					errors.append("broken riverbank in row %d" % y)
					return
				last = x
			if (filled and mask[y][x] == ".") or (not filled and mask[y][x] in ["#", "F"]):
				errors.append("incorrect chapter terrain at %d,%d" % [x, y])
				return


static func _validate_role_positions(floor: AdventureFloorState, start: AdventureRoomState, boss: AdventureRoomState, visible_shop: AdventureRoomState, errors: PackedStringArray) -> void:
	if start == null or boss == null or visible_shop == null:
		errors.append("missing start, boss, or visible shop")
		return
	var steps := floor.graph_distances(start.room_id)
	if steps.size() != floor.rooms.size():
		errors.append("map is not fully connected")
		return
	var route_distance := int(steps[boss.room_id])
	if route_distance < 8 or route_distance > 12:
		errors.append("start-to-boss distance outside 8-12")
	var boss_camps := 0
	for room in floor.rooms:
		if room.back_type == AdventureEnums.BackType.ELITE and steps[room.room_id] < AdventureContentAllocator.MIN_ELITE_STEPS:
			errors.append("elite too close to start")
		if room.back_type == AdventureEnums.BackType.CAMP:
			if steps[room.room_id] < AdventureContentAllocator.MIN_CAMP_STEPS:
				errors.append("camp too close to start")
			if AdventureHexGeometry.distance(room.cell, boss.cell) == 1:
				boss_camps += 1
	if boss_camps != 1:
		errors.append("expected exactly one camp next to boss")
	if start.cell != Vector2i.ZERO:
		errors.append("start must occupy cell 0,0")
	var far_corner := Terrain.boss_anchor(floor)
	if AdventureHexGeometry.distance(boss.cell, far_corner) > 1:
		errors.append("boss must occupy the far-corner candidate area")
	var center := Terrain.shop_anchor(floor)
	if AdventureHexGeometry.distance(visible_shop.cell, center) > 1:
		errors.append("visible shop must occupy the central candidate area")


static func _validate_back_and_content(room: AdventureRoomState, errors: PackedStringArray) -> void:
	match room.back_type:
		AdventureEnums.BackType.ALTAR:
			if room.room_type != AdventureEnums.RoomType.ALTAR or room.content_id != "altar":
				errors.append("altar must have a dedicated back and content")
		AdventureEnums.BackType.START:
			if room.room_type != AdventureEnums.RoomType.START or room.content_id != "start":
				errors.append("start back must match start content")
		AdventureEnums.BackType.BOSS:
			if room.room_type != AdventureEnums.RoomType.BOSS_BATTLE or not room.content_id.begins_with("boss_chapter_"):
				errors.append("boss back must match boss content")
		AdventureEnums.BackType.BATTLE:
			if room.room_type != AdventureEnums.RoomType.NORMAL_BATTLE or not room.content_id.begins_with("normal_chapter_"):
				errors.append("battle back must match normal encounter content")
		AdventureEnums.BackType.ELITE:
			if room.room_type != AdventureEnums.RoomType.ELITE_BATTLE or not room.content_id.begins_with("elite_chapter_"):
				errors.append("elite back must match elite encounter content")
		AdventureEnums.BackType.CAMP:
			if room.room_type != AdventureEnums.RoomType.SHELTER or not room.content_id.begins_with("camp_"):
				errors.append("camp back must match camp content")
		AdventureEnums.BackType.SHOP:
			if room.room_type != AdventureEnums.RoomType.SHOP or room.content_id != "shop_visible":
				errors.append("visible shop back must match visible shop content")
		AdventureEnums.BackType.MYSTERY:
			if room.room_type == AdventureEnums.RoomType.SHOP:
				if room.content_id != "shop_hidden":
					errors.append("hidden shop must retain mystery back and hidden content")
			elif room.room_type == AdventureEnums.RoomType.CHEST:
				if room.content_id != "chest":
					errors.append("mystery chest has invalid content")
			elif room.room_type == AdventureEnums.RoomType.EVENT:
				if not AdventureContentCatalog.EVENT_DEFINITIONS.has(room.content_id):
					errors.append("mystery event content is invalid")
			elif room.room_type != AdventureEnums.RoomType.NORMAL_BATTLE or not room.content_id.begins_with("normal_chapter_"):
				errors.append("mystery back has incompatible actual type")
		_:
			errors.append("unknown back type")


static func _single_room(floor: AdventureFloorState, back_type: int) -> AdventureRoomState:
	for room in floor.rooms:
		if room != null and room.back_type == back_type:
			return room
	return null
