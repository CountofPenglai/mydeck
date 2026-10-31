extends EnemyBasicStrikeEffect
class_name HunterCutEffect

func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.get("controller") as BattleController
	var u := context.get("user") as BattleUnitState
	var card := context.get("card") as CardData
	if c == null or u == null or targets.size() != 1:
		return
	if targets[0] is BattleUnitState:
		c.perform_strike_with_modifier(u, targets[0], card, 3, card.card_name, card.resolve_equipment_slot(context))
	elif targets[0] is BattleObjectState:
		c.perform_object_strike_with_modifier(u, targets[0], card, 3, card.card_name, card.resolve_equipment_slot(context))
