extends RefCounted
class_name BattleForcedMovement

## 按同一方向逐格推进，等落点或碰撞的派生效果结算后再执行下一步。
static func start(c: BattleController, unit: BattleUnitState, reference: Vector2i, steps: int, source: BattleUnitState, away: bool, collision_bonus: int = 0, wall_bonus := 0) -> int:
	if c == null or unit == null or c.map_data == null or steps <= 0 or unit.cell == reference:
		return 0
	if c.should_cancel_hostile_effect(source, unit, "强制移动"):
		return 0
	var direction := direction_to(unit.cell, reference, away)
	if direction == Vector2i.ZERO:
		return 0
	steps = distance(c, unit, steps)
	if steps <= 0:
		return 0
	var state := {"push_or_pull": true, "unit": unit, "source": source, "direction": direction, "remaining": steps, "moved": 0, "start": unit.cell, "bonus": collision_bonus, "wall_bonus": wall_bonus, "slides": 0, "sliding": 0}
	var run := func(): _step(c, state)
	if c.resolution_runner.action_active:
		run.call()
	else:
		c.push_action_frame(BattleActionFrame.create(run, [], 0, "强制移动"))
	return int(state.moved)


## 抛掷跳过沿途的角色、障碍与捕兽陷阱。落点触发沿用转移逻辑，移动通知仍属于强制位移。
static func toss(c: BattleController, unit: BattleUnitState, cell: Vector2i, label: String) -> bool:
	var start := unit.cell
	if not c.apply_transfer_to_cell(unit, cell, label, false, false):
		return false
	var state := {"unit": unit, "start": start, "moved": BattleHexGrid.distance(start, cell)}
	c.enqueue_effect(_finish, [c, state], 0, "抛掷落地")
	return true


## 过肩摔越过施术者本格，身后两格仍逐格处理阻挡、碰撞和地表。
static func throw_over(c: BattleController, caster: BattleUnitState, unit: BattleUnitState) -> void:
	if caster.cell_distance_to(unit) != 1 or not unit.is_alive() or c.should_cancel_hostile_effect(caster, unit, "过肩摔"):
		return
	var direction := direction_to(unit.cell, caster.cell, false)
	_step(c, {"unit": unit, "source": caster, "direction": direction, "remaining": distance(c, unit, 2),
		"moved": 0, "start": unit.cell, "bonus": 0, "slides": 0, "sliding": 0, "over": caster.cell})


## 牵引和击退只在起点选一次方向。斜线不会中途转弯追逐施力者。
static func direction_to(cell: Vector2i, reference: Vector2i, away: bool) -> Vector2i:
	var index := BattleHexGrid.direction_index(cell, reference)
	if cell == reference or index < 0:
		return Vector2i.ZERO
	return BattleHexGrid.AXIAL_DIRECTIONS[(index + 3) % 6 if away else index]


static func next_cell(cell: Vector2i, direction: Vector2i) -> Vector2i:
	return BattleHexGrid.axial_to_offset(BattleHexGrid.offset_to_axial(cell) + direction)


## 强制移动与普通步行分开计距，滑行是免费附加段。
static func distance(_c: BattleController, unit: BattleUnitState, steps: int) -> int:
	return maxi(0, steps + BattleReportRules.count(unit, "ascension"))


static func enters_ice(c: BattleController, unit: BattleUnitState, cell: Vector2i) -> bool:
	return not unit.is_flying() and not c.druid_element_rules.is_surface_protected(unit) and c.surface_state.get_ground_effect(cell) == BattleSurfaceState.Element.ICE


static func slide_cells(c: BattleController, unit: BattleUnitState, previous: Vector2i, cell: Vector2i) -> Array[Vector2i]:
	var path: Array[Vector2i] = []
	var direction := direction_to(previous, cell, false)
	for i in BattleSurfaceState.SLIDE_STEPS:
		var next := next_cell(cell, direction)
		if not c.map_data.is_valid_cell(next) or BattleElevation.blocks_push(c, cell, next):
			break
		var obstacle := c.get_battle_object_at_cell(next)
		var occupant := c.get_unit_at_cell(next)
		if (occupant != null and occupant != unit) or (obstacle != null and obstacle.blocks_movement() and not obstacle.can_be_damaged()):
			break
		path.append(next)
		if c.trap_controller.enters_snare(unit, cell, next):
			break
		cell = next
	return path


