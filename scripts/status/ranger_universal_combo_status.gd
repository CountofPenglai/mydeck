extends StatusEffect
class_name RangerUniversalComboStatus

## 只在下一次连击出牌提交时消耗，不能被一次普通支付或移动清掉。
func _init() -> void:
	status_id = "ranger_universal_combo"
	display_name = "无缝追击"
	stacks = 1


func on_turn_end(_unit: BattleUnitState, _context: Dictionary = {}) -> void:
	stacks = 0
