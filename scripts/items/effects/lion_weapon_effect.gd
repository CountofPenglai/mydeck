extends EquipmentEffect
class_name LionWeaponEffect

## 铁誓以当前架势决定攻守；攻击完成护甲在实际打击时取得资格，切出后仍兑现。
func get_damage_bonus(owner: BattleUnitState, _root: EquipmentData, component: EquipmentData, _runtime: EquipmentRuntimeState, context: Dictionary = {}) -> int:
	return 2 if (context.get("equipment") == component or (context.get("equipment") != null and WarriorTalentRules.dual_passives(owner))) and not WarriorStanceService.has_stance(owner) else 0

func get_damage_reduction(owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, _runtime: EquipmentRuntimeState, _context: Dictionary = {}) -> int:
	return 2 if WarriorStanceService.has_stance(owner) else 0

func reserve_strike(owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, _runtime: EquipmentRuntimeState, context: Dictionary) -> void:
	var c := context.get("controller") as BattleController
	if c == null or not WarriorStanceService.has_stance(owner):
		return
	var action := c.resolution_runner.get_action_root()
	if action != null:
		action.collect_completion("iron_oath:%d:%d" % [_runtime.get_instance_id(), int(context.attack_action_id)], Callable(owner, "gain_armor").bind(3, context))

func on_turn_start(owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, _runtime: EquipmentRuntimeState, context: Dictionary = {}) -> void:
	var c := context.get("controller") as BattleController
	if WarriorStanceService.begin_finisher(c, owner, context) != null:
		owner.mill_cards(2, context)