## 主动移动途中插入滑行，移动完成通知仍由原行动统一发送。
static func slide(c: BattleController, unit: BattleUnitState, previous: Vector2i, movement: Dictionary, result: Dictionary) -> void:
	var state := {"unit": unit, "source": null, "direction": direction_to(previous, unit.cell, false),
		"remaining": BattleSurfaceState.SLIDE_STEPS, "moved": 0, "start": unit.cell,
		"bonus": 0, "slides": BattleSurfaceState.SLIDES_PER_MOVE, "sliding": BattleSurfaceState.SLIDE_STEPS,
		"movement": movement, "result": result}
	c.enqueue_effect(_step, [c, state], 0, "冰面滑行", null, 0.0)


## 只投影路径，不提交伤害或触发器。可击碎的障碍会先被撞毁，正式执行时仍逐步重验。
static func projected_pull(c: BattleController, target: BattleUnitState, origin: Vector2i, steps: int, source: BattleUnitState = null) -> Vector2i:
	return _project(c, target, origin, steps, source, false)


static func projected_push(c: BattleController, target: BattleUnitState, origin: Vector2i, steps: int, source: BattleUnitState = null) -> Vector2i:
	return _project(c, target, origin, steps, source, true)


static func _project(c: BattleController, target: BattleUnitState, origin: Vector2i, steps: int, source: BattleUnitState, away: bool) -> Vector2i:
	return project_direction(c, target, direction_to(target.cell, origin, away), steps, {"origin": origin, "source": source})


## 预览共享方向、障碍、冰面和陷阱判定。群体击退仅改写传入的占格快照，不移动真实单位。
static func project_direction(c: BattleController, target: BattleUnitState, direction: Vector2i, steps: int, preview: Dictionary) -> Vector2i:
	var cell := target.cell
	var origin: Vector2i = preview.get("origin", BattleHexGrid.INVALID_CELL)
	var source := preview.get("source") as BattleUnitState
	var remaining := distance(c, target, steps)
	var slides := 0
	var sliding := 0
	while remaining > 0:
		remaining -= 1
		var next := next_cell(cell, direction)
		if preview.has("origin") and next == origin:
			break
		var object := c.get_battle_object_at_cell(next)
		if hits_wall(c, cell, next, object):
			preview.wall = true
			preview.sliding = sliding > 0
			break
		if preview.has("occupied"):
			if object != null and object.blocks_movement() and not preview.broken.has(object):
				preview.broken[object] = true
				preview.impacts += 1
			if preview.occupied.has(next):
				preview.impacts += 1
				preview.other = preview.occupied[next]
				break
		else:
			for occupant in c.units:
				if occupant == target or not occupant.is_deployed or not occupant.can_receive_pending_effects():
					continue
				if occupant == source and origin != source.cell:
					continue
				if occupant.get_occupied_cells().has(next):
					return cell
		if c.trap_controller.enters_snare(target, cell, next):
			return next
		cell = next
		if sliding > 0:
			sliding -= 1
		elif slides < BattleSurfaceState.SLIDES_PER_MOVE and enters_ice(c, target, cell):
			sliding = BattleSurfaceState.SLIDE_STEPS
			remaining += sliding
			slides += 1
	return cell


static func hits_wall(c: BattleController, cell: Vector2i, next: Vector2i, obj: BattleObjectState) -> bool:
	return not c.map_data.is_valid_cell(next) or BattleElevation.blocks_push(c, cell, next) \
		or (obj != null and obj.blocks_movement() and not obj.can_be_damaged())


