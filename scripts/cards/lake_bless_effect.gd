extends CardEffect
class_name LakeBlessEffect

## 每名同伴产生独立伤害区域，相交地格会重复受击。
const RADIUS := 2
const BASE_DAMAGE := 4


func play(context: Dictionary = {}, _targets: Array = []) -> void:
	var c := context.controller as BattleController
	for ally in HighPriestRules.wet_allies(c, context.user):
		var targets := BattleHexLines.opponents(c, context.user, c.map_data.get_cells_in_range(ally.cell, RADIUS))
		LakeWaveEffect.damage(context, targets, BASE_DAMAGE)
