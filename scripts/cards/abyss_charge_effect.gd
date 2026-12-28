extends EnemyBasicStrikeEffect
class_name AbyssChargeEffect

## 只有首段点名。后续转向只读取上一段实际方向，即使原目标死亡也不再索敌。
func is_object_target_allowed(_context: Dictionary = {}, _target: BattleObjectState = null) -> bool:
	return false


func resolves_hostility_per_target() -> bool:
	return true


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	var plan := u.enemy_state.intent_plan
	var i := plan.move_step
	var step := plan.declarations[i]
	if i == 0 and plan.abyss_turn == 0:
		AbyssScaleRules.lock_turn(c, u, plan, targets[0])
	step.warning_origin = u.cell
	step.warning_direction = BattleHexGrid.direction_index(u.cell, targets[0].cell) if i == 0 else posmod(plan.declarations[i - 1].warning_direction + plan.abyss_turn, 6)
	var line := BattleHexCharge.trace(c, u, step.warning_direction, 6, u.cell, {"bonus": 4})
	c.consume_ranger_stealth_for_attack(u)
	BattleHexCharge.resolve(context, line, func(cells: Array[Vector2i], reef: bool):
		AbyssScaleRules.sink(c, u, cells)
		if reef:
			plan.followup_cancelled = true
			c.enqueue_effect(c.apply_damage.bind(u, u, 6, "撞礁", DamageContext.fixed_metadata({"collision_damage": true})), [], 0, "撞礁", context))
