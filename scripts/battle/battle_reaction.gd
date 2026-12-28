extends RefCounted
class_name BattleReaction

## 按正在行动的角色和其自身回合计次。合围处决交棒后，卫士的行动不会覆盖军士长已触发的记录。
const COUNTER := &"counter_turn"
const OPPORTUNITY := &"opportunity_turn"


static func available(c: BattleController, unit: BattleUnitState, kind: StringName) -> bool:
	var uses: Dictionary = unit.battle_action_flags.get(kind, {})
	return uses.get(_actor(c), -1) != c.active_turn_serial


static func _actor(c: BattleController) -> int:
	return c.current_unit.unit_id if c.current_unit != null else -1


static func claim(c: BattleController, unit: BattleUnitState, kind: StringName) -> bool:
	if not available(c, unit, kind):
		return false
	var uses: Dictionary = unit.battle_action_flags.get_or_add(kind, {})
	uses[_actor(c)] = c.active_turn_serial
	return true


## 只在真正出手时计次。派生反击同样携带标记，不能再引出反击。
static func counter(c: BattleController, unit: BattleUnitState, attacker: BattleUnitState, label: String, slot := "", options := {}) -> bool:
	if not c.can_basic_attack_target(unit, attacker, unit.cell, slot) or not claim(c, unit, COUNTER):
		return false
	c.perform_strike_with_options(unit, attacker, null, 0, 1.0, label, slot, options.merged({"counterattack": true}))
	return true
