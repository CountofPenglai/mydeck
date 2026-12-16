extends RefCounted
class_name AdventureDangerService

const THRESHOLDS := [6, 12, 18, 24]


static func bonus_percent(danger: int) -> int:
	if danger >= 24: return 60
	if danger >= 18: return 40
	if danger >= 12: return 20
	if danger >= 6: return 10
	return 0

## Caller persists this mutation together with the triggering travel/restock.
static func advance(floor: AdventureFloorState, excluded_tile_id: String, rng: RandomNumberGenerator = null, amount := 1) -> Dictionary:
	var before: int = floor.danger
	floor.danger += maxi(0, amount)
	for threshold in THRESHOLDS:
		if before < threshold and threshold <= floor.danger:
			floor.curse_countdowns.append(2)
	var marked: Array[String] = []
	for threshold in [6, 12]:
		if floor.danger < threshold or floor.triggered_thresholds.has(threshold):
			continue
		floor.triggered_thresholds.append(threshold)
		var candidates: Array[AdventureRoomState] = []
		for room in floor.rooms:
			if room == null or room.room_id == excluded_tile_id or room.content_revealed or room.visited or room.high_value_marked:
				continue
			if room.high_value and room.room_type != AdventureEnums.RoomType.BOSS_BATTLE:
				candidates.append(room)
		candidates.sort_custom(func(a: AdventureRoomState, b: AdventureRoomState): return a.room_id < b.room_id)
		if rng == null:
			rng = RunRandomStreams.create(floor.floor_seed).get_stream(&"map_events")
		var count := 1 if threshold == 6 else 2
		for i in range(mini(count, candidates.size())):
			var chosen: AdventureRoomState = candidates.pop_at(rng.randi_range(0, candidates.size() - 1))
			chosen.high_value_marked = true
			marked.append(chosen.room_id)
	return {"before": before, "after": floor.danger, "marked_ids": marked}


## 预测时只读首个到期项。升档新增的记录初值为 2，不会强化刚进格的这一战。
static func due(floor: AdventureFloorState) -> bool:
	return floor != null and not floor.curse_countdowns.is_empty() and floor.curse_countdowns[0] <= 1


static func countdown_text(floor: AdventureFloorState) -> String:
	if floor == null or floor.curse_countdowns.is_empty():
		return ""
	return "下一场战斗受到诅咒强化" if due(floor) else "诅咒逼近 · 2"


## 全部倒计时一起走，只兑现最早一条。首领和重新进入已锁定的战斗不调用此入口。
static func enter_battle(floor: AdventureFloorState) -> void:
	if floor == null or floor.curse_countdowns.is_empty():
		return
	for i in floor.curse_countdowns.size():
		floor.curse_countdowns[i] = maxi(0, floor.curse_countdowns[i] - 1)
	if floor.curse_countdowns[0] == 0:
		floor.curse_countdowns.remove_at(0)
