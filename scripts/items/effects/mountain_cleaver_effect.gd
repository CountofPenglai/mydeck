extends EquipmentEffect
class_name MountainCleaverEffect

const STARTUP_USED := "mountain_startup_used"

func get_damage_bonus(owner: BattleUnitState, _root: EquipmentData, component: EquipmentData, _runtime: EquipmentRuntimeState, context: Dictionary = {}) -> int:
	return 3 if (context.get("equipment") == component or (context.get("equipment") != null and WarriorTalentRules.dual_passives(owner))) and WarriorStanceService.has_stance(owner) else 0

func modify_incoming_damage(owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, _runtime: EquipmentRuntimeState, damage: DamageContext) -> void:
	if WarriorStanceService.has_stance(owner) and not damage.prevented and damage.amount > 0:
		damage.amount += 2

func on_switched_in(_owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, runtime: EquipmentRuntimeState, _context: Dictionary = {}) -> void:
	runtime.set_flag(STARTUP_USED, false)

func get_activated_actions(owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, runtime: EquipmentRuntimeState, context: Dictionary = {}) -> Array[Dictionary]:
	if str(context.get("phase", "battle")) == "deployment":
		return []
	return [{"action_id": "default", "label": "启动：终势，武器打击", "ap_cost": 0, "requires_target": true, "finisher": true, "enabled": WarriorStanceService.has_stance(owner) and not runtime.get_flag(STARTUP_USED)}]

func activate(owner: BattleUnitState, root: EquipmentData, _component: EquipmentData, runtime: EquipmentRuntimeState, context: Dictionary = {}) -> bool:
	var c := context.get("controller") as BattleController
	var target: Variant = context.get("target")
	if c == null or target == null or runtime.get_flag(STARTUP_USED):
		return false
	runtime.set_flag(STARTUP_USED, true)
	if target is BattleObjectState:
		c.perform_object_strike_with_modifier(owner, target, root, 0, "砍山刀启动")
	else:
		c.perform_strike(owner, target, root, "砍山刀启动")
	return true

func get_runtime_summary(owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, runtime: EquipmentRuntimeState, _context: Dictionary = {}) -> String:
	if runtime.get_flag(STARTUP_USED):
		return "已发动。再次切入后可用。"
	return "可发动终势。" if owner != null and WarriorStanceService.has_stance(owner) else "进入架势后可发动终势。"
