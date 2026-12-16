extends RefCounted
class_name WarriorStanceService

## 只处理架势规则。作用域由行动根节点持有，不能依赖当前装备或全局正在终势标记。
static func has_stance(unit: BattleUnitState) -> bool:
	return unit != null and unit.get_status("warrior_stance") != null

static func enter_stance(controller: BattleController, unit: BattleUnitState, context: Dictionary = {}) -> bool:
	if unit == null or not unit.can_receive_pending_effects() or has_stance(unit):
		return false
	unit.add_status(WarriorStanceStatus.new())
	unit._notify_equipment_effects("on_stance_entered", [], unit._with_unit_context(context))
	if controller != null:
		controller._emit_log("%s 进入架势。" % unit.get_display_name())
	return true

static func end_stance(controller: BattleController, unit: BattleUnitState, context: Dictionary = {}) -> bool:
	if not has_stance(unit):
		return false
	unit.remove_status("warrior_stance")
	unit._notify_equipment_effects("on_stance_ended", [], unit._with_unit_context(context))
	if controller != null:
		controller._emit_log("%s 结束架势。" % unit.get_display_name())
	return true

static func begin_finisher(controller: BattleController, unit: BattleUnitState, context: Dictionary = {}) -> WarriorFinisherScope:
	if controller == null or not has_stance(unit):
		return null
	var root := controller.resolution_runner.get_action_root()
	if root == null:
		push_error("终势必须属于正式行动")
		return null
	var key := unit.get_instance_id()
	if root.finishers.has(key):
		return root.finishers[key]
	var scope := WarriorFinisherScope.new()
	scope.owner = unit
	scope.action_id = root.action_id
	scope.context = context.duplicate()
	root.finishers[key] = scope
	# 资格与费用快照属于发动事务；追加伤害及返AP均留到行动完成后执行。
	for entry in unit._get_equipment_effect_entries():
		var effect := entry.effect as EquipmentEffect
		effect.reserve_finisher(unit, entry.root, entry.component, entry.runtime, scope, context)
	return scope

static func lock_card_mode(context: CardPlayContext) -> void:
	if context.card.effect == null or not context.card.effect.has_finisher(context.to_dict()):
		return
	context.finisher_scope = begin_finisher(context.controller, context.user, context.to_dict())
	context.finisher_active = context.finisher_scope != null

static func finish_action(controller: BattleController, root: BattleActionRootState) -> bool:
	# 每一阶段可产生选择、子行动和死亡链；运行器排空后才再次调用这里。
	var pending: Array[WarriorFinisherScope] = []
	for scope: WarriorFinisherScope in root.finishers.values():
		if not scope.additions_started:
			scope.additions_started = true
			pending.append(scope)
	if not pending.is_empty():
		for scope in pending:
			for callback in scope.additions:
				controller.enqueue_effect(callback, [], 0, "终势追加", null, 0.0)
		return true
	for scope: WarriorFinisherScope in root.finishers.values():
		if not scope.ended:
			scope.ended = true
			controller.enqueue_effect(Callable(WarriorStanceService, "_finish_scope"), [controller, scope], 0, "终势结束", null, 0.0)
			return true
	return false

static func _finish_scope(controller: BattleController, scope: WarriorFinisherScope) -> void:
	end_stance(controller, scope.owner, scope.context)
	BattleTalentRules.collect(scope.owner, ["wrath"])
	for reward in scope.rewards:
		controller.enqueue_effect(reward, [], 0, "终势完成收益", null, 0.0)
