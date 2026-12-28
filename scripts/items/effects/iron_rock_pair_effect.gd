extends EquipmentEffect
class_name IronRockPairEffect

const REMAINING := "iron_burst_remaining"
const COMPLETED := "iron_burst_completed"
const SWITCH_USED := "iron_switch_used"

func on_switched_in(_owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, runtime: EquipmentRuntimeState, _context: Dictionary = {}) -> void:
	runtime.set_data("burst_action", 0)
	runtime.set_counter(REMAINING, 2)
	runtime.set_counter(COMPLETED, 0)
	runtime.set_flag(SWITCH_USED, false)

func on_switched_out(_owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, runtime: EquipmentRuntimeState, _context: Dictionary = {}) -> void:
	runtime.set_counter(REMAINING, 0)
	runtime.set_counter(COMPLETED, 0)
	runtime.set_flag(SWITCH_USED, true)

func reserve_strike(_owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, runtime: EquipmentRuntimeState, context: Dictionary) -> void:
	# 切入时的第一、第二次攻击分别获得加值。多段、范围命中及冲锋后的回旋共享行动编号。
	var id := int(context.attack_action_id)
	var same := int(runtime.get_data("burst_action", 0)) == id
	var boosted := same or runtime.get_counter(REMAINING) > 0
	if boosted and not same:
		runtime.set_data("burst_action", id)
		runtime.add_counter(REMAINING, -1)
		var c := context.controller as BattleController
		var action := c.resolution_runner.get_action_root()
		if action != null:
			action.collect_completion("burst:%s:%s" % [runtime.get_instance_id(), id], _complete.bind(runtime))
		else:
			_complete(runtime)
	var bursts: Dictionary = context.get("iron_bursts", {})
	bursts[runtime.get_instance_id()] = 3 if boosted else 0
	context["iron_bursts"] = bursts


func _complete(runtime: EquipmentRuntimeState) -> void:
	if not runtime.get_flag(SWITCH_USED):
		runtime.add_counter(COMPLETED, 1, 2)

func get_damage_bonus(owner: BattleUnitState, root: EquipmentData, _component: EquipmentData, runtime: EquipmentRuntimeState, context: Dictionary = {}) -> int:
	if context.get("equipment") == null or (context.get("equipment") != root and context.get("equipment") != root.paired_component and not WarriorTalentRules.dual_passives(owner)):
		return 0
	var bonus := int(context.get("iron_bursts", {}).get(runtime.get_instance_id(), 3 if runtime.get_counter(REMAINING) > 0 else 0))
	return bonus + (1 if WarriorStanceService.has_stance(owner) else 0)

func modify_attribute(owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, _runtime: EquipmentRuntimeState, attribute: String, current_value: int, _context: Dictionary = {}) -> int:
	return current_value + (2 if attribute == "agility" and WarriorStanceService.has_stance(owner) else 0)

func get_activated_actions(owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, runtime: EquipmentRuntimeState, context: Dictionary = {}) -> Array[Dictionary]:
	if str(context.get("phase", "battle")) == "deployment":
		return []
	var c := context.get("controller") as BattleController
	return [{"action_id": "default", "label": "启动：免费切换武器", "ap_cost": 0, "enabled": runtime.get_counter(COMPLETED) >= 2 and not runtime.get_flag(SWITCH_USED) and c != null and c.can_switch_prepared_weapon(owner)}]

func activate(owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, runtime: EquipmentRuntimeState, context: Dictionary = {}) -> bool:
	var c := context.get("controller") as BattleController
	if c == null or runtime.get_counter(COMPLETED) < 2 or runtime.get_flag(SWITCH_USED) or not c.can_switch_prepared_weapon(owner):
		return false
	runtime.set_flag(SWITCH_USED, true)
	return bool(c.switch_prepared_weapon(owner).success)

func get_runtime_summary(_owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, runtime: EquipmentRuntimeState, _context: Dictionary = {}) -> String:
	return "爆发剩余%d次；%s" % [runtime.get_counter(REMAINING), "免费切换已解锁" if runtime.get_counter(COMPLETED) >= 2 and not runtime.get_flag(SWITCH_USED) else "完成两次爆发后可免费切换"]
