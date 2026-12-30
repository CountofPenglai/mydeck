extends RefCounted
class_name AdventureContentAllocator

const CHEST_COUNT := 3
const MIN_ELITE_STEPS := 5
const MIN_CAMP_STEPS := 2
# 灰垒按地段提高对应事件的抽取权重，不预先分配到格。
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
	# 从问号配额中留出一座祭坛。
	quotas[AdventureEnums.BackType.MYSTERY] -= 1
	quotas[AdventureEnums.BackType.ALTAR] = 1
	return quotas


static func assign_roles(floor: AdventureFloorState, start: AdventureRoomState, boss: AdventureRoomState, visible_shop: AdventureRoomState, rng: RandomNumberGenerator, steps: Dictionary) -> void:
	var quotas := back_quotas(floor.rooms.size())
	_set_role(start, AdventureEnums.BackType.START)
	_set_role(boss, AdventureEnums.BackType.BOSS)
	# 商店位于最短路中段，至少有来路和去路两个邻格。预留公开地点再抽营地和战斗。
	_set_role(visible_shop, AdventureEnums.BackType.SHOP)
	var neighbors := floor.get_adjacent_rooms(visible_shop.room_id)
	_shuffle(neighbors, rng)
	var altar := neighbors[0]
	var chest := neighbors[1]
	_set_role(altar, AdventureEnums.BackType.ALTAR)
	# 沿用宝箱原本的问号配额与存档格式。公开只翻面，不算侦查、访问或开启。
	_set_role(chest, AdventureEnums.BackType.MYSTERY)
	chest.room_type = AdventureEnums.RoomType.CHEST
	for room in [visible_shop, altar, chest]:
		room.content_revealed = true
	var available: Array[AdventureRoomState] = []
	for room in floor.rooms:
		if room not in [start, boss, visible_shop, altar, chest]:
			available.append(room)
	# 先从原配额中留出首领旁唯一的营地，再分配有路程限制的格子。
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
	_assign_fixed_content(floor)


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
			room.room_type = AdventureEnums.RoomType.MYSTERY


static func _assign_hidden_types(floor: AdventureFloorState, rng: RandomNumberGenerator) -> void:
	var mysteries: Array[AdventureRoomState] = []
	for room in floor.rooms:
		if room.room_type == AdventureEnums.RoomType.MYSTERY:
			mysteries.append(room)
	_shuffle(mysteries, rng)
	var hidden_shop: AdventureRoomState = mysteries.pop_back()
	hidden_shop.room_type = AdventureEnums.RoomType.SHOP
	# 受咒代价随地图锁定。查看商品、购买与重访均不重抽。
	hidden_shop.runtime_data["market_curse"] = AdventureCursePool.draw(EnemyCatalogRouter.chapter_for_floor(floor.floor_index), rng)
	for i in range(CHEST_COUNT - 1):
		mysteries[i].room_type = AdventureEnums.RoomType.CHEST


## 首次落脚才决定遭遇。只写移动草稿，保存成功后再发布地图和随机进度。
static func resolve_mystery(floor: AdventureFloorState, room: AdventureRoomState, streams: RunRandomStreams, band: PartyRunState.CorruptionBand) -> void:
	var rng := streams.get_stream(&"map_events")
	if not room.scouted:
		if rng.randi_range(1, 100) <= floor.battle_chance(band):
			floor.mystery_battle_chance = AdventureFloorState.MYSTERY_CHANCE_STEP
			room.room_type = AdventureEnums.RoomType.NORMAL_BATTLE
			room.content_id = "normal_chapter_%d_%s" % [floor.floor_index, room.room_id]
			var tier := AdventureEncounterContent.ordinary_tier(floor.normal_battle_victories)
			AdventureEncounterContent.freeze_room(floor, room, tier, streams.get_stream(&"enemies"))
			return
		floor.mystery_battle_chance = mini(100, floor.mystery_battle_chance + AdventureFloorState.MYSTERY_CHANCE_STEP)
	room.room_type = AdventureEnums.RoomType.EVENT
	var options := event_pool(floor, room)
	room.content_id = options[rng.randi_range(0, options.size() - 1)]
	if AdventureEventCurses.OFFERS.has(room.content_id):
		AdventureEventCurses.freeze(room, EnemyCatalogRouter.chapter_for_floor(floor.floor_index), rng)
	if room.content_id in ["supper", "nail"]:
		AdventureEncounterContent.freeze_room(floor, room, AdventureEnums.EncounterTier.STRONG, streams.get_stream(&"enemies"))


static func event_pool(floor: AdventureFloorState, room: AdventureRoomState) -> Array:
	var river := floor.floor_index == 0
	var pool := (AdventureContentCatalog.RIVER if river else AdventureContentCatalog.FORT).duplicate()
	pool.append("weaver" if river else "ward")
	if river and floor.danger >= AdventureDangerService.HARBOR_DANGER:
		pool.append("harbor")
	for other in floor.rooms:
		if other.room_type == AdventureEnums.RoomType.EVENT:
			pool.erase(other.content_id)
	# 全部走完后的可重复补给，不再次发放剧情奇物。
	if pool.is_empty():
		return ["case" if river else "litter"]
	if not river:
		var steps := AdventureHexGeometry.distance(Vector2i.ZERO, room.cell)
		var stage := 0 if steps <= 3 else (1 if steps <= 5 else (2 if steps <= 7 else (3 if steps <= 9 else 4)))
		for id in pool.duplicate():
			if FORT_STAGE.get(id, 3) == stage:
				pool.append(id)
	return pool


static func _assign_fixed_content(floor: AdventureFloorState) -> void:
	var camp_index := 0
	for room in floor.rooms:
		match room.room_type:
			AdventureEnums.RoomType.MYSTERY:
				room.content_id = "mystery"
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
