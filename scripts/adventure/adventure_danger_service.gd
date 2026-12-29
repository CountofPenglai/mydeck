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


## Caller persists this mutation together with the triggering travel/restock.
static func advance(floor: AdventureFloorState, _excluded_tile_id: String, _rng: RandomNumberGenerator = null, amount := 1) -> Dictionary:
	var before: int = floor.danger
	floor.danger += maxi(0, amount)
	for threshold in THRESHOLDS:
		if before < threshold and threshold <= floor.danger:
			floor.curse_countdowns.append(2)
	return {"before": before, "after": floor.danger, "revealed_chests": []}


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
