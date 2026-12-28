extends FishPriestTideEffect
class_name LakeSpringEffect

## 涡流先铺水，待地表及派生结清再伤害，中心单位不被牵引。
func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.controller as BattleController
	var area := c.map_data.get_cells_in_range(targets[0], 2)
	flood(context, area)
	c.enqueue_effect(_whirlpool, [context, area, targets[0]], 0, "涡流", context)


func _whirlpool(context: Dictionary, area: Array[Vector2i], center: Vector2i) -> void:
	var c := context.controller as BattleController
	var victims := BattleHexLines.opponents(c, context.user, area)
	damage_and_pull(context, victims, center)


func damage_and_pull(context: Dictionary, victims: Array[BattleUnitState], center: Vector2i) -> void:
	var c := context.controller as BattleController
	LakeWaveEffect.damage(context, victims, 3)
	for t in victims:
		if t.cell != center and not c.is_hostile_action_cancelled(context.user, t):
			c.enqueue_effect(c.force_move_toward, [t, center, 1, context.user], 0, "涡流牵引", context)
