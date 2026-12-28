extends CardEffect
class_name FishGuardBashEffect

## 先对同一扇形造成伤害和击退，最后向包括空格在内的区域施水。
func play(context: Dictionary = {}, _targets: Array = []) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	var area: Array[Vector2i] = FishFormationRules.spray(c, u, u.cell).area
	var targets := BattleHexLines.opponents(c, u, area)
	LakeWaveEffect.damage(context, targets, 3)
	for t in targets:
		if not c.is_hostile_action_cancelled(u, t):
			c.enqueue_effect(c.force_move_away, [t, u.cell, 1, u], 0, "喷涌击退", context)
	FishPriestTideEffect.flood(context, area)
