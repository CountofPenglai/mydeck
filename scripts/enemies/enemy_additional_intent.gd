extends RefCounted
class_name EnemyAdditionalIntent

## 触发时保存已公开的完整计划。追加动作独立验费、结算，不重抽、不重置原招式的声明间隔。
static func prepend(c: BattleController, u: BattleUnitState, move: EnemyMoveDefinition) -> bool:
	var state := u.enemy_state
	if move == null or state.regular_plan != null or not state.enemy_data.moves.has(move):
		return false
	var last := state.last_move_id
	var serial := state.intent_serial
	var weight := state.curse_weight
	state.regular_plan = state.intent_plan
	state.intent_plan = EnemyMovePlanner.commit(c, u, move, c.battle_round)
	state.last_move_id = last
	state.intent_serial = serial
	state.curse_weight = weight
	return true


static func resume(u: BattleUnitState) -> void:
	var state := u.enemy_state
	if state.regular_plan != null:
		# 未付费的追加行动也已经错过本次窗口，撤下状态栏预告。
		if state.intent_plan.move == state.curse_move and u.has_status("last_order"):
			u.remove_status("last_order")
		if state.intent_plan.move.move_id == &"god_oracle":
			u.remove_status("oracle")
		state.intent_plan = state.regular_plan
		state.regular_plan = null
