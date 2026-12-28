extends RefCounted
class_name AdventureRevealService

## 只读预览和正式侦查共用同一份排序。等距时按稳定房间编号裁决。
static func targets(floor: AdventureFloorState, count := 1) -> Array[String]:
	var ids: Array[String] = []
	if floor == null or floor.get_current_room() == null:
		return ids
	var origin := floor.get_current_room().cell
	var chests: Array[AdventureRoomState] = []
	for room in floor.rooms:
		if room.completed or room.scouted:
			continue
		if room.room_type == AdventureEnums.RoomType.CHEST and not room.content_revealed:
			chests.append(room)
		elif room.room_type == AdventureEnums.RoomType.EVENT and (
			room.content_id == "bell" or AdventureEventCurses.OFFERS.has(room.content_id)
		) and AdventureHexGeometry.distance(origin, room.cell) <= 2:
			ids.append(room.room_id)
	chests.sort_custom(func(a: AdventureRoomState, b: AdventureRoomState):
		var da := AdventureHexGeometry.distance(origin, a.cell)
		var db := AdventureHexGeometry.distance(origin, b.cell)
		return a.room_id < b.room_id if da == db else da < db
	)
	for i in mini(count, chests.size()):
		ids.append(chests[i].room_id)
	return ids


static func scout(run: PartyRunState, count := 1) -> Array[String]:
	var ids := targets(run.floor_state, count)
	for id in ids:
		var room := run.floor_state.get_room(id)
		room.content_revealed = true
		room.scouted = true
		if room.content_id == "bell":
			ChapterEvents.prepare(run, room)
	return ids


static func chest_count(floor: AdventureFloorState, hidden := false) -> int:
	var count := 0
	for room in floor.rooms:
		if room.room_type == AdventureEnums.RoomType.CHEST and (not room.content_revealed if hidden else room.completed):
			count += 1
	return count
