extends RefCounted
class_name EnemyIntentExecutor

# 推进已公开意图：一次性开场移动、分配预算、逐项解析并提交行动；不重新制定招式。

static func begin_turn(unit: BattleUnitState) -> void:
	var plan := unit.enemy_state.intent_plan
	if plan.turn_started:
		# 决策循环可能多次进入，偷取的总 AP 只能在开场移动前扣一次。
		return
	plan.turn_started = true
	unit.current_ap = maxi(0, unit.current_ap - plan.stolen_ap_total)


# 调用方须已通过结算屏障，等行动及派生效果完成后再推进计数、连携和协作事实。
static func complete_pending(unit: BattleUnitState) -> void:
	var plan := unit.enemy_state.intent_plan
	if plan == null or plan.pending_declaration == null:
		return
	var declaration := plan.pending_declaration
	if plan.move != null:
		# 行动入栈成功仍可能在真正支付前失效。没有付款就不能为后续步骤提供目标。
		plan.move_step += 1
		if not plan.move_paid:
			declaration.status = &"failed"
			declaration.failure_reason = &"submission_failed"
			plan.pending_action = null
			plan.pending_declaration = null
			return
		plan.move_paid = false
	declaration.completed_action_count += 1
	if declaration.completed_action_count >= declaration.planned_action_count:
		declaration.status = &"completed"
	else:
		declaration.status = &"pending"
	if plan.pending_action != null:
		declaration.actual_target_ids.clear()
		declaration.actual_target_cells.clear()
		for target in plan.pending_action.targets:
			if target is BattleUnitState:
				declaration.actual_target_ids.append(target.unit_id)
			elif target is BattleObjectState:
				declaration.actual_target_ids.append(target.object_id)
			elif target is Vector2i:
				declaration.actual_target_cells.append(target)
		for tag in plan.pending_action.provided_tags:
			if not plan.settled_combo_tags.has(tag):
				plan.settled_combo_tags.append(tag)
	EnemyCoordinationService.record_completed_action(unit, declaration, plan.pending_action)
	plan.pending_declaration = null
	plan.pending_action = null


static func choose_action(controller: BattleController, unit: BattleUnitState, behavior: TacticalEnemyBehavior) -> Dictionary:
	var plan := unit.enemy_state.intent_plan
	complete_pending(unit)
	if not plan.opening_movement_started:
		plan.opening_movement_started = true
		var movement := EnemyOpeningMovementPlanner.choose(controller, unit, plan)
		if movement != null and behavior._execute_action(controller, unit, movement):
			return {"action_started": true}
	# 移动与派生效果全部结束后才分配预算；不能按移动前的 AP 或眩晕状态预分配。
	if not plan.execution_prepared:
		plan.prepare_execution(unit.current_ap, true)
	while not plan.is_finished():
		var declaration := plan.get_current_declaration()
		# 预算为零仍可能有合法免费牌；WAIT 槽和行动次数上限不会产生动作。
		if plan.current_group_reached_action_limit() or declaration == null or declaration.mode == EnemyIntentDeclaration.Mode.WAIT:
			plan.complete_current_group()
			continue
		var result := EnemyBehaviorRules.resolve(controller, unit, declaration, mini(unit.current_ap, plan.get_current_budget()))
		var action := result.action as EnemyIntentAction
		if action == null:
			# 当前声明失败即留痕并跳过，不补牌、不换招，也不在本回合等抽牌后重试。
			declaration.status = &"completed" if declaration.completed_action_count > 0 else &"failed"
			declaration.failure_reason = result.failure_reason
			continue
		# 付款前再次读取费用，不能用规划时费用或分配时 AP 掩盖行动间的资源变化。
		if not EnemyActionRules.prepare(controller, unit, action, plan.get_current_budget()):
			declaration.status = &"failed"
			declaration.failure_reason = &"unpayable"
			continue
		EnemyCoordinationService.capture_before_action(action)
		if not behavior._execute_action(controller, unit, action, plan.get_current_budget()):
			declaration.status = &"failed"
			declaration.failure_reason = &"submission_failed"
			continue
		plan.consume_current_budget(action.ap_cost)
		declaration.status = &"executing"
		plan.pending_declaration = declaration
		plan.pending_action = action
		controller.state_changed.emit()
		return {"action_started": true}
	controller.state_changed.emit()
	return {"action_started": false}
