extends StatusEffect
class_name BlockStatus

## 殉道只共享开战授予的第一层。消耗、清除和回合开始均遵循普通抵挡。
var shared := false


static func adjacent_owner(target: BattleUnitState, spent: Dictionary = {}) -> BattleUnitState:
	if target.battle_controller == null or target.faction != BattleUnitState.Faction.ENEMY:
		return null
	for ally in target.battle_controller.enemy_units:
		if ally == target or not ally.is_deployed or not ally.is_alive() or spent.has(ally):
			continue
		var block := ally.get_status("block") as BlockStatus
		if block != null and block.shared and block.stacks > 0 and target.cell_distance_to(ally) == 1:
			return ally
	return null


func _init() -> void:
	trigger_priorities = {"on_turn_start": BattleEffectPriority.PENALTY, "on_turn_end": BattleEffectPriority.PENALTY}
	status_id = "block"
	display_name = "抵挡"
	effect_priority = 100


func on_before_damage(unit: BattleUnitState, damage_context: DamageContext) -> void:
	if unit == null or damage_context == null or stacks <= 0 or damage_context.prevented:
		return

	shared = false
	damage_context.prevent(self)
	stacks = maxi(0, stacks - 1)
	unit.record_block_lost()
	unit.notify_equipment_block_spent({"controller": damage_context.controller, "damage_context": damage_context})

	var controller = damage_context.controller
	if controller != null and controller.has_method("_emit_log"):
		if damage_context.target != null and damage_context.target != unit:
			controller._emit_log("%s 以殉道替 %s 抵挡了伤害。" % [unit.get_display_name(), damage_context.target.get_display_name()])
		else:
			controller._emit_log("%s 抵挡了伤害。" % unit.get_display_name())

	if controller != null and controller.has_method("queue_unit_status_event"):
		controller.queue_unit_status_event("on_block_spent", unit, damage_context)


func on_turn_start(unit: BattleUnitState, _context: Dictionary = {}) -> void:
	if unit != null and stacks > 0:
		var controller = _context.get("controller")
		if controller != null and controller.has_method("_emit_log"):
			controller._emit_log("%s 失去所有抵挡。" % unit.get_display_name())
		unit.record_block_lost()
	shared = false
	stacks = 0