static func _step(c: BattleController, state: Dictionary) -> void:
	var unit: BattleUnitState = state.unit
	if unit == null or not unit.is_alive() or not unit.is_deployed or int(state.remaining) <= 0:
		_finish(c, state)
		return
	var next := next_cell(unit.cell, state.direction)
	if state.get("over") == next:
		next = next_cell(next, state.direction)
	var object := c.get_battle_object_at_cell(next)
	var bonus := 0 if int(state.sliding) > 0 else int(state.bonus)
	if hits_wall(c, unit.cell, next, object):
		if int(state.sliding) == 0:
			bonus += int(state.get("wall_bonus", 0))
		c.apply_damage(state.source, unit, 6 + bonus, "碰撞", {"fixed_damage": true, "collision_damage": true})
		_continue(c, state, true)
		return
	if object != null and object.blocks_movement() and object.can_be_damaged():
		c.apply_damage(state.source, unit, 4 + bonus, "碰撞", {"fixed_damage": true, "collision_damage": true})
		c.apply_object_damage(state.source, object, object.current_health, "碰撞", {"environmental": true, "source_cell": unit.cell})
		_continue(c, state, false)
		return
	# 仅实际尝试进入已占格时互撞。施力来源的首次接触由招式自身结算。
	var other := c.get_unit_at_cell(next)
	if other != null and other != unit:
		var hit := {"fixed_damage": true, "collision_damage": true}
		c.apply_damage(state.source, unit, 4 + bonus, "角色碰撞", hit.duplicate())
		c.apply_damage(state.source, other, 4, "角色碰撞", hit)
		_continue(c, state, true)
		return
	if not c.targeting.is_unit_cell_clear(unit, next, false):
		_continue(c, state, true)
		return
	var previous := unit.cell
	unit.set_hex_cell(next, c.map_data)
	if state.has("result") and state.result.has("visited"):
		state.result.visited.append(next)
	c.step_presented.emit(unit, previous, true)
	BattleCardPathMovement.reveal_adjacent(c, unit)
	state.moved = int(state.moved) + 1
	state.remaining = int(state.remaining) - 1
	BattleElevation.fall(c, unit, previous, next)
	c.process_surface_entry(unit, next)
	var stopped := c.trap_controller.on_unit_moved(unit, previous, next)
	if int(state.sliding) > 0:
		state.sliding -= 1
	elif int(state.slides) < BattleSurfaceState.SLIDES_PER_MOVE and enters_ice(c, unit, next):
		state.slides += 1
		state.sliding = BattleSurfaceState.SLIDE_STEPS
		state.remaining += state.sliding
	_continue(c, state, stopped)


static func _continue(c: BattleController, state: Dictionary, stopped: bool) -> void:
	var callback := _finish if stopped else _step
	if state.has("push"):
		# 推行和来源交替迈步。撞毁物件要重试同一步，冰面滑行先走完。
		if stopped:
			state.push.stopped = true
		elif int(state.remaining) > 0:
			c.enqueue_effect(_step, [c, state], 0, "推行落脚", null, 0.0)
		return
	if state.has("movement"):
		if stopped:
			state.movement.stopped = true
		c.enqueue_effect(callback, [c, state], 0, "滑行落脚", null, 0.0)
	else:
		c.resolution_runner.enqueue_after_current_effect_queue(callback, [c, state], "继续强制位移")


static func _finish(c: BattleController, state: Dictionary) -> void:
	var unit: BattleUnitState = state.unit
	if state.has("movement"):
		state.result.steps += int(state.moved)
		state.result.stopped = state.movement.stopped
		return
	if unit == null or int(state.moved) <= 0:
		return
	if state.get("push_or_pull", false):
		c.adventure_effects.displaced(c, state.source, unit)
	c._notify_opponents_movement_completed(unit)
	unit.notify_movement_completed({"controller": c, "start_cell": state.start, "end_cell": unit.cell, "distance": state.moved, "forced": true})
	c._emit_log("%s 被强制移动 %d 格。" % [unit.get_display_name(), int(state.moved)])
	c.state_changed.emit()
