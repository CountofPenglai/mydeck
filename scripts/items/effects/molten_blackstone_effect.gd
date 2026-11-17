extends EquipmentEffect
class_name MoltenBlackstoneEffect

const TIDES := "tides"
const LAST_ATTACK := "tide_last_attack"

func get_damage_reduction(owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, _runtime: EquipmentRuntimeState, _context: Dictionary = {}) -> int:
	return 1 + (1 if WarriorStanceService.has_stance(owner) else 0)

func get_threat_level_bonus(owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, _runtime: EquipmentRuntimeState) -> int:
	return 1 if WarriorStanceService.has_stance(owner) else 0

func preserves_block_on_turn_start(owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, _runtime: EquipmentRuntimeState, _context: Dictionary = {}) -> bool:
	return WarriorStanceService.has_stance(owner)

func on_attacked(_owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, runtime: EquipmentRuntimeState, context: Dictionary = {}) -> void:
	var id := int(context.get("attack_action_id", 0))
	if runtime.get_data(LAST_ATTACK) == id:
		return
	runtime.set_data(LAST_ATTACK, id)
	runtime.add_counter(TIDES, 1, 3)

func on_switched_out(owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, runtime: EquipmentRuntimeState, context: Dictionary = {}) -> void:
	var count := runtime.get_counter(TIDES)
	runtime.set_counter(TIDES, 0)
	var receiver := context.get("switch_result", {}).get("new_equipment") as EquipmentData
	if count <= 0 or receiver == null or owner.character_state.weapon_equipment != receiver:
		return
	var buff := EquipmentTideBuff.new()
	buff.apply(receiver, count)
	owner.get_equipment_runtime_state(receiver).set_data("tide_buff", buff)

func get_runtime_summary(_owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, runtime: EquipmentRuntimeState, _context: Dictionary = {}) -> String:
	return "潮汐 %d/3" % runtime.get_counter(TIDES)
