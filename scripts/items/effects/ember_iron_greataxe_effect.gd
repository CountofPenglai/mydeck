extends EquipmentEffect
class_name EmberIronGreataxeEffect

@export var maximum_embers := 6
const EMBERS := "embers"

func get_runtime_summary(_owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, runtime: EquipmentRuntimeState, _context: Dictionary = {}) -> String:
	return "余烬 %d/%d" % [runtime.get_counter(EMBERS), maximum_embers]

func on_card_discarded(_owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, runtime: EquipmentRuntimeState, _card: CardData, _context: Dictionary = {}) -> void:
	runtime.add_counter(EMBERS, 1, maximum_embers)

func reserve_finisher(owner: BattleUnitState, root: EquipmentData, _component: EquipmentData, runtime: EquipmentRuntimeState, scope: WarriorFinisherScope, context: Dictionary = {}) -> void:
	var spent := runtime.get_counter(EMBERS)
	runtime.set_counter(EMBERS, 0)
	if spent > 0:
		# 发动时保存来源武器的范围，不因后续切换而借用新武器范围。
		var radius := owner.get_attack_range()
		scope.additions.append(Callable(self, "_burst").bind(context.get("controller"), owner, root, radius, spent))

func _burst(c: BattleController, owner: BattleUnitState, root: EquipmentData, radius: int, spent: int) -> void:
	for target in c.get_units_by_filter(owner, BattleController.UnitFilter.OPPONENTS):
		if owner.get_range_distance_to(target, {"controller": c, "source_weapon": root}) > radius:
			continue
		c.apply_damage(owner, target, spent * 2, "余烬爆发", DamageContext.fixed_metadata({"source_equipment": root}))
