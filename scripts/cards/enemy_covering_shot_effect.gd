extends EnemyBasicStrikeEffect
class_name EnemyCoveringShotEffect

## 只检查另一名存活友军邻接，不因多人邻接重复加值。
func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.get("controller") as BattleController
	var u := context.get("user") as BattleUnitState
	var card := context.get("card") as CardData
	if c == null or u == null or targets.size() != 1 or not (targets[0] is BattleUnitState or targets[0] is BattleObjectState):
		return
	var bonus := 2 if BattleCombatConditions.has_adjacent_ally(c, u, targets[0]) else 0
	strike_target(context, targets[0], bonus)
