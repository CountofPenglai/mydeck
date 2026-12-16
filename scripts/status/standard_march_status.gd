extends StatusEffect
class_name StandardMarchStatus

## 按受益者本人的回合计时，离开军旗范围不提前失效。
var end_turn := 0


func _init() -> void:
	status_id = "standard_march"
	display_name = "协同推进"


func modify_move_distance_per_ap(_unit: BattleUnitState, current_distance: int, _context: Dictionary = {}) -> int:
	return current_distance + 1


func on_turn_end(unit: BattleUnitState, _context: Dictionary = {}) -> void:
	if unit.turn_serial >= end_turn:
		unit.remove_status(status_id)
