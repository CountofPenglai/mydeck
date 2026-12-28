extends CardPlayCondition
class_name WarriorArmorMomentumCondition

@export var requires_excess := false


func _init() -> void:
	condition_name = "具有护甲"


func can_pay(context: Dictionary = {}) -> bool:
	var user := _get_user(context)
	return user != null and user.get_armor_stacks() >= user.get_armor_limit() + int(requires_excess)


func get_description() -> String:
	return "你的护甲超过护甲上限" if requires_excess else "你的护甲达到护甲上限"
