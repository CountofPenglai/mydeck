extends RefCounted
class_name BastionCrossfire

## 以实际掉血者为索引。相同兵种也有各自的单位编号。查询只读，轮次变化使旧记录失效。
static func eligible(source: BattleUnitState, target: Variant) -> bool:
	return source != null and source.enemy_state != null and source.enemy_state.enemy_data.chapter == 2 \
		and target is BattleUnitState and target.faction != source.faction


static func stacks(c: BattleController, source: BattleUnitState, target: Variant) -> int:
	if not eligible(source, target) or target.crossfire_round != c.battle_round:
		return 0
	return mini(2, target.crossfire_sources.size() - int(target.crossfire_sources.has(source.unit_id)))


static func record(c: BattleController, source: BattleUnitState, target: BattleUnitState, actual: int) -> void:
	if actual <= 0 or not eligible(source, target):
		return
	if target.crossfire_round != c.battle_round:
		target.crossfire_round = c.battle_round
		target.crossfire_sources.clear()
	target.crossfire_sources[source.unit_id] = true
