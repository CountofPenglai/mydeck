extends StatusEffect
class_name StunStatus


func _init() -> void:
	status_id = "stun"
	is_corruptible_counter = true
	display_name = "眩晕"


## 先补充回合 AP，再扣除眩晕；本次未能扣除的层数也同时清空。
func consume_at_turn_start(unit: BattleUnitState, controller: BattleController) -> void:
	if unit == null or stacks <= 0:
		return
	var consumed := stacks
	var ap_lost := mini(unit.current_ap, consumed)
	unit.current_ap -= ap_lost
	stacks = 0
	if controller != null:
		controller._emit_log("%s 因眩晕失去 %d 点 AP。" % [unit.get_display_name(), ap_lost])
