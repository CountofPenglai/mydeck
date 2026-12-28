extends CardEffect
class_name LakeBlessEffect

## 每名同伴产生独立伤害区域，相交地格会重复受击。
func play(context: Dictionary = {}, _targets: Array = []) -> void:
	var c := context.controller as BattleController
	for ally in HighPriestRules.wet_allies(c, context.user):
		var targets := BattleHexLines.opponents(c, context.user, c.map_data.get_cells_in_range(ally.cell, 2))
		LakeWaveEffect.damage(context, targets, 4)
