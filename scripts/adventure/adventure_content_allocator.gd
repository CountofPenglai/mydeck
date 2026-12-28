extends RefCounted
class_name AdventureContentAllocator

const CHEST_COUNT := 3
const MIN_ELITE_STEPS := 5
const MIN_CAMP_STEPS := 2
# 先随机决定本局出现的灰垒事件，再按路程分配。同一地段保留随机次序。
const FORT_STAGE := {
	"mule": 0, "armory": 1, "arrows": 1, "litter": 1, "dog": 1,
	"volley": 2, "wages": 2, "officer": 2, "supper": 3, "nail": 3, "mason": 4,
}
const BASE_BACK_QUOTAS := {
	AdventureEnums.BackType.BATTLE: 18,
	AdventureEnums.BackType.ELITE: 5,
	AdventureEnums.BackType.CAMP: 5,
	AdventureEnums.BackType.MYSTERY: 17,
}

static func back_quotas(room_count: int) -> Dictionary:
	var quotas := {
		AdventureEnums.BackType.START: 1,
		AdventureEnums.BackType.BOSS: 1,
		AdventureEnums.BackType.SHOP: 1,
	}
	var remaining := room_count - 3
	var assigned := 0
	var fractions: Array[Dictionary] = []
	for back_type in BASE_BACK_QUOTAS:
		var exact := float(int(BASE_BACK_QUOTAS[back_type])) * float(remaining) / 45.0
		var count := int(floori(exact))
		quotas[back_type] = count
		assigned += count
		fractions.append({"type": back_type, "fraction": exact - float(count)})
	while assigned < remaining:
		fractions.sort_custom(func(first: Dictionary, second: Dictionary) -> bool:
			if is_equal_approx(float(first["fraction"]), float(second["fraction"])):
				return int(first["type"]) < int(second["type"])
			return float(first["fraction"]) > float(second["fraction"])
		)
		var selected_type := int(fractions[0]["type"])
		quotas[selected_type] = int(quotas[selected_type]) + 1
		assigned += 1
	# 先维持既有配额与隐藏战斗数量，再让一个普通事件改用祭坛背面。
	quotas[AdventureEnums.BackType.MYSTERY] -= 1
	quotas[AdventureEnums.BackType.ALTAR] = 1
	return quotas


static func assign_roles(floor: AdventureFloorState, start: AdventureRoomState, boss: AdventureRoomState, visible_shop: AdventureRoomState, rng: RandomNumberGenerator) -> void:
	var quotas := back_quotas(floor.rooms.size())
	_set_role(start, AdventureEnums.BackType.START)
	_set_role(boss, AdventureEnums.BackType.BOSS)
	_set_role(visible_shop, AdventureEnums.BackType.SHOP)
	var available: Array[AdventureRoomState] = []
	for room in floor.rooms:
		if room != start and room != boss and room != visible_shop:
			available.append(room)
	# 先从原配额中留出首领旁唯一的营地，再分配有路程限制的格子。
	var steps := floor.graph_distances(start.room_id)
	var beside_boss := floor.get_adjacent_rooms(boss.room_id)
	var camp_sites := beside_boss.filter(func(room): return available.has(room))
	var camp: AdventureRoomState = camp_sites[rng.randi_range(0, camp_sites.size() - 1)]
	available.erase(camp)
	_set_role(camp, AdventureEnums.BackType.CAMP)
	var elites := available.filter(func(room): return steps[room.room_id] >= MIN_ELITE_STEPS)
	_take_rooms(available, elites, quotas[AdventureEnums.BackType.ELITE], AdventureEnums.BackType.ELITE, rng)
	var camps := available.filter(func(room): return steps[room.room_id] >= MIN_CAMP_STEPS and not beside_boss.has(room))
	_take_rooms(available, camps, quotas[AdventureEnums.BackType.CAMP] - 1, AdventureEnums.BackType.CAMP, rng, [camp])
	_take_rooms(available, available.duplicate(), quotas[AdventureEnums.BackType.BATTLE], AdventureEnums.BackType.BATTLE, rng)
	for room in available:
		_set_role(room, AdventureEnums.BackType.MYSTERY)
	_assign_hidden_types(floor, rng)
	var reserved := AdventureEventCurses.reserve(floor, start, rng)
	_assign_fixed_content(floor, rng, reserved)


## 同类格优先分散。无法分散时仍只在合法候选中选择。
static func _take_rooms(available: Array[AdventureRoomState], candidates: Array[AdventureRoomState], count: int, back_type: int, rng: RandomNumberGenerator, selected: Array[AdventureRoomState] = []) -> void:
	_shuffle(candidates, rng)
	for ignored in range(count):
		var choice: AdventureRoomState = candidates[0]
		for candidate in candidates:
			var separated := true
			for prior in selected:
				if AdventureHexGeometry.distance(candidate.cell, prior.cell) < 2:
					separated = false
					break
			if separated:
				choice = candidate
				break
		candidates.erase(choice)
		available.erase(choice)
		selected.append(choice)
		_set_role(choice, back_type)


