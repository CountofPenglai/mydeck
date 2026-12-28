extends CardPlayCondition
class_name MovementSpentCondition


func _init() -> void:
	condition_name = "你已耗尽本回合的移动距离"


func can_pay(context: Dictionary = {}) -> bool:
	var u := _get_user(context)
	return u != null and u.battle_controller != null and u.remaining_movement(u.battle_controller.config) == 0
