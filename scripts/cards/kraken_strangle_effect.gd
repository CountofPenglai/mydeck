extends EnemyBasicStrikeEffect
class_name KrakenStrangleEffect

## 腕足邻接在打击前重验；多个腕足只提供一次+3。
func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.get("controller") as BattleController
	var u := context.get("user") as BattleUnitState
	var card := context.get("card") as CardData
	if c == null or u == null or targets.size() != 1:
		return
	var bonus := 0
	for arm in BattleAttackCoverage.arms(c, u):
		if c.map_data.get_distance(arm.cell, targets[0].cell) <= 1:
			bonus = 3
			break
	if targets[0] is BattleUnitState:
		c.perform_strike_with_modifier(u, targets[0], card, bonus, card.card_name, card.resolve_equipment_slot(context))
	elif targets[0] is BattleObjectState:
		c.perform_object_strike_with_modifier(u, targets[0], card, bonus, card.card_name, card.resolve_equipment_slot(context))
