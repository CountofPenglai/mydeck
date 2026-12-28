extends EquipmentEffect
class_name CeremonialSwordShieldEffect

## 剑盾提供可靠的防御入势；抽牌不再产生职业资源。
func on_switched_in(owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, _runtime: EquipmentRuntimeState, _context: Dictionary = {}) -> void:
	owner.gain_armor(5, _context)


func on_attacked(owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, _runtime: EquipmentRuntimeState, context: Dictionary = {}) -> void:
	var c := context.controller as BattleController
	var action := c.resolution_runner.get_action_root()
	var source := context.get("source") as BattleUnitState
	if action != null and source != null:
		var key := AttackDefenseStatus.attack_key(source, owner, context)
		action.collect_completion("shield:" + key, _finish.bind(c, owner, key))


func _finish(c: BattleController, owner: BattleUnitState, key: String) -> void:
	# 只检查这次攻击造成的实际生命损失，其他来源的失血不影响判断。
	if owner.is_alive() and not c.resolution_runner.get_action_root().damaging_attacks.has(key):
		WarriorStanceService.enter_stance(c, owner)