static func _set_role(room: AdventureRoomState, back_type: int) -> void:
	room.back_type = back_type
	match back_type:
		AdventureEnums.BackType.START:
			room.room_type = AdventureEnums.RoomType.START
		AdventureEnums.BackType.BATTLE:
			room.room_type = AdventureEnums.RoomType.NORMAL_BATTLE
		AdventureEnums.BackType.ELITE:
			room.room_type = AdventureEnums.RoomType.ELITE_BATTLE
		AdventureEnums.BackType.CAMP:
			room.room_type = AdventureEnums.RoomType.SHELTER
		AdventureEnums.BackType.SHOP:
			room.room_type = AdventureEnums.RoomType.SHOP
		AdventureEnums.BackType.ALTAR:
			room.room_type = AdventureEnums.RoomType.ALTAR
		AdventureEnums.BackType.BOSS:
			room.room_type = AdventureEnums.RoomType.BOSS_BATTLE
		_:
			room.room_type = AdventureEnums.RoomType.EVENT


static func _assign_hidden_types(floor: AdventureFloorState, rng: RandomNumberGenerator) -> void:
	var mysteries: Array[AdventureRoomState] = []
	for room in floor.rooms:
		if room.back_type == AdventureEnums.BackType.MYSTERY:
			mysteries.append(room)
	_shuffle(mysteries, rng)
	var hidden_shop: AdventureRoomState = mysteries.pop_back()
	hidden_shop.room_type = AdventureEnums.RoomType.SHOP
	var event_count := floori(mysteries.size() * 0.75)
	for index in range(mysteries.size()):
		mysteries[index].room_type = AdventureEnums.RoomType.EVENT if index < event_count else AdventureEnums.RoomType.NORMAL_BATTLE
	_set_role(mysteries[event_count - 1], AdventureEnums.BackType.ALTAR)
	# 问号池已洗匀。只占用原事件格，不挤占隐藏商店或隐藏战斗。
	for i in CHEST_COUNT:
		mysteries[i].room_type = AdventureEnums.RoomType.CHEST


static func _assign_fixed_content(floor: AdventureFloorState, rng: RandomNumberGenerator, reserved: Array[AdventureRoomState]) -> void:
	var event_ids := (AdventureContentCatalog.RIVER if floor.floor_index == 0 else AdventureContentCatalog.FORT).duplicate()
	_shuffle(event_ids, rng)
	var candidates: Array[AdventureRoomState] = []
	for spot in floor.rooms:
		if spot.room_type == AdventureEnums.RoomType.EVENT and not reserved.has(spot):
			candidates.append(spot)
	_shuffle(candidates, rng)
	if floor.floor_index == 1:
		event_ids.resize(mini(event_ids.size(), candidates.size()))
		event_ids.sort_custom(func(a, b): return FORT_STAGE[a] < FORT_STAGE[b])
		candidates.sort_custom(func(a, b): return AdventureHexGeometry.distance(a.cell, Vector2i.ZERO) < AdventureHexGeometry.distance(b.cell, Vector2i.ZERO))
	# 超过独立事件数量时保留普通补给，避免重复生成唯一剧情和专属奇物。
	for i in candidates.size():
		candidates[i].content_id = event_ids[i] if i < event_ids.size() else "case"
	# 进入高危阶段时，优先在仍未知的远端事件中投放旧港。
	if floor.floor_index == 0:
		candidates.sort_custom(func(a, b): return AdventureHexGeometry.distance(a.cell, Vector2i.ZERO) > AdventureHexGeometry.distance(b.cell, Vector2i.ZERO))
		for i in candidates.size():
			candidates[i].runtime_data["harbor_order"] = i
	var camp_index := 0
	for room in floor.rooms:
		match room.room_type:
			AdventureEnums.RoomType.CHEST:
				room.content_id = "chest"
			AdventureEnums.RoomType.ALTAR:
				room.content_id = "altar"
			AdventureEnums.RoomType.START:
				room.content_id = "start"
			AdventureEnums.RoomType.BOSS_BATTLE:
				room.content_id = "boss_chapter_%d" % floor.floor_index
			AdventureEnums.RoomType.NORMAL_BATTLE:
				room.content_id = "normal_chapter_%d_%s" % [floor.floor_index, room.room_id]
			AdventureEnums.RoomType.ELITE_BATTLE:
				room.content_id = "elite_chapter_%d_%s" % [floor.floor_index, room.room_id]
			AdventureEnums.RoomType.SHELTER:
				room.shelter_type = camp_index % 3
				room.content_id = "camp_%d" % room.shelter_type
				camp_index += 1
			AdventureEnums.RoomType.SHOP:
				room.content_id = "shop_visible" if room.back_type == AdventureEnums.BackType.SHOP else "shop_hidden"


static func _shuffle(values: Array, rng: RandomNumberGenerator) -> void:
	for index in range(values.size() - 1, 0, -1):
		var swap_index := rng.randi_range(0, index)
		var temporary = values[index]
		values[index] = values[swap_index]
		values[swap_index] = temporary
