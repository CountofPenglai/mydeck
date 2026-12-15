extends RefCounted
class_name BattleForcedMovement

## 按同一方向逐格推进，等落点或碰撞的派生效果结算后再执行下一步。
static func start(c: BattleController, unit: BattleUnitState, reference: Vector2i, steps: int, source: BattleUnitState, away: bool, collision_bonus: int = 0) -> int:
	if c == null or unit == null or c.map_data == null or steps <= 0 or unit.cell == reference:
		return 0
	if c.should_cancel_hostile_effect(source, unit, "强制移动"):
		return 0
	var direction := BattleHexGrid.direction_index(unit.cell, reference)
	if direction < 0:
		return 0
	if away:
		direction = (direction + 3) % 6
	var state := {"unit": unit, "source": source, "direction": BattleHexGrid.AXIAL_DIRECTIONS[direction], "remaining": steps, "moved": 0, "start": unit.cell, "bonus": collision_bonus}
	var run := func(): _step(c, state)
	if c.resolution_runner.action_active:
		run.call()
	else:
		c.push_action_frame(BattleActionFrame.create(run, [], 0, "强制移动"))
	return int(state.moved)


static func _step(c: BattleController, state: Dictionary) -> void:
	var unit: BattleUnitState = state.unit
	if unit == null or not unit.is_alive() or not unit.is_deployed or int(state.remaining) <= 0:
		_finish(c, state)
		return
	var next := BattleHexGrid.axial_to_offset(BattleHexGrid.offset_to_axial(unit.cell) + (state.direction as Vector2i))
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
