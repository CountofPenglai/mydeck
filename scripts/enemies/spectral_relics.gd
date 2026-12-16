extends RefCounted
class_name SpectralRelics

## 沉睡遗兵占物件位，不占角色位。每份编号只保存一个最新实体。
## 命令则归属骑士当轮计划，所以下轮的剑不会覆盖本轮尚未齐刺的枪。
const ROLES := [&"sword", &"sword", &"lance", &"lance", &"bolt", &"bolt", &"codex"]
const NAMES := {&"sword": "残剑", &"lance": "断枪", &"bolt": "朽弩", &"codex": "法典"}
const RANGES := {&"sword": 2, &"lance": 4, &"bolt": 4, &"codex": 3}
const SPEEDS := {&"sword": 8, &"lance": 1, &"bolt": 4, &"codex": 8}
const MOVES := {&"spectral_dance": &"sword", &"spectral_rank": &"lance", &"spectral_volley": &"bolt"}


static func prepare(c: BattleController, knight: BattleUnitState) -> void:
	var state := knight.enemy_state
	if state.runtime_state.has("relics"):
		return
	var slots: Array = []
	state.runtime_state.relics = slots
	var cells := c.map_data.get_all_cells()
	var front: Array[Vector2i] = []
	for cell in cells:
		if c.map_data.is_player_deployment_cell(cell):
			front.append(cell)
	var center := Vector2i(c.map_data.grid_columns / 2, c.map_data.grid_rows / 2)
	for index in (7 if state.curse_move != null else 6):
		var best := INF
		var choices: Array[Vector2i] = []
		for cell in cells:
			if not _free(c, cell) or front.has(cell):
				continue
			var penalty := 0.0
			for previous in slots:
				if c.map_data.get_distance(previous.cell, cell) < 2:
					penalty += 1000.0
			if index != 6 and (cell.y < center.y) != (index % 2 == 0):
				penalty += 15.0
			var distance := c.map_data.get_distance(cell, center if index in [2, 3, 6] else knight.cell)
			var minimum := 2
			if index < 2:
				minimum = 1
				distance = 99
				for start in front:
					distance = mini(distance, c.map_data.get_distance(cell, start))
			penalty += 5.0 * maxi(0, maxi(minimum - distance, distance - minimum - 1))
			var clear := false
			for t in c.get_opposing_units(knight):
				if t.is_deployed and c.targeting.has_line_of_sight(cell, t.cell):
					clear = true
					break
			if not clear:
				penalty += 1.0
			if penalty < best:
				best = penalty
				choices.clear()
			if penalty == best:
				choices.append(cell)
		if choices.is_empty():
			push_error("鬼灵骑士缺少初始遗兵落点 " + str(index))
			return
		var selected := choices[c.rng.randi_range(0, choices.size() - 1)]
		slots.append(_sleep(c, knight, index, selected))


static func _free(c: BattleController, cell: Vector2i) -> bool:
	if not c.map_data.is_valid_cell(cell) or c.get_unit_at_cell(cell) != null or c.get_battle_object_at_cell(cell) != null:
		return false
	return true


static func nearest(c: BattleController, start: Vector2i) -> Vector2i:
	if _free(c, start):
		return start
	var chosen := BattleHexGrid.INVALID_CELL
	var best := 999
	for cell in c.map_data.get_all_cells():
		if not _free(c, cell):
			continue
		var d := c.map_data.get_distance(start, cell)
		if d < best or (d == best and (cell.y < chosen.y or (cell.y == chosen.y and cell.x < chosen.x))):
			chosen = cell
			best = d
	return chosen


static func _sleep(c: BattleController, knight: BattleUnitState, index: int, start: Vector2i) -> BattleObjectState:
	var cell := nearest(c, start)
	var item := c.spawn_battle_object(BattleObjectDefinition.Kind.DORMANT_RELIC, cell)
	if item == null:
		push_error("没有可沉睡的遗兵位置 " + str(index))
		return null
	var role: StringName = ROLES[index]
	item.owner = knight
	item.owner_faction = knight.faction
	item.definition.display_name = "沉睡·" + str(NAMES[role])
	item.definition.description = "唤醒后4生命，范围%d。可与角色共格。" % int(RANGES[role])
	if role == &"codex":
		item.definition.description = "第4回合复制" + knight.enemy_state.curse_move.label + "。可与角色共格。"
	return item


static func wake(c: BattleController, knight: BattleUnitState, plan: EnemyIntentPlan) -> void:
	var state := knight.enemy_state
	var role: StringName = &"codex" if state.curse_move == plan.move else MOVES.get(plan.move.move_id, &"")
	if role.is_empty():
		return
	var slots: Array = state.runtime_state.get("relics", [])
	for index in slots.size():
		if ROLES[index] != role:
			continue
		var previous: Variant = slots[index]
		var origin: Vector2i = previous.cell
		if previous is BattleObjectState:
			c.battle_objects.erase(previous)
		var cell := nearest(c, origin)
		if cell == BattleHexGrid.INVALID_CELL:
			if previous is BattleObjectState:
				c.battle_objects.append(previous)
			plan.command_units.append(-1)
			continue
		var child := SpectralRelicBehavior.spawn(c, knight, index, cell, plan.round_locked)
		if child == null:
			push_error("唤醒遗兵失败 " + str(index))
			plan.command_units.append(-1)
			continue
		slots[index] = child
		plan.command_units.append(child.unit_id)


static func recipient(c: BattleController, knight: BattleUnitState) -> BattleUnitState:
	var plan := knight.enemy_state.intent_plan
	var index := plan.move_step - 1
	if index < 0 or index >= plan.command_units.size() or (plan.move == knight.enemy_state.curse_move and plan.declarations[0].completed_action_count == 0):
		return null
	for t in c.enemy_units:
		if t.unit_id == plan.command_units[index] and t.is_alive() and t.is_deployed and t.enemy_state.intent_plan.round_locked == plan.round_locked:
			return t
	return null


static func on_death(c: BattleController, unit: BattleUnitState) -> void:
	var state := unit.enemy_state
	if state.enemy_data.archetype_id == &"spectral_knight":
		for other in c.enemy_units:
			if other.is_alive() and other.combat_tags.has("spectral_relic") and other.enemy_state.runtime_state.owner_id == unit.unit_id:
				other.enemy_state.runtime_state.ordered = false
				c.lose_life(null, other, other.get_current_health(), "骑士消散")
	elif unit.combat_tags.has("spectral_relic"):
		var index := int(state.runtime_state.slot)
		state.runtime_state.ordered = false
		for owner in c.enemy_units:
			if owner.unit_id == state.runtime_state.owner_id:
				var slots: Array = owner.enemy_state.runtime_state.relics
				if slots[index] == unit:
					slots[index] = _sleep(c, owner, index, unit.cell)
				break


static func direction(c: BattleController, u: BattleUnitState, cell: Vector2i) -> int:
	var best := -1
	var result := 0
	for dir in 6:
		var line := BattleHexLines.cells(c.map_data, cell, dir, 4)
		var score := 10 * BattleHexLines.opponents(c, u, line).size() + line.size()
		if score > best:
			result = dir
			best = score
	return result
