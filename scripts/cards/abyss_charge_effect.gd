extends EnemyBasicStrikeEffect
class_name AbyssChargeEffect

## 点名只锁人。发动时计算方向，穿过单位后仍继续冲到边界、礁石或第六格。
func is_object_target_allowed(_context: Dictionary = {}, _target: BattleObjectState = null) -> bool:
	return false


func is_unit_target_allowed(context: Dictionary = {}, target: BattleUnitState = null) -> bool:
	return target != null and target.is_deployed and target.faction != context.user.faction


func resolves_hostility_per_target() -> bool:
	return true


func get_target_declaration(context: Dictionary = {}, targets: Array = []) -> Array[BattleUnitState]:
	if targets.size() != 1:
		return []
	var line := BattleHexCharge.towards(context.controller, context.user, targets[0], 6)
	return BattleHexLines.opponents(context.controller, context.user, line.cells)


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	var line := BattleHexCharge.towards(c, u, targets[0], 6)
	var label: String = context.card.card_name
	c.consume_ranger_stealth_for_attack(u)
	var step := u.enemy_state.intent_plan.pending_declaration
	if step != null:
		step.warning_origin = u.cell
	BattleHexCharge.execute(c, u, line, label, func(cells: Array[Vector2i], reef: bool):
		for t in BattleHexLines.opponents(c, u, cells):
			c.enqueue_effect(c.perform_strike_with_options.bind(u, t, context.card, 4, 1.0, label, "weapon", {"area_strike": true}), [], 0, "冲锋打击", context)
		if reef:
			u.enemy_state.intent_plan.followup_cancelled = true
			c.enqueue_effect(c.apply_damage.bind(u, u, 6, "撞礁", DamageContext.fixed_metadata({"collision_damage": true})), [], 0, "撞礁", context))
