extends CardEffect
class_name ArrowVolleyEffect

const COUNT := 3
const DAMAGE := 5


func can_play(context: Dictionary = {}) -> bool:
	return AttackComponentRules.has_ranged_attachment(context.get("user"))


func get_fixed_equipment_slot(_context: Dictionary = {}) -> String:
	return "paired"


func spell_mode(_context: Dictionary) -> int:
	return CardEnums.AttackMode.RANGED


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c: BattleController = context.controller
	var u: BattleUnitState = context.user
	var metadata := AttackComponentRules.thrown_attack_metadata({"fixed_damage": true, "source_card": context.card})
	c.consume_ranger_stealth_for_attack(u, 0.0, context)
	u.remove_status("recoil_reach")
	for i in COUNT:
		c.enqueue_effect(c.apply_damage, [u, targets[0], DAMAGE, "连珠箭", metadata], effect_priority, "连珠箭", context)
