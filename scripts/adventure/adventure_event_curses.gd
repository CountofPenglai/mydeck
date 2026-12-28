extends RefCounted
class_name AdventureEventCurses

## 每章保留一次主动受咒的选择。
const OFFERS := {
	"weaver": {"option": "stitch", "count": 1},
	"ward": {"option": "receive", "count": 1},
}


const Terrain := preload("res://scripts/adventure/adventure_map_terrain.gd")


## 织妇住在起点三格内，圣杯病房优先选在堡垒内。两章都保留地图配额。
static func reserve(floor: AdventureFloorState, start: AdventureRoomState, rng: RandomNumberGenerator) -> Array[AdventureRoomState]:
	var events: Array[AdventureRoomState] = []
	var near_events: Array[AdventureRoomState] = []
	var neighbors: Array[AdventureRoomState] = []
	for room in floor.rooms:
		var near := AdventureHexGeometry.distance(start.cell, room.cell) <= 3
		if room.room_type == AdventureEnums.RoomType.EVENT:
			events.append(room)
			if near:
				near_events.append(room)
		elif near and room.back_type in [AdventureEnums.BackType.BATTLE, AdventureEnums.BackType.MYSTERY]:
			# 调换织妇位置时保留精英和营地的距离限制。
			neighbors.append(room)
	if floor.floor_index == 1:
		var wards := events.filter(func(r): return Terrain.region_at(floor, r.cell) == Terrain.Region.STRONGHOLD)
		if wards.is_empty():
			wards = events
		var ward: AdventureRoomState = wards[rng.randi_range(0, wards.size() - 1)]
		ward.content_id = "ward"
		freeze(ward, 2, rng)
		return [ward]
	if near_events.is_empty():
		var location := neighbors[rng.randi_range(0, neighbors.size() - 1)]
		var swap := events.pop_back() as AdventureRoomState
		swap.room_type = location.room_type
		swap.back_type = location.back_type
		location.room_type = AdventureEnums.RoomType.EVENT
		location.back_type = AdventureEnums.BackType.MYSTERY
		near_events.append(location)
		events.append(location)
	var first := near_events[rng.randi_range(0, near_events.size() - 1)]
	var chapter := EnemyCatalogRouter.chapter_for_floor(floor.floor_index)
	first.content_id = "weaver"
	freeze(first, chapter, rng)
	return [first]


static func freeze(room: AdventureRoomState, chapter: int, rng: RandomNumberGenerator) -> void:
	var offer: Dictionary = OFFERS[room.content_id]
	var ids := []
	for i in int(offer.count):
		ids.append(AdventureCursePool.draw(chapter, rng))
	room.runtime_data["event_curses"] = {offer.option: ids}


static func valid(room: Dictionary, chapter: int) -> bool:
	var offer: Dictionary = OFFERS.get(room.content_id, {})
	var record: Variant = room.runtime_data.get("event_curses")
	if offer.is_empty():
		return record == null
	if not record is Dictionary or record.size() != 1:
		return false
	var ids: Variant = record.get(offer.option)
	if not ids is Array or ids.size() != offer.count:
		return false
	for id in ids:
		if not id is String or not AdventureCursePool.is_ordinary(chapter, id):
			return false
	return true


static func _ids(room: AdventureRoomState, option: String) -> Array:
	if room == null or room.room_type != AdventureEnums.RoomType.EVENT:
		return []
	return room.runtime_data.get("event_curses", {}).get(option, [])


## 翻面与侦查是两个状态。直接进入再离开不解锁名称；未侦查时不向界面返回定义。
static func preview(room: AdventureRoomState, option: String) -> String:
	var ids := _ids(room, option)
	if ids.is_empty() or not room.content_revealed:
		return ""
	var text := PackedStringArray()
	text.append("接受后获得一张普通诅咒。")
	if room.scouted:
		for i in ids.size():
			var curse := CurseCatalog.find(ids[i])
			text.append("%d. %s之业　%s\n报　%s" % [i + 1, curse.display_name, curse.industry_description, curse.report_description])
	return "\n".join(text)


## 只在冒险草稿内向选定角色发放已锁定的诅咒。
static func grant(room: AdventureRoomState, option: String, hero: CharacterState, amount: int) -> String:
	var ids := _ids(room, option)
	if amount < 1 or amount > ids.size() or room.completed:
		return ""
	var names := PackedStringArray()
	for i in amount:
		var instance := hero.acquire_curse(CurseCatalog.find(ids[i]))
		if instance == null:
			return ""
		names.append(instance.get_display_name() + "之业")
	return "、".join(names)
