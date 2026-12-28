extends EnemyBehavior
class_name TacticalEnemyBehavior

# 将敌人回合钩子接入规划／执行模块，并通过战斗公共入口提交行动；仅使用统一声明执行器。

func lock_intent(context: Dictionary = {}, enemy_state = null) -> void:
	var controller := context.get("controller") as BattleController
	var unit := enemy_state as BattleUnitState
	if controller == null or unit == null or unit.enemy_state == null:
		return
	if controller.cathedral != null and controller.cathedral.awakening and unit.enemy_state.enemy_data.archetype_id == CathedralBattle.REMAINS:
		return
	# 开战效果结清时若已公开饕餮，首次批量声明不能用普通招式覆盖它。
	var existing := unit.enemy_state.intent_plan
	if existing != null and existing.move != null and existing.move.move_id == &"abyss_gluttony" and not existing.turn_started and not existing.is_finished() and unit.turn_serial == 0:
		return
	if unit.enemy_state.runtime_state.has("next_feast"):
		unit.enemy_state.intent_plan = unit.enemy_state.runtime_state.next_feast
		unit.enemy_state.runtime_state.erase("next_feast")
		controller.state_changed.emit()
		return
	if ChapterOneEnemyRules._id(unit) in [SunkenHuntCoordination.ANCHOR, SunkenHuntCoordination.HUNTER]:
		SunkenHuntCoordination.lock(controller, unit)
		return
	if SiegeOrders.member(unit):
		SiegeOrders.finish(controller, unit)
		return
	unit.enemy_state.intent_plan = EnemyIntentPlanner.build_plan(controller, unit, controller.battle_round + 1)
	controller.state_changed.emit()


func on_turn_start(context: Dictionary = {}, enemy_state = null) -> void:
	var unit := enemy_state as BattleUnitState
	if unit == null or unit.enemy_state == null or unit.enemy_state.intent_plan == null:
		return
	EnemyIntentExecutor.begin_turn(unit)


func choose_action(context: Dictionary = {}, enemy_state = null) -> Dictionary:
	var controller := context.get("controller") as BattleController
	var unit := enemy_state as BattleUnitState
	if controller == null or unit == null or unit.enemy_state == null:
		return {"action_started": false}
	var plan := unit.enemy_state.intent_plan
	if plan != null and plan.move != null:
		var result := EnemyMoveExecutor.choose(controller, unit, self)
		if not result.action_started and unit.enemy_state.regular_plan != null:
			EnemyAdditionalIntent.resume(unit)
			return EnemyMoveExecutor.choose(controller, unit, self)
		return result
	while plan != null and not plan.forced_steps.is_empty():
		var step: Dictionary = plan.forced_steps.pop_front()
		var started := _execute_step(controller, unit, step)
		controller.state_changed.emit()
		if started:
			return {"action_started": true}
	# 先处理既有敌人的专属预备步骤，再进入新声明执行；不在两个执行器间重复推进同一计划。
	if plan != null:
		return EnemyIntentExecutor.choose_action(controller, unit, self)
	return {"action_started": false}


func on_turn_end(_context: Dictionary = {}, enemy_state = null) -> void:
	var unit := enemy_state as BattleUnitState
	if unit != null and unit.enemy_state != null:
		EnemyIntentExecutor.complete_pending(unit)


func _execute_action(controller: BattleController, unit: BattleUnitState, action: EnemyIntentAction, budget: int = -1) -> bool:
	# 开场移动及外部提交也经过真实AP检查，不能只信任意图规划时的报价。
	if not EnemyActionRules.prepare(controller, unit, action, budget):
		return false
	match action.kind:
		EnemyIntentAction.Kind.CARD:
			if not controller._targets_are_valid(unit, action.card, action.targets, false, "", CardEnums.CardPlayMode.NORMAL, action.play_context):
				return false
			var started := controller.play_card(unit, action.card, action.targets, action.play_context)
			if started and unit.enemy_state.enemy_data.moves.is_empty():
				unit.enemy_state.remember_seen_card(action.card)
			return started
		EnemyIntentAction.Kind.BASIC_ATTACK:
			var target = action.targets[0]
			return controller.basic_attack(unit, target) if target is BattleUnitState else controller.basic_attack_object(unit, target as BattleObjectState)
		EnemyIntentAction.Kind.MOVE:
			return controller.move_unit_along_path(unit, action.path)
	return false


func _execute_step(controller: BattleController, unit: BattleUnitState, step: Dictionary) -> bool:
	match str(step.get("type", "")):
		"card":
			var action := EnemyIntentAction.new()
			action.card = step.get("card") as CardData
			action.targets = step.get("targets", [])
			return _execute_action(controller, unit, action)
		"basic_attack":
			var target := _find_unit(controller, int(step.get("target_id", -1)))
			var action := EnemyIntentAction.new()
			action.kind = EnemyIntentAction.Kind.BASIC_ATTACK
			action.targets = [target]
			return _execute_action(controller, unit, action)
		"move":
			var action := EnemyIntentAction.new()
			action.kind = EnemyIntentAction.Kind.MOVE
			action.cell = step.get("cell", BattleHexGrid.INVALID_CELL)
			action.path = controller.get_movement_path(unit, action.cell)
			return _execute_action(controller, unit, action)
		"switch":
			return EnemyRuleDispatcher.execute_intent_step(controller, unit, step)
		"chapter_two_special":
			return EnemyRuleDispatcher.execute_intent_step(controller, unit, step)
	return false


func _find_unit(controller: BattleController, unit_id: int) -> BattleUnitState:
	for unit in controller.units:
		if unit != null and unit.unit_id == unit_id and unit.is_alive():
			return unit
	return null
