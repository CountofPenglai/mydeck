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
static func advance(floor: AdventureFloorState, _excluded_tile_id: String, _rng: RandomNumberGenerator = null, amount := 1) -> Dictionary:
	var before: int = floor.danger
	floor.danger += maxi(0, amount)
	for threshold in THRESHOLDS:
		if before < threshold and threshold <= floor.danger:
			floor.curse_countdowns.append(2)
	if floor.floor_index == 0 and before < 18 and floor.danger >= 18:
		var harbor: AdventureRoomState
		for room in floor.rooms:
			if room.visited or room.content_revealed or not room.runtime_data.has("harbor_order"):
				continue
			if harbor == null or int(room.runtime_data.harbor_order) < int(harbor.runtime_data.harbor_order):
				harbor = room
		if harbor != null:
			harbor.content_id = "harbor"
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
