extends StatusEffect
class_name ScaleWardStatus

## 鳞化之业的短期减伤与跨战斗的鳞化之报独立。
func _init() -> void:
	status_id = "scale_ward"
	display_name = "鳞化"
	stacks = 3


func get_damage_reduction(_unit: BattleUnitState, _context: Dictionary = {}) -> int:
	return stacks


func on_turn_start(_unit: BattleUnitState, _context: Dictionary = {}) -> void:
	stacks = 0
