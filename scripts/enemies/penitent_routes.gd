extends RefCounted
class_name PenitentRoutes

## 血肉犁行先确定点名目标能否被直线触及，再比较目标背后的环境。
## 选线不因玩家拦截而改道，预览与实际接触才使用首名角色。
static func route(c: BattleController, u: BattleUnitState, origin: Vector2i, t: BattleUnitState, broken: bool) -> Dictionary:
	var delta := BattleHexGrid.offset_to_axial(t.cell) - BattleHexGrid.offset_to_axial(origin)
	var gap := BattleHexGrid.distance(origin, t.cell)
	if gap == 0 or gap > 8:
		return {}
	var dir := BattleHexGrid.direction_index(origin, t.cell)
	if BattleHexGrid.AXIAL_DIRECTIONS[dir] * gap != delta:
		return {}
	var options := {"base": 8, "push_along": true, "friendly_fire": broken, "piercing": false}
	# 规划时按目标可达性选线，不提前按实际拦截者截断。
	var forecast := BattleHexCharge.trace(c, u, dir, 6, origin, options.merged({"ignore_units": true}))
	if not forecast.cells.has(t.cell):
		return {}
	var danger := 0
	for cell: Vector2i in forecast.cells:
		if cell == t.cell:
			break
		var occupant := BattleHexCharge.occupant(c, u, cell)
		if not broken and occupant != null and occupant.faction == u.faction:
			return {}
		danger += c.surface_state.entry_damage(cell, u)
	var force := int(forecast.extended_length) - gap + 1
	var impact := project(c, u, t, dir, force)
	return {"origin": origin, "direction": dir, "options": options, "damage": impact.damage,
		"score": impact.damage * 1000 + impact.steps * 50 - danger - BattleHexGrid.distance(origin, u.cell)}


static func project(c: BattleController, u: BattleUnitState, t: BattleUnitState, direction: int, force: int) -> Dictionary:
	var position := t.cell
	var damage := 0
	var steps := 0
	var remaining := BattleForcedMovement.distance(c, t, force)
	var ice := false
	while remaining > 0:
		var next := BattleForcedMovement.next_cell(position, BattleHexGrid.AXIAL_DIRECTIONS[direction])
		var obj := c.get_battle_object_at_cell(next)
		if BattleHexCharge.fixed_obstacle(c, next, obj) or BattleElevation.blocks_push(c, position, next):
			damage += 6
			break
		var other := BattleHexCharge.occupant(c, t, next)
		if other != null and other != u:
			damage += 4
			break
		if obj != null and obj.blocks_movement():
			damage += 4
			if obj.definition.kind == BattleObjectDefinition.Kind.EXPLOSIVE_BARREL:
				damage += 10 if obj.definition.movable else 4
		if not t.is_flying() and BattleElevation.downhill(c, position, next):
			damage += 6
		damage += c.surface_state.entry_damage(next, t)
		steps += 1
		remaining -= 1
		if c.trap_controller.crosses_hostile_tripwire(t, position, next):
			break
		if not ice and BattleForcedMovement.enters_ice(c, t, next):
			ice = true
			remaining += BattleSurfaceState.SLIDE_STEPS
		position = next
	return {"damage": damage, "steps": steps}


static func best(c: BattleController, u: BattleUnitState, t: BattleUnitState, broken: bool, costs: EnemyMovementCosts, next_turn: bool) -> Dictionary:
	var result := {}
	var move := u.enemy_state.enemy_data.moves.filter(func(m): return m.move_id == &"penitent_ride")[0] as EnemyMoveDefinition
	var ap := u.get_max_ap(c.config) if next_turn else u.current_ap
	for cell in EnemyMovePosition.origins(c, u, move, ap, costs, next_turn):
		var candidate := route(c, u, cell, t, broken)
		if not candidate.is_empty() and (result.is_empty() or candidate.score > result.score):
			result = candidate
	return result


static func preview(c: BattleController, u: BattleUnitState, d: EnemyIntentDeclaration, t: BattleUnitState) -> Array[Vector2i]:
	var next_turn := c.current_unit != u
	var choice := best(c, u, t, d.berserk, EnemyMovementCosts.new(c, u, true, next_turn), next_turn)
	var area: Array[Vector2i] = []
	if choice.is_empty():
		return area
	var line := BattleHexCharge.trace(c, u, choice.direction, 6, choice.origin, choice.options.merged({"ignore_units": true}))
	for cell: Vector2i in line.cells:
		area.append(cell)
		var first := BattleHexCharge.occupant(c, u, cell)
		if first != null:
			var result := project(c, u, first, choice.direction, int(line.extended_length) - area.size() + 1)
			var pos := cell
			for i in result.steps:
				pos = BattleForcedMovement.next_cell(pos, BattleHexGrid.AXIAL_DIRECTIONS[choice.direction])
				if line.cells.has(pos):
					area.append(pos)
			break
	return area
