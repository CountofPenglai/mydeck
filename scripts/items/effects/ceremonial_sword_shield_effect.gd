extends EquipmentEffect
class_name CeremonialSwordShieldEffect

## 剑盾提供可靠的防御入势；抽牌不再产生职业资源。
func on_switched_in(owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, _runtime: EquipmentRuntimeState, _context: Dictionary = {}) -> void:
	owner.add_status(BlockStatus.new())

func preserves_block_on_turn_start(_owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, _runtime: EquipmentRuntimeState, _context: Dictionary = {}) -> bool:
	return true

func on_block_spent(owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, _runtime: EquipmentRuntimeState, context: Dictionary = {}) -> void:
	WarriorStanceService.enter_stance(context.get("controller"), owner, context)
