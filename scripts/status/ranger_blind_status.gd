extends StatusEffect
class_name RangerBlindStatus

@export_range(1, 12, 1) var maximum_range: int = 2
var remaining_turn_ends: int = 1


func _init() -> void:
	status_id = "ranger_blind"
	display_name = "致盲"


## 射程由 AttackComponentRules 在所有武器和高度修正完成后统一限制。
func on_turn_end(_unit: BattleUnitState, _context: Dictionary = {}) -> void:
	remaining_turn_ends -= 1
	if remaining_turn_ends <= 0:
		stacks = 0
