extends CardPlayCondition
class_name PayAPCondition

@export_range(0, 99, 1) var amount: int = 1


func _init() -> void:
	condition_name = "支付 AP"


# 特殊打出按实际条件计费，与地形附加费合并校验、一次支付。
static func total(user: BattleUnitState, card: CardData, mode: int) -> int:
	if card == null or WarriorTalentRules.veteran(user, mode):
		return 0
	var cost := 0
	for condition in card.get_special_conditions(mode):
		if condition is PayAPCondition:
			cost += condition.amount
	return cost


func can_pay(context: Dictionary = {}) -> bool:
	var user := _get_user(context)
	return WarriorTalentRules.veteran(user, int(context.get("play_mode", -1))) or WarriorTalentRules.affordable(user, amount)


func pay(context: Dictionary = {}) -> bool:
	if context.get("ap_conditions_settled", false):
		return true
	if not can_pay(context):
		return false

	var user := _get_user(context)
	if WarriorTalentRules.veteran(user, int(context.get("play_mode", -1))):
		return true
	if not WarriorTalentRules.pay(user, amount):
		return false

	var controller := _get_controller(context)
	if controller != null:
		controller._emit_log("%s 支付 %d AP。" % [user.get_display_name(), amount])
	return true


func get_description() -> String:
	return "支付 %d AP" % amount
