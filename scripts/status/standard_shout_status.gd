extends StatusEffect
class_name StandardShoutStatus

## 拾旗后的增减值独立于光环，持续到受益者或受罚者下个回合结束。
var end_turn := 0
var signum := 1


func _init() -> void:
	status_id = "standard_shout"
	display_name = "执旗呐喊"


func get_damage_bonus(_unit: BattleUnitState, _context: Dictionary = {}) -> int:
	return signum * stacks


func on_turn_end(unit: BattleUnitState, _context: Dictionary = {}) -> void:
	if unit.turn_serial >= end_turn:
		unit.remove_status(status_id)
