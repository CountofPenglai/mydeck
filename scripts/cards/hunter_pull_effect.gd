extends EnemyBasicStrikeEffect
class_name HunterPullEffect

## 伤害不是牵引条件；在完整攻击后向当时的猎手位置拉动，仍逐格处理地表。
func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.get("controller") as BattleController
	var u := context.get("user") as BattleUnitState
	var card := context.get("card") as CardData
	if targets.size() == 1 and targets[0] is BattleObjectState:
		strike_target(context, targets[0], -2)
		return
	if c == null or u == null or targets.size() != 1 or not targets[0] is BattleUnitState:
		return
	var target: BattleUnitState = targets[0]
	c.resolution_runner.begin_attack_scope()
	c.perform_strike_with_modifier(u, target, card, -2, card.card_name, card.resolve_equipment_slot(context))
	c.resolution_runner.end_attack_scope()
	c.enqueue_effect(func():
		if target.is_alive() and u.is_alive():
			c.force_move_toward(target, u.cell, 2, u), [], 0, "牵引：打击后拉动")
