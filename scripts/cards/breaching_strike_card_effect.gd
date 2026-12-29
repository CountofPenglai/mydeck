extends CardEffect
class_name BreachingStrikeCardEffect


func _init() -> void:
	uses_strike = true


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c: BattleController = context.controller
	var u: BattleUnitState = context.user
	var t: BattleUnitState = targets[0]
	c.perform_unit_strike_with_after_effects(u, t, context.card, "凿阵一击",
		context.get("equipment_slot", ""), _expose.bind(c, u, t))


func _expose(c: BattleController, u: BattleUnitState, target: BattleUnitState) -> void:
	if target.is_alive():
		BreachStatus.expose(target, u, c.map_data.cell_to_map(u.cell) - c.map_data.cell_to_map(target.cell))
