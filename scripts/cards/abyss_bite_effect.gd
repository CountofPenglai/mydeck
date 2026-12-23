extends EnemyBasicStrikeEffect

## 撕扯只牵引锁定的敌人。地表、碰撞和陷阱都可能让它停在打击范围外。
func is_object_target_allowed(_context: Dictionary = {}, _target: BattleObjectState = null) -> bool:
	return false


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	var t := targets[0] as BattleUnitState
	var distance := c.map_data.get_distance(u.cell, t.cell)
	if distance > 1:
		c.enqueue_effect(c.force_move_toward, [t, u.cell, mini(2, distance - 1), u], 0, "撕扯牵引", context)
	c.enqueue_effect(func():
		if u.is_alive() and t.is_alive() and t.is_deployed and c.map_data.get_distance(u.cell, t.cell) == 1:
			strike_target(context, t), [], 0, "撕扯啃咬", context)
