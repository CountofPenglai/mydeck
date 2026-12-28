extends RefCounted

## 普通步行和疾跑的行动入口。卡牌位移、转移和强制移动不使用这份移动距离。
func _mobile(c: BattleController, u: BattleUnitState) -> bool:
	return u != null and u.is_deployed and u.can_start_voluntary_movement() \
		and u.can_use_action_category(CardEnums.ActionCategory.MOVE, {"controller": c, "phase": "action"})


## 意图展示的普通地面预算。只计已宣告的疾跑，不搜索落点或替敌人选择路径。
func walk_allowance(c: BattleController, u: BattleUnitState, next_turn: bool, sprint: bool) -> int:
	if not _mobile(c, u):
		return 0
	var distance: int
	if sprint:
		var ap := u.get_max_ap(c.config) if next_turn else u.current_ap
		distance = u.walk_budget(c.config, next_turn).reach(ap)
	else:
		distance = u.walk_range(c.config, next_turn)
	var limit := u.remaining_step_limit(next_turn)
	return mini(distance, limit) if limit >= 0 else distance


func can_dash(c: BattleController, u: BattleUnitState) -> bool:
	return c._can_submit_turn_action(u, "疾跑", false) and _mobile(c, u) and u.dash_distance == 0 \
		and u.dash_gain(c.config) > 0 and u.permits_steps(1) and u.current_ap >= u.dash_cost(c.config)


func dash(c: BattleController, u: BattleUnitState, follow_path: Array[Vector2i] = []) -> bool:
	if not can_dash(c, u):
		return false
	return c.push_action_frame(BattleActionFrame.create(_resolve_dash, [c, u, follow_path.duplicate()], 0,
		"疾跑", {"unit": u, "ap_cost": u.dash_cost(c.config)}))


func _resolve_dash(c: BattleController, u: BattleUnitState, follow_path: Array[Vector2i]) -> void:
	if not c._is_turn_action_execution_valid(u) or not _mobile(c, u) or u.dash_distance > 0 or u.dash_gain(c.config) == 0 or not u.permits_steps(1):
		return
	var cost := u.dash_cost(c.config)
	if u.current_ap < cost:
		return
	if not follow_path.is_empty():
		if not BattleCardPathMovement.is_path_valid(c, u, follow_path):
			return
		var required := c._get_path_movement_cost(u, follow_path)
		if required <= u.walk_range(c.config) or u.required_dash_ap(required, c.config) < 0:
			return
	u.current_ap -= cost
	c._close_ranger_combo_window(u)
	u.grant_dash(c.config)
	c._record_action_ap_spent(u, cost)
	u.notify_dash_paid({"controller": c, "ap_cost": cost, "distance": u.dash_distance})
	c._emit_log("%s 花费 %d AP 疾跑，移动距离 +%d。" % [u.get_display_name(), cost, u.dash_distance])
	c.state_changed.emit()
	# 敌人选中远格时先支付疾跑，下一帧重新验证路径。玩家只通过疾跑牌主动付款。
	if not follow_path.is_empty():
		c.push_action_frame(_walk_frame(c, u, follow_path).after_settlement())


func walk(c: BattleController, u: BattleUnitState, path: Array[Vector2i]) -> bool:
	if not c._can_submit_turn_action(u, "移动") or not _mobile(c, u):
		return false
	if not BattleCardPathMovement.is_path_valid(c, u, path):
		return false
	var required := c._get_path_movement_cost(u, path)
	if required == 0:
		return true
	if required > u.walk_range(c.config):
		if u.faction == BattleUnitState.Faction.ENEMY and u.required_dash_ap(required, c.config) >= 0:
			return dash(c, u, path)
		c._emit_log("%s 的剩余移动距离不足。" % u.get_display_name())
		return false
	return c.push_action_frame(_walk_frame(c, u, path))


func _walk_frame(c: BattleController, u: BattleUnitState, path: Array[Vector2i]) -> BattleActionFrame:
	return BattleActionFrame.create(_resolve_walk, [c, u, path.duplicate()], 0, "普通移动",
		{"unit": u, "cell": path.back(), "ap_cost": 0})


func _resolve_walk(c: BattleController, u: BattleUnitState, path: Array[Vector2i]) -> void:
	if not c._is_turn_action_execution_valid(u) or not _mobile(c, u) or not BattleCardPathMovement.is_path_valid(c, u, path):
		return
	if c._get_path_movement_cost(u, path) > u.walk_range(c.config):
		return
	c._close_ranger_combo_window(u)
	u.notify_action_category_used(CardEnums.ActionCategory.MOVE, {"controller": c, "path": path})
	var start := u.cell
	var movement := BattleCardPathMovement.advance_walk(c, u, path)
	c.enqueue_effect(_finish_walk, [c, u, start, movement], 0, "移动完成", null, 0.0)


func _finish_walk(c: BattleController, u: BattleUnitState, start: Vector2i, movement: Dictionary) -> void:
	if movement.steps > 0:
		c._notify_opponents_movement_completed(u)
		u.notify_movement_completed({"controller": c, "start_cell": start, "end_cell": u.cell,
			"distance": movement.steps, "forced": false, "card_movement": false})
		c._emit_log("%s 移动 %d 格，剩余移动距离 %d。" % [u.get_display_name(), movement.steps, u.remaining_movement(c.config)])
		c.walk_finished.emit(u)
	c.state_changed.emit()


## 预览只列出现在就能走到的格，数值为路径消耗，含地形代价。
func costs(c: BattleController, u: BattleUnitState) -> Dictionary:
	if not c._can_submit_turn_action(u, "移动", false) or not _mobile(c, u):
		return {}
	var limit := u.walk_range(c.config)
	if limit <= 0:
		return {}
	var result := c._get_movement_path_costs(u, u.remaining_step_limit())
	for cell in result.keys():
		if cell == u.cell or int(result[cell]) > limit:
			result.erase(cell)
	return result
