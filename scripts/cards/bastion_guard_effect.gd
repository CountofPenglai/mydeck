extends EnemyBasicStrikeEffect
class_name BastionGuardEffect

## 打击结清后发放护甲，据守从当前护甲即时判断，不创建会过期的借机状态。
func play(context: Dictionary = {}, targets: Array = []) -> void:
	var wall: bool = context.card.card_id == CardIds.ENEMY_WALL_WATCH
	strike_target(context, targets[0], 3 if wall else 0)
	var c: BattleController = context.controller
	var u: BattleUnitState = context.user
	c.enqueue_effect(BastionSupportEffect.armor, [c, u, 1 if wall else 0, 4, context], 0, "盾卫叠甲", context)
