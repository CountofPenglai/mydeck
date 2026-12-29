extends RefCounted
class_name AdventureRevealService

const RADIUS := 2


## 查明周边问号和固定地点，不在侦查时决定事件内容或推进随机序列。
static func targets(floor: AdventureFloorState) -> Array[String]:
	var ids: Array[String] = []
	if floor == null or floor.get_current_room() == null:
		return ids
	var origin := floor.get_current_room().cell
	for room in floor.rooms:
		if room.room_id == floor.current_room_id or room.completed or room.scouted or room.is_overrun():
			continue
		if AdventureHexGeometry.distance(origin, room.cell) > RADIUS or AdventureDangerService.will_overrun(floor, room):
			continue
		if room.visited:
			# 保留对已见过但未解决的钟楼和受咒事件补做侦查的机会。
			if room.content_id == "bell" or AdventureEventCurses.OFFERS.has(room.content_id):
				ids.append(room.room_id)
		elif room.room_type in [AdventureEnums.RoomType.CHEST, AdventureEnums.RoomType.MYSTERY] or (
			room.back_type == AdventureEnums.BackType.MYSTERY and room.room_type == AdventureEnums.RoomType.SHOP
		):
			ids.append(room.room_id)
	return ids


static func scout(run: PartyRunState) -> Array[String]:
	var ids := targets(run.floor_state)
	for id in ids:
		var room := run.floor_state.get_room(id)
		room.content_revealed = true
		room.scouted = true
	return ids


static func chest_count(floor: AdventureFloorState, hidden := false) -> int:
	var count := 0
	for room in floor.rooms:
		if room.room_type != AdventureEnums.RoomType.CHEST or room.is_overrun():
			continue
		if hidden and (room.content_revealed or AdventureDangerService.will_overrun(floor, room)):
			continue
		if hidden or room.completed:
			count += 1
	return count
