extends RefCounted
class_name AdventureEventCurses

## 复用现有交易作为占位。遗骨只有一份任务物品，另外两种交易各放两格。
const LAYOUT := ["adventurer_remains", "the_fall", "the_fall", "creation_ascetic", "creation_ascetic"]
const OFFERS := {
	"adventurer_remains": {"option": "take_remains", "count": 1},
	"the_fall": {"option": "accept_fall", "count": 2},
	"creation_ascetic": {"option": "remove_card", "count": 2},
}


## 在写入遭遇和营地数据之前保证起点三格内有事件。必要时只交换两个格的类型，保留全图配额。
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
		elif near and room.back_type in [AdventureEnums.BackType.BATTLE, AdventureEnums.BackType.MYSTERY, AdventureEnums.BackType.CAMP, AdventureEnums.BackType.ELITE]:
			neighbors.append(room)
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
	events.erase(first)
	AdventureContentAllocator._shuffle(events, rng)
	events.resize(LAYOUT.size() - 1)
	events.push_front(first)
	var ids := LAYOUT.duplicate()
	AdventureContentAllocator._shuffle(ids, rng)
	var chapter := EnemyCatalogRouter.chapter_for_floor(floor.floor_index)
	for i in events.size():
		events[i].content_id = ids[i]
		freeze(events[i], chapter, rng)
	return events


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
	if option == "remove_card":
		text.append("每移除一张牌，按顺序获得一张诅咒，最多两张。")
	elif option == "take_remains":
		text.append("掷出 5 或 6 时获得一张诅咒。")
	else:
		text.append("接受后获得两张诅咒。")
	if room.scouted:
		for i in ids.size():
			var curse := CurseCatalog.find(ids[i])
			text.append("%d. %s之业　%s\n报　%s" % [i + 1, curse.display_name, curse.industry_description, curse.report_description])
	return "\n".join(text)


## 只在冒险草稿内应用交易。苦修移除一张时只取第一份，允许两份同名。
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
