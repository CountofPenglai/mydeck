extends CardPlayCondition
class_name RangerConsumableComboCondition

func _init() -> void:
	condition_name = "你本回合使用过消耗品"

func can_pay(context: Dictionary = {}) -> bool:
	var user := _get_user(context)
	return user != null and user.ranger_state.used_consumable_this_turn
