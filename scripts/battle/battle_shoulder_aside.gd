extends RefCounted
class_name BattleShoulderAside

## 根据当前这一步的方向求左右侧格。预览和实际执行共用，结算时重新检查占格。
static func landing(c: BattleController, start: Vector2i, next: Vector2i, avoid: Vector2i) -> Vector2i:
	var dir := BattleHexGrid.direction_index(start, next)
	var best := BattleHexGrid.INVALID_CELL
	var score := -1
	for side in [-1, 1]:
		var offset := BattleHexGrid.AXIAL_DIRECTIONS[posmod(dir + side, 6)]
		var cell := BattleForcedMovement.next_cell(next, offset)
		if not c.map_data.is_valid_cell(cell) or not c.targeting.is_unit_cell_clear(null, cell, false):
			continue
		var d := c.map_data.get_distance(cell, avoid)
		if d > score:
			best = cell
			score = d
	return best


## 奔踏经过后再将中轴上的角色向两侧撞开。两侧都受阻时仍使用常规碰撞规则。
static func push_sideways(c: BattleController, u: BattleUnitState, t: BattleUnitState, cell: Vector2i, direction: int, distance: int) -> void:
	if not t.is_alive() or not t.is_deployed or t.cell != cell:
		return
	c.force_move_away(t, _reference(c, cell, direction, u.cell), distance, u)


## 在接触前一步取侧推方向，再与实际强制移动共用土、滑行、坠落边界和捕兽陷阱判定。
static func projected_position(c: BattleController, u: BattleUnitState, t: BattleUnitState, line: Dictionary) -> Vector2i:
	if not line.progress.has(t.cell):
		return t.cell
	# 越过墙或沟壑时，施力者仍位于上一个地板格，与实际撞开使用相同的参考点。
	var step := int(line.progress[t.cell]) - 1
	while step > 0 and not c.map_data.is_valid_cell(line.route[step]):
		step -= 1
	var from: Vector2i = line.route[step]
	return BattleForcedMovement.projected_push(c, t, _reference(c, t.cell, line.direction, from), int(line.options.get("push", 0)), u)


static func _reference(c: BattleController, cell: Vector2i, direction: int, from: Vector2i) -> Vector2i:
	var previous := BattleForcedMovement.next_cell(cell, -BattleHexGrid.AXIAL_DIRECTIONS[direction])
	var side := landing(c, previous, cell, from)
	var offset := BattleHexGrid.AXIAL_DIRECTIONS[(direction + 1) % 6] if side == BattleHexGrid.INVALID_CELL else BattleForcedMovement.direction_to(cell, side, false)
	return BattleForcedMovement.next_cell(cell, -offset)


static func follow(c: BattleController, u: BattleUnitState, path: Array[Vector2i], avoid: Vector2i, damage: int) -> void:
	var state := {"stopped": false}
	for index in range(1, path.size()):
		c.enqueue_effect(Callable(BattleShoulderAside, "_step"), [c, u, path[index-1], path[index], avoid, damage, state], 0, "撞开")


static func _step(c: BattleController, u: BattleUnitState, start: Vector2i, next: Vector2i, avoid: Vector2i, damage: int, state: Dictionary) -> void:
	if state.stopped or not u.is_alive() or u.cell != start or not u.can_start_voluntary_movement():
		state.stopped = true
		return
	var blocker := c.get_unit_at_cell(next)
	if blocker != null:
		var cell := landing(c, start, next, avoid)
		if blocker.faction == u.faction or cell == BattleHexGrid.INVALID_CELL:
			state.stopped = true
			return
		var reference := BattleForcedMovement.next_cell(next, BattleForcedMovement.direction_to(next, cell, true))
		c.force_move_away(blocker, reference, 1, u)
		c.enqueue_effect(func():
			if blocker.cell != next and blocker.is_alive():
				c.apply_damage(u, blocker, damage, "撞开", {"attack": true}), [], 0, "撞开伤害")
	c.enqueue_effect(func():
		if not BattlePathfinder.can_land(c, u, next) or u.cell != start:
			state.stopped = true
			return
		var result := BattleCardPathMovement.execute(c, u, [start, next], "撞开前进")
		c.enqueue_effect(func():
			state.stopped = not result.reached or result.get("stopped", false), [], 0, "撞开前进结束"), [], 0, "检查让路")
