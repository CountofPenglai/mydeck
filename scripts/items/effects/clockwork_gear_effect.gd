extends EquipmentEffect
class_name ClockworkGearEffect

# 以角色自身回合序号记账，备战槽跨回合和额外行动阶段都无需手动重置。
const ENTRY_TURN := "clockwork_entry_turn"
const REFUND_TURN := "clockwork_refund_turn"
const STARTUP_TURN := "clockwork_startup_turn"

func _own_turn(owner: BattleUnitState, context: Dictionary) -> bool:
	var c := context.get("controller") as BattleController
	return c != null and c.current_unit == owner

func get_damage_reduction(_owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, _runtime: EquipmentRuntimeState, _context: Dictionary = {}) -> int:
	return 1

func on_after_strike(owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, runtime: EquipmentRuntimeState, context: Dictionary = {}) -> void:
	if not _own_turn(owner, context) or runtime.get_counter(ENTRY_TURN, -1) == owner.turn_serial or WarriorStanceService.has_stance(owner):
		return
	if WarriorStanceService.enter_stance(context.get("controller"), owner, context):
		runtime.set_counter(ENTRY_TURN, owner.turn_serial)

func reserve_finisher(owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, runtime: EquipmentRuntimeState, scope: WarriorFinisherScope, context: Dictionary = {}) -> void:
	if not _own_turn(owner, context) or runtime.get_counter(REFUND_TURN, -1) == owner.turn_serial:
		return
	runtime.set_counter(REFUND_TURN, owner.turn_serial)
	scope.rewards.append(func():
		if owner.can_receive_pending_effects():
			owner.current_ap += 1)

func get_activated_actions(owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, runtime: EquipmentRuntimeState, context: Dictionary = {}) -> Array[Dictionary]:
	if str(context.get("phase", "battle")) == "deployment":
		return []
	return [{"action_id": "default", "label": "启动：终势，抽1张牌", "ap_cost": 0, "finisher": true, "enabled": _own_turn(owner, context) and WarriorStanceService.has_stance(owner) and runtime.get_counter(STARTUP_TURN, -1) != owner.turn_serial}]

func activate(owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, runtime: EquipmentRuntimeState, context: Dictionary = {}) -> bool:
	if not _own_turn(owner, context) or runtime.get_counter(STARTUP_TURN, -1) == owner.turn_serial:
		return false
	runtime.set_counter(STARTUP_TURN, owner.turn_serial)
	var c := context.get("controller") as BattleController
	owner.draw_cards(1, c.rng, context)
	return true

func get_runtime_summary(owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, runtime: EquipmentRuntimeState, _context: Dictionary = {}) -> String:
	return "本回合：入势%s／返AP%s／启动%s" % [_availability(runtime, ENTRY_TURN, owner), _availability(runtime, REFUND_TURN, owner), _availability(runtime, STARTUP_TURN, owner)]

func _availability(runtime: EquipmentRuntimeState, key: String, owner: BattleUnitState) -> String:
	return "已用" if runtime.get_counter(key, -1) == owner.turn_serial else "可用"
