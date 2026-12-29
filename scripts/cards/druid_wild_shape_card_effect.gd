extends CardEffect
class_name DruidWildShapeCardEffect


func play(context: Dictionary = {}, _targets: Array = []) -> void:
	var u: BattleUnitState = context.user
	if context.druid_orientation == CardEnums.DruidOrientation.INVERTED:
		context.controller.heal_unit(u, u, 8, "返生本能")
		u.draw_cards(1, context.controller.rng, context)
	else:
		u.gain_temporary_mana(2, context)
