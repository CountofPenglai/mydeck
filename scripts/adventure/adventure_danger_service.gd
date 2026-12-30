extends RefCounted
class_name AdventureDangerService

const THRESHOLDS := [4, 8, 12, 16]
const BONUSES := [10, 20, 40, 60]
const HARBOR_DANGER := 8
const LIMIT := 16
const OVERRUN_GOLD := 5


static func bonus_percent(danger: int) -> int:
	for i in range(THRESHOLDS.size() - 1, -1, -1):
		if danger >= THRESHOLDS[i]:
			return BONUSES[i]
	return 0


static func arrival_danger(floor: AdventureFloorState, room: AdventureRoomState) -> int:
	return floor.danger + int(not room.visited)


## 以落脚后的危险度判断。侦查只揭示信息，不等同于访问。
static func will_overrun(floor: AdventureFloorState, room: AdventureRoomState) -> bool:
	return floor != null and not room.visited and arrival_danger(floor, room) > LIMIT \
		and room.room_type not in [AdventureEnums.RoomType.SHELTER, AdventureEnums.RoomType.BOSS_BATTLE]


## 随移动、补货或事件事务一起提交。仅跨档时消费敌人序列，升档当格的战斗也受影响。
static func advance(floor: AdventureFloorState, rng: RandomNumberGenerator, amount := 1) -> Dictionary:
	var before := floor.danger
	floor.danger += maxi(0, amount)
	for threshold in THRESHOLDS:
		if before < threshold and threshold <= floor.danger:
			var chapter := EnemyCatalogRouter.chapter_for_floor(floor.floor_index)
			floor.danger_curses.append(AdventureCursePool.draw(chapter, rng, false, floor.danger_curses))
	return {"before": before, "after": floor.danger}


static func curse_count(danger: int) -> int:
	var count := 0
	for threshold in THRESHOLDS:
		if danger >= threshold:
			count += 1
	return count


static func gains_curse(floor: AdventureFloorState, predicted: int) -> bool:
	return curse_count(predicted) > floor.danger_curses.size()


static func curse_text(floor: AdventureFloorState) -> String:
	var names := PackedStringArray()
	for id in floor.danger_curses:
		names.append(CurseCatalog.find(id).display_name)
	return "、".join(names)
