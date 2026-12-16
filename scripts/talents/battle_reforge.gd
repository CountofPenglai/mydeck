extends RefCounted
class_name BattleReforge

## 按当前武器实例及实际使用者计次，不要求持有者本人学过重铸。
static func weapon_id(u: BattleUnitState, effect: String) -> String:
	if u == null or u.character_state == null or u.character_state.weapon_equipment == null:
		return ""
	var state := u.character_state
	var id := str(state.equipment_instance_ids.get("weapon", ""))
	if id.is_empty() or state.equipment_adventure_modifiers.get(id, {}).get("reforge") != effect:
		return ""
	return id


static func _ready_in_turn(u: BattleUnitState, effect: String, spend: bool) -> bool:
	var id := weapon_id(u, effect)
	if id.is_empty() or u.battle_controller == null or u.battle_controller.current_unit != u or u.turn_serial <= 0:
		return false
	var key := "reforge_" + effect + "_" + id
	if u.battle_action_flags.get(key, -1) == u.turn_serial:
		return false
	if spend:
		u.battle_action_flags[key] = u.turn_serial
	return true


static func quick(u: BattleUnitState, card: CardData, context: Dictionary, spend := false) -> bool:
	if card == null or not card.is_attack_card() or card.effect == null or weapon_id(u, "quick").is_empty():
		return false
	if not card.effect.uses_weapon_target_geometry(context) and not card.effect.uses_strike:
		return false
	return _ready_in_turn(u, "quick", spend)


static func after_strike(u: BattleUnitState, context: Dictionary) -> void:
	# 双持两段共用一次打击通知。登记时锁定原目标，护卫按新打击重新检查。
	if not _ready_in_turn(u, "chain", true):
		return
	var target: Variant = context.get("original_target", context.get("target_object", context.get("target")))
	var slot := str(context.get("equipment_slot", ""))
	u.battle_controller.enqueue_trigger(Callable(BattleReforge, "_follow"), [u, target, slot, "chain", weapon_id(u, "chain")],
		BattleEffectPriority.BENEFIT, "连锋", context)


static func attacked(u: BattleUnitState, context: Dictionary) -> void:
	var id := weapon_id(u, "counter")
	if id.is_empty() or u.battle_controller == null:
		return
	var c := u.battle_controller
	var key := "reforge_counter_" + id
	var source := context.get("source") as BattleUnitState
	if source == null or source.faction == u.faction or u.battle_action_flags.get(key, -1) == c.battle_round:
		return
	if not c.can_basic_attack_target(u, source):
		return
	# 受击通知早于伤害。先占用本轮次数，等这次攻击和它的派生效果结算完再反击。
	u.battle_action_flags[key] = c.battle_round
	c.resolution_runner.enqueue_after_current_effect_queue(Callable(BattleReforge, "_follow"), [u, source, "", "counter", id], "反震")


static func _follow(u: BattleUnitState, target: Variant, slot: String, effect: String, id: String) -> void:
	var c := u.battle_controller
	if c == null or weapon_id(u, effect) != id or not c.can_basic_attack_target(u, target, u.cell, slot):
		return
	var label := str(AdventureReforge.NAMES[effect])
	if target is BattleUnitState:
		c.perform_strike(u, target, null, label, slot)
	elif target is BattleObjectState:
		c.perform_object_strike_with_modifier(u, target, null, 0, label, slot)
