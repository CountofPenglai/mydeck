extends EnemyBasicStrikeEffect
class_name EnemyHookThrustEffect


func get_strike_motion() -> int:
	return BattleStrikeFeedback.Motion.THRUST if strike_motion == -1 else strike_motion

## 拉动以正数实际伤害为门槛；完整攻击后重新检查目标存活。
func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.get("controller") as BattleController
	var u := context.get("user") as BattleUnitState
	var card := context.get("card") as CardData
	if targets.size() == 1 and targets[0] is BattleObjectState:
		super.play(context, targets)
		return
	if c == null or u == null or targets.size() != 1 or not targets[0] is BattleUnitState:
		return
	c.resolution_runner.begin_attack_scope()
	var damage := c.perform_strike(u, targets[0], card, card.card_name, card.resolve_equipment_slot(context))
	c.resolution_runner.end_attack_scope()
	c.enqueue_effect(func():
		if damage > 0 and targets[0].is_alive():
			c.force_move_toward(targets[0], u.cell, 1, u), [], 0, "钩刺：打击后拉动")
