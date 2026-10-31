extends RefCounted
class_name ChapterOneEliteSelection

## 实际入场才抽取；每次重建候选池，先排除上一场，再固定消费一次敌人随机。
## 即使剩余一个候选也消费一次，与意图树的单候选规则不同。
const HISTORY_KEY := "chapter_one_last_entered_elite"
const POOL := [
	{"id": "kraken_elite", "enemies": ["kraken"]},
	{"id": "sunken_hunt_elite", "enemies": ["drowned_hunter", "sunken_anchor"]},
]

static func pick(pool: Array, last_id: StringName, rng: RandomNumberGenerator) -> Dictionary:
	var candidates: Array[Dictionary] = []
	for entry in pool:
		if str(entry.id) != String(last_id):
			candidates.append(entry.duplicate(true))
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.id) < str(b.id))
	if candidates.is_empty() or rng == null:
		return {}
	var roll := rng.randf()
	return candidates[mini(candidates.size() - 1, int(floor(roll * candidates.size())))]

static func is_pending(run: PartyRunState, room: AdventureRoomState) -> bool:
	return EnemyCatalogRouter.chapter_for_floor(run.floor_index) == 1 and room.room_type == AdventureEnums.RoomType.ELITE_BATTLE \
		and room.runtime_data.get("encounter_pending", false) == true and not room.runtime_data.has("encounter")
