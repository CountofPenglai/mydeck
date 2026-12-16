extends FishPriestTideEffect
class_name LakeSpringEffect

## 只伤害中心格，随后复用引潮的逐格施水，空格也会施水。
func get_target_declaration(context: Dictionary = {}, targets: Array = []) -> Array[BattleUnitState]:
	var area: Array[Vector2i] = [targets[0]]
	return BattleHexLines.opponents(context.controller, context.user, area)


func play(context: Dictionary = {}, targets: Array = []) -> void:
	LakeWaveEffect.damage(context, get_target_declaration(context, targets), 1)
	super.play(context, targets)
