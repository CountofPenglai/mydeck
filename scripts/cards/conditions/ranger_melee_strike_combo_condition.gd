extends CardPlayCondition
class_name RangerMeleeStrikeComboCondition


func _init() -> void:
	condition_name = "本回合你已使用近战配件进行过武器打击"


func can_pay(context: Dictionary = {}) -> bool:
	var user := _get_user(context)
	return user != null and user.is_ranger() and user.ranger_state.melee_struck_this_turn
