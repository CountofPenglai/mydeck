extends RefCounted
class_name BattleForcedMovement

## 按同一方向逐格推进，等落点或碰撞的派生效果结算后再执行下一步。
static func start(c: BattleController, unit: BattleUnitState, reference: Vector2i, steps: int, source: BattleUnitState, away: bool, collision_bonus: int = 0) -> int:
	if c == null or unit == null or c.map_data == null or steps <= 0 or unit.cell == reference:
		return 0
	if c.should_cancel_hostile_effect(source, unit, "强制移动"):
		return 0
	var direction := direction_to(unit.cell, reference, away)
	if direction == Vector2i.ZERO:
		return 0
	steps += BattleReportRules.count(unit, "ascension")
	var state := {"unit": unit, "source": source, "direction": direction, "remaining": steps, "moved": 0, "start": unit.cell, "bonus": collision_bonus}
	var run := func(): _step(c, state)
	if c.resolution_runner.action_active:
		run.call()
	else:
		c.push_action_frame(BattleActionFrame.create(run, [], 0, "强制移动"))
	return int(state.moved)


## 牵引和击退只在起点选一次方向。斜线不会中途转弯追逐施力者。
static func direction_to(cell: Vector2i, reference: Vector2i, away: bool) -> Vector2i:
	var index := BattleHexGrid.direction_index(cell, reference)
	if cell == reference or index < 0:
		return Vector2i.ZERO
	return BattleHexGrid.AXIAL_DIRECTIONS[(index + 3) % 6 if away else index]


static func next_cell(cell: Vector2i, direction: Vector2i) -> Vector2i:
	return BattleHexGrid.axial_to_offset(BattleHexGrid.offset_to_axial(cell) + direction)


## 只投影路径，不提交伤害或触发器。可击碎的障碍会先被撞毁，正式执行时仍逐步重验。
static func projected_pull(c: BattleController, target: BattleUnitState, origin: Vector2i, steps: int, source: BattleUnitState = null) -> Vector2i:
	var cell := target.cell
	var direction := direction_to(cell, origin, false)
	for i in steps + BattleReportRules.count(target, "ascension"):
		var next := next_cell(cell, direction)
		if next == origin or not c.map_data.is_valid_cell(next):
			break
		var object := c.get_battle_object_at_cell(next)
		if object != null and object.blocks_movement() and not object.can_be_damaged():
			break
		for occupant in c.units:
			if occupant == target or not occupant.is_deployed or not occupant.can_receive_pending_effects():
				continue
			if occupant == source and origin != source.cell:
				continue
			if occupant.get_occupied_cells().has(next):
				return cell
		if c.trap_controller.crosses_hostile_tripwire(target, cell, next):
			return next
		cell = next
		if c.surface_state.stops_movement_on_entry(cell) and not target.is_flying() and not c.druid_element_rules.is_surface_protected(target):
			break
	return cell


static func _step(c: BattleController, state: Dictionary) -> void:
	var unit: BattleUnitState = state.unit
	if unit == null or not unit.is_alive() or not unit.is_deployed or int(state.remaining) <= 0:
		_finish(c, state)
		return
	var next := next_cell(unit.cell, state.direction)
	var object := c.get_battle_object_at_cell(next)
	if object != null and object.blocks_movement() and object.can_be_damaged():
		c.apply_damage(state.source, unit, 4 + int(state.bonus), "碰撞", {"fixed_damage": true, "collision_damage": true})
		c.apply_object_damage(state.source, object, object.current_health, "碰撞", {"environmental": true, "source_cell": unit.cell})
		c.resolution_runner.enqueue_after_current_effect_queue(Callable(BattleForcedMovement, "_step"), [c, state], "碰撞后继续位移")
		return
	if not c.map_data.is_valid_cell(next) or (object != null and object.blocks_movement()):
		c.apply_damage(state.source, unit, 6 + int(state.bonus), "碰撞", {"fixed_damage": true, "collision_damage": true})
		c.resolution_runner.enqueue_after_current_effect_queue(Callable(BattleForcedMovement, "_finish"), [c, state], "碰撞完成")
		return
	if not c.targeting.is_unit_cell_clear(unit, next, false):
		_finish(c, state)
		return
	var previous := unit.cell
	unit.set_hex_cell(next, c.map_data)
	c.step_presented.emit(unit, previous, true)
	BattleCardPathMovement.reveal_adjacent(c, unit)
	state.moved = int(state.moved) + 1
	state.remaining = int(state.remaining) - 1
	var stopped := c.process_surface_entry(unit, next)
	if c.trap_controller.on_unit_moved(unit, previous, next):
		stopped = true
	if stopped:
		c.resolution_runner.enqueue_after_current_effect_queue(Callable(BattleForcedMovement, "_finish"), [c, state], "强制移动完成")
	else:
		c.resolution_runner.enqueue_after_current_effect_queue(Callable(BattleForcedMovement, "_step"), [c, state], "继续强制位移")


static func _finish(c: BattleController, state: Dictionary) -> void:
	var unit: BattleUnitState = state.unit
	if unit == null or int(state.moved) <= 0:
		return
	c._notify_opponents_movement_completed(unit)
	unit.notify_movement_completed({"controller": c, "start_cell": state.start, "end_cell": unit.cell, "distance": state.moved, "forced": true})
	c._emit_log("%s 被强制移动 %d 格。" % [unit.get_display_name(), int(state.moved)])
	c.state_changed.emit()
