extends RefCounted
class_name EnemyCoordinationService

# 连接队友的公开承诺与实际结算结果；协作不赠送行动、不共享 AP，也不改写队友计划。

static func bind_requirement(controller: BattleController, unit: BattleUnitState, declaration: EnemyIntentDeclaration) -> bool:
	if declaration.required_coordination_tag.is_empty():
		return true
	if declaration.coordination_id.is_empty():
		return false
	for ally in controller.units:
		if ally == unit or not ally.is_alive() or ally.faction != unit.faction or ally.enemy_state == null:
			continue
		var plan := ally.enemy_state.intent_plan
		if plan == null:
			continue
		for promise in plan.declarations:
			if promise.coordination_id == declaration.coordination_id and promise.provided_coordination_tag == declaration.required_coordination_tag:
				declaration.partner_id = ally.unit_id
				declaration.partner_serial = promise.declaration_serial
				return true
	return false


static func requirement_met(controller: BattleController, unit: BattleUnitState, declaration: EnemyIntentDeclaration) -> bool:
	if declaration.required_coordination_tag.is_empty():
		return true
	for ally in controller.units:
		if ally == unit or not ally.is_alive() or ally.faction != unit.faction or ally.enemy_state == null:
			continue
		if ally.unit_id != declaration.partner_id:
			continue
		var fact: Dictionary = ally.enemy_state.runtime_state.get("intent_coordination_fact", {})
		if fact.get("coordination_id", &"") != declaration.coordination_id or declaration.coordination_id.is_empty():
			continue
		if fact.get("tag", &"") != declaration.required_coordination_tag:
			continue
		if int(fact.get("serial", -1)) != declaration.partner_serial:
			# 必须来自绑定的那一版声明，不能拿下一回合的同名招式替代旧承诺。
			continue
		# 结果还须保持有效：目标已死亡或离开记录位置，不能继续按预期协作成功处理。
		for target in controller.units:
			if target.is_alive() and target.unit_id == int(fact.get("target_id", -1)) and target.cell == fact.get("cell"):
				return true
	return false


static func capture_before_action(action: EnemyIntentAction) -> void:
	if action.targets.size() == 1 and action.targets[0] is BattleUnitState:
		var target := action.targets[0] as BattleUnitState
		action.outcome_before = {"target_id": target.unit_id, "cell": target.cell, "health": target.get_current_health()}


# 由执行器在完整结算后调用；比较前后净变化，提交了牵引／伤害牌不等于效果成功。
static func record_completed_action(unit: BattleUnitState, declaration: EnemyIntentDeclaration, action: EnemyIntentAction) -> void:
	if declaration == null or action == null or declaration.provided_coordination_tag.is_empty():
		return
	if action.targets.size() != 1 or not action.targets[0] is BattleUnitState:
		return
	var target := action.targets[0] as BattleUnitState
	if not target.is_alive() or action.outcome_before.get("target_id", -1) != target.unit_id:
		return
	match declaration.provided_outcome:
		&"target_moved":
			if target.cell == action.outcome_before.get("cell"):
				return
		&"target_damaged":
			if target.get_current_health() >= int(action.outcome_before.get("health", 0)):
				return
		_:
			return # Unknown outcomes never manufacture a success signal.
	unit.enemy_state.runtime_state["intent_coordination_fact"] = {
		"coordination_id": declaration.coordination_id, "tag": declaration.provided_coordination_tag,
		"serial": declaration.declaration_serial, "target_id": target.unit_id, "cell": target.cell,
	}
