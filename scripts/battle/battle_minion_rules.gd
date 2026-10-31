extends RefCounted
class_name BattleMinionRules

## 爪牙参与战斗与目标查询，但不阻塞胜利；所有者死亡行为由各自能力负责。
static func blocks_victory(target: Variant) -> bool:
	if target is BattleUnitState:
		return target.is_alive() and not target.combat_tags.has("minion")
	if target is BattleObjectState:
		return target.is_active() and target.combat_tags.has("enemy") and not target.combat_tags.has("minion")
	return false

static func is_hostile_object(target: BattleObjectState, faction: int) -> bool:
	return target != null and target.is_targetable() and target.owner_faction != faction \
		and (target.is_trap or target.combat_tags.has("enemy"))
