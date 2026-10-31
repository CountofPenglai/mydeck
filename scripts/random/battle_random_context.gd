extends RefCounted
class_name BattleRandomContext

## 战斗持有整局序列的工作副本；只有冒险结果事务可以发布最终游标。
## 同场重开恢复开战快照，不修改已提交的整局随机状态。
var _rng := RandomNumberGenerator.new()

static func is_valid_snapshot(value: Variant) -> bool:
	return value is Dictionary and value.size() == 2 \
		and RunRandomStreams.is_int_string(value.get("seed")) \
		and RunRandomStreams.is_int_string(value.get("state"))

static func capture(rng: RandomNumberGenerator) -> Dictionary:
	return {"seed": str(rng.seed), "state": str(rng.state)}

static func from_snapshot(snapshot: Dictionary) -> BattleRandomContext:
	if not is_valid_snapshot(snapshot):
		return null
	var result := BattleRandomContext.new()
	result._rng.seed = int(snapshot.seed)
	result._rng.state = int(snapshot.state)
	return result

func get_rng() -> RandomNumberGenerator:
	return _rng

func to_snapshot() -> Dictionary:
	return capture(_rng)
