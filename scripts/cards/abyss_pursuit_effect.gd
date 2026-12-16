extends EnemyBasicStrikeEffect
class_name AbyssPursuitEffect

## 两种短突进共用逐格路径。饕餮已发动后才有反噬，在死亡保护结算完成后读取结果。
func validates_target_geometry(_context: Dictionary = {}) -> bool:
	return true


func is_object_target_allowed(_context: Dictionary = {}, _target: BattleObjectState = null) -> bool:
	return false


func _path(context: Dictionary, t: BattleUnitState) -> Array[Vector2i]:
	var u := context.user as BattleUnitState
	return BattleApproachPath.adjacent(context.controller, u, context.get("targeting_origin", u.cell), t.cell, context.card.card_range - 1)


func are_targets_valid(context: Dictionary = {}, targets: Array = [], _write_log: bool = true) -> bool:
	if targets.size() != 1 or not targets[0] is BattleUnitState or not targets[0].is_deployed or targets[0].faction == context.user.faction:
		return false
	return not _path(context, targets[0]).is_empty()


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	var t := targets[0] as BattleUnitState
	var feast: bool = context.card.card_id == CardIds.ENEMY_ABYSS_GLUTTONY
	var motion := BattleCardPathMovement.execute(c, u, _path(context, t), context.card.card_name)
	var hit := {"valid": false}
	c.enqueue_effect(func():
		if motion.reached and ChargeMovementRules.can_strike_from(context, t, u.cell):
			hit.valid = GuardStatus.receiver(c, u, t, true) == t
			strike_target(context, t)
			# 打击本身已致命时，交给本次死亡检查。坚韧救回的目标不再二次斩杀。
			hit.valid = hit.valid and t.is_alive()
		else:
			u.enemy_state.intent_plan.followup_cancelled = true, [], 0, "突进打击", context)
	if not feast:
		return
	c.enqueue_effect(func():
		if hit.valid and not c.is_hostile_action_cancelled(u, t) and t.is_alive() and t.get_current_health() * 4 <= t.get_max_health():
			BattleDeathService.request_execution(c, u, t, {"source_card": context.card, "label": "饕餮斩杀"}), [], 0, "饕餮斩杀", context)
	c.enqueue_effect(func():
		if not t.is_death_confirmed() and u.is_alive():
			c.lose_life(u, u, 15, "饕餮反噬"), [], 0, "饕餮反噬", context)
