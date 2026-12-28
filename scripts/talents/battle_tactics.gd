extends RefCounted
class_name BattleTactics

## 第 0 层行动不经过出牌流程。UI 只列出合法目标，支付前按当前盘面复验。
static func ready(c: BattleController, u: BattleUnitState, key: String) -> bool:
	return key in TalentCatalog.TACTICS and BattleTalentRules.has(u, key) and u == c.current_unit \
		and u.current_ap >= 1 and u.is_alive() and u.is_deployed \
		and u.battle_action_flags.get("tactic_" + key, -1) != u.turn_serial \
		and (key != "swap" or u.can_start_voluntary_movement())


static func valid_target(c: BattleController, u: BattleUnitState, key: String, target: Variant) -> bool:
	if key == "taunt":
		return target == null
	if target is BattleObjectState:
		return key == "kick" and c.battle_objects.has(target) and target.is_active() \
			and target.definition.movable and c.map_data.get_distance(u.cell, target.cell) == 1
	return target is BattleUnitState and target != u and c.units.has(target) and target.is_deployed \
		and target.is_alive() and c.map_data.get_distance(u.cell, target.cell) == 1


static func targets(c: BattleController, u: BattleUnitState, key: String) -> Dictionary:
	var result := {}
	for cell in BattleHexGrid.neighbors(u.cell):
		var target: Variant = c.get_unit_at_cell(cell)
		if target == null:
			target = c.get_battle_object_at_cell(cell)
		if valid_target(c, u, key, target):
			result[cell] = target
	return result


static func perform(c: BattleController, u: BattleUnitState, key: String, target: Variant = null) -> bool:
	if not ready(c, u, key) or not valid_target(c, u, key, target):
		return false
	var label := str(TalentCatalog.DETAILS[key].name)
	if not c._can_submit_turn_action(u, label, false):
		return false
	return c.push_action_frame(BattleActionFrame.create(_resolve, [c, u, key, target], 0, label,
		{"unit": u, "ap_cost": 1}))


static func _resolve(c: BattleController, u: BattleUnitState, key: String, target: Variant) -> void:
	if not c._is_turn_action_execution_valid(u) or not ready(c, u, key) or not valid_target(c, u, key, target):
		return
	u.current_ap -= 1
	u.battle_action_flags["tactic_" + key] = u.turn_serial
	c._record_action_ap_spent(u, 1)
	c._close_ranger_combo_window(u)
	match key:
		"taunt":
			u.leave_stealth()
			AttackDefenseStatus.grant(u, "taunt")
		"kick":
			c.force_move_away(target, u.cell, 3 if target is BattleObjectState else 1, u)
		"swap":
			if not c.should_cancel_hostile_effect(u, target, "换位"):
				exchange(c, u, target)
	c.state_changed.emit()


## 位置同时提交，双方只结算落点。与黏菌守卫共用，不检查途经格或借机攻击。
static func exchange(c: BattleController, u: BattleUnitState, target: BattleUnitState) -> void:
	var start := u.cell
	var end := target.cell
	u.set_hex_cell(end, c.map_data)
	target.set_hex_cell(start, c.map_data)
	for mover: BattleUnitState in [u, target]:
		BattleCardPathMovement.reveal_adjacent(c, mover)
		c.process_surface_entry(mover, mover.cell)
		c.trap_controller.on_unit_moved(mover, start if mover == u else end, mover.cell, false)
	c.state_changed.emit()
