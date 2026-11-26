extends CardPlayCondition
class_name RangerMeleeRangedCondition

func _init() -> void:
	condition_name = "你本回合进行过近战攻击和远程攻击"

func can_pay(context: Dictionary = {}) -> bool:
	var user := _get_user(context)
	return user != null and user.ranger_state.melee_struck_this_turn and user.ranger_state.ranged_struck_this_turn
