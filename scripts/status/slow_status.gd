extends StatusEffect
class_name SlowStatus

## 只修正普通移动上限，已购买的疾跑距离单独保存。
func _init(amount := 1) -> void:
	status_id = "slow"
	display_name = "缓慢"
	is_corruptible_counter = true
	stacks = amount


func modify_move_distance(_unit: BattleUnitState, distance: int, _context: Dictionary = {}) -> int:
	return distance - stacks


func on_turn_end(_unit: BattleUnitState, _context: Dictionary = {}) -> void:
	add_stacks(-1)
