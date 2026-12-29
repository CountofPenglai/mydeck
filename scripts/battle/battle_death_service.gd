extends RefCounted
class_name BattleDeathService

## 战斗实例持有待死亡记录。生命为0只是候选，完成根事件后才共同确认死亡。
var pending: Dictionary = {}
var scheduled_scopes: Dictionary = {}

static func mark_pending(controller: BattleController, source: BattleUnitState, target: BattleUnitState, context: Dictionary = {}) -> void:
	if target == null or target.get_current_health() > 0 or target.is_death_confirmed():
		return
	var service := controller.death_service
	if not target.pending_death_context.is_empty():
		return
	var event := context.duplicate()
	event["source"] = source
	event["target"] = target
	target.pending_death_context = event
	service.pending[target.get_instance_id()] = target
	var runner := controller.resolution_runner
	var tree := runner.trigger_dispatcher.tree
	var parent := runner.trigger_dispatcher.parent_entry_id()
	var scope_id := int(tree.entries[parent].death_scope_id) if tree.entries.has(parent) else 0
	target.pending_death_context["death_scope_id"] = scope_id
	if service.scheduled_scopes.has(scope_id):
		return
	service.scheduled_scopes[scope_id] = true
	if scope_id > 0 and tree.batches.has(scope_id):
		var entry := BattleResolutionEntry.create(Callable(BattleDeathService, "resolve_pending"), [controller, scope_id], 0, 0, "统一死亡检查")
		entry.is_trigger = true
		entry.resolution_time = 0.0
		tree.add_checkpoint(scope_id, entry)
	else:
		runner.enqueue_trigger(Callable(BattleDeathService, "resolve_pending"), [controller, scope_id], 0, "统一死亡检查")

static func resolve_pending(controller: BattleController, scope_id: int = 0) -> Array[BattleUnitState]:
	var service := controller.death_service
	service.scheduled_scopes.erase(scope_id)
	var deaths: Array[BattleUnitState] = []
	var contexts: Dictionary = {}
	for value in service.pending.values().duplicate():
		var target := value as BattleUnitState
		if target.is_death_confirmed() or target.get_current_health() > 0 or target.pending_death_context.is_empty():
			service.pending.erase(target.get_instance_id())
			target.pending_death_context.clear()
			continue
		var context := target.pending_death_context.duplicate()
		if int(context.get("death_scope_id", 0)) != scope_id:
			continue
		service.pending.erase(target.get_instance_id())
		target.pending_death_context.clear()
		if try_prevent_death(target, context):
			continue
		deaths.append(target)
		contexts[target.get_instance_id()] = context
	# 先确认全体，再发触发；不能让名单中的后一位被前一位的死亡治疗复活。
	for target in deaths:
		target.battle_action_flags["death_notified"] = true
	if deaths.is_empty():
		return deaths
	controller.resolution_runner.begin_trigger_event(&"death")
	for target in deaths:
		var context: Dictionary = contexts[target.get_instance_id()]
		controller.enqueue_trigger(Callable(BattleDeathService, "_publish_death"), [controller, target, context], BattleEffectPriority.PENALTY, "死亡", context)
	controller.resolution_runner.end_trigger_event()
	return deaths

static func _publish_death(controller: BattleController, target: BattleUnitState, context: Dictionary) -> void:
	RangerKillRules.on_confirmed_death(controller, target, context)
	MartinCompanion.on_death(controller, target)
	EnemyRuleDispatcher.on_death(controller, target, context)
	controller.druid_battle_rules.clear_source_statuses(target)
	target.notify_death(context)
	var source := context.get("source") as BattleUnitState
	if source != null and source != target:
		var hit := context.get("damage_context") as DamageContext
		var card := (hit.metadata if hit != null else context).get("source_card") as CardData
		if card != null and card.effect != null:
			card.effect.on_confirmed_kill(controller, source, target)
		source.notify_kill(target, context)
	controller._emit_log("%s 已死亡。" % target.get_display_name())

## 同一批次内的多段伤害也能分别触发坚韧。下一段确实要扣血时才结清上一段的
## 死亡保护，给段间治疗留下救援机会。没有坚韧时仍等统一死亡检查，不转移击杀归属。
static func before_health_loss(target: BattleUnitState) -> void:
	if not target.pending_death_context.is_empty():
		try_prevent_death(target, target.pending_death_context)


static func try_prevent_death(target: BattleUnitState, _context: Dictionary = {}) -> bool:
	if target == null or target.get_current_health() > 0:
		return false
	var status := target.get_status("tenacity") as TenacityStatus
	if status == null or status.stacks <= 0:
		return false
	status.add_stacks(-1)
	target.set_current_health(1)
	target.remove_expired_statuses()
	return true

## 返回请求是否受理，不是最终死亡；坚韧与死亡触发统一延后处理。
static func request_execution(controller: BattleController, source: BattleUnitState, target: BattleUnitState, context: Dictionary = {}) -> bool:
	if controller == null or target == null or not target.can_receive_pending_effects():
		return false
	before_health_loss(target)
	target.set_current_health(0)
	mark_pending(controller, source, target, context)
	return true

static func clear_battle_statuses(units: Array[BattleUnitState]) -> void:
	for unit in units:
		if unit != null:
			unit.remove_status("tenacity")
			unit.remove_status("warrior_stance")

func reset() -> void:
	pending.clear()
	scheduled_scopes.clear()

## 费用事务回滚会取消新建检查点；恢复生命后不能留下阻塞胜负的待死亡登记。
func discard_cancelled_checkpoints(tree: BattleTriggerTree) -> void:
	for key in pending.keys():
		var unit: BattleUnitState = pending[key]
		if unit.get_current_health() > 0 or unit.pending_death_context.is_empty():
			pending.erase(key)
	for scope_id in scheduled_scopes.keys():
		if not tree.batches.has(scope_id):
			continue
		var batch: BattleTriggerBatch = tree.batches[scope_id]
		var outstanding := false
		for entry in batch.checkpoints:
			if not batch.completed.has(entry.entry_id): outstanding = true
		if not outstanding:
			scheduled_scopes.erase(scope_id)
