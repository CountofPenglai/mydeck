extends RefCounted
class_name SpectralRelics

## 沉睡遗兵占物件位，不占角色位。每份编号只保存一个最新实体。
## 命令则归属骑士当轮计划，所以下轮的剑不会覆盖本轮尚未齐刺的枪。
const HEALTH := 5
const ROLES := [&"sword", &"sword", &"lance", &"lance", &"bolt", &"bolt", &"lance"]
const NAMES := {&"sword": "残剑", &"lance": "断枪", &"bolt": "朽弩"}
const RANGES := {&"sword": 2, &"lance": 6, &"bolt": 6}
const SPEEDS := {&"sword": 8, &"lance": 1, &"bolt": 9}
const MOVES := {&"spectral_dance": &"sword", &"spectral_charge": &"lance", &"spectral_volley": &"bolt"}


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
	for index in 6:
		var best := INF
		var choices: Array[Vector2i] = []
		for cell in cells:
			if not _free(c, cell) or front.has(cell):
				continue
			var penalty := 0.0
			for previous in slots:
				if c.map_data.get_distance(previous.cell, cell) < 2:
					penalty += 1000.0
			if (cell.y < center.y) != (index % 2 == 0):
				penalty += 15.0
			var distance := c.map_data.get_distance(cell, center if index in [2, 3] else knight.cell)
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
	var cell := start if c.get_battle_object_at_cell(start) == null else nearest(c, start)
	var item := c.spawn_battle_object(BattleObjectDefinition.Kind.DORMANT_RELIC, cell)
	if item == null:
		push_error("没有可沉睡的遗兵位置 " + str(index))
		return null
	var role: StringName = ROLES[index]
	item.owner = knight
	item.owner_faction = knight.faction
	item.definition.display_name = "沉睡·" + str(NAMES[role])
	item.definition.description = "唤醒后%d生命，范围%d。可与角色共格。" % [HEALTH, int(RANGES[role])]
	if role == &"lance":
		var age: Array = knight.enemy_state.runtime_state.get_or_add("sleeping_lances", [])
		age.erase(index)
		age.append(index)
	return item


static func wake(c: BattleController, knight: BattleUnitState, plan: EnemyIntentPlan) -> void:
	var state := knight.enemy_state
	var role: StringName = MOVES.get(plan.move.move_id, &"")
	if role.is_empty():
		return
	var slots: Array = state.runtime_state.get("relics", [])
	var targets := EnemyMoveWarning.locked_units(c, plan.declarations[0])
	var landings: Array[Vector2i] = []
	if role == &"lance" and not targets.is_empty():
		landings = SpectralKnightRules.predicted_landings(c, knight, SpectralKnightRules.charge(c, knight, targets[0]))
	for index in slots.size():
		if ROLES[index] != role:
			continue
		var previous: Variant = slots[index]
		var child := previous as BattleUnitState
		if previous is BattleObjectState:
			c.battle_objects.erase(previous)
			var cell := nearest(c, previous.cell)
			if cell == BattleHexGrid.INVALID_CELL:
				c.battle_objects.append(previous)
				continue
			child = SpectralRelicBehavior.spawn(c, knight, index, cell, plan.round_locked)
			if child == null:
				push_error("唤醒遗兵失败 " + str(index))
				c.battle_objects.append(previous)
				continue
			slots[index] = child
			EnemyActionCue.show(c, child, EnemyActionCue.WAKE, cell)
			if role == &"lance":
				state.runtime_state.sleeping_lances.erase(index)
		if child == null or not child.is_alive():
			continue
		var runtime := child.enemy_state.runtime_state
		runtime.ordered = false
		runtime.immediate = role == &"bolt" or (role == &"lance" and plan.command_units.is_empty())
		if role == &"lance":
			runtime.direction = direction(c, knight, child.cell, landings)
			if not runtime.immediate and not child.combat_tags.has("last_in_round"):
				child.combat_tags.append("last_in_round")
			elif runtime.immediate:
				child.combat_tags.erase("last_in_round")
		var move := child.enemy_state.enemy_data.moves[0]
		child.enemy_state.intent_plan = EnemyMovePlanner.commit(c, child, move, plan.round_locked, targets)
		plan.command_units.append(child.unit_id)


## 两道命令分别付费。断枪的第二道命令同时覆盖第二、第三把。
static func recipients(c: BattleController, knight: BattleUnitState) -> Array[BattleUnitState]:
	var plan := knight.enemy_state.intent_plan
	var result: Array[BattleUnitState] = []
	var index := plan.move_step - 1
	if index < 0 or index >= plan.command_units.size():
		return result
	var end := plan.command_units.size() if index == 1 else index + 1
	for i in range(index, end):
		for t in c.enemy_units:
			if t.unit_id == plan.command_units[i] and t.is_alive() and t.is_deployed and t.enemy_state.intent_plan.round_locked == plan.round_locked:
				result.append(t)
	return result


static func recipient(c: BattleController, knight: BattleUnitState) -> BattleUnitState:
	var live := recipients(c, knight)
	return null if live.is_empty() else live[0]


static func arrange(order: Array[BattleUnitState], round_number: int) -> void:
	for child: BattleUnitState in order.duplicate():
		if not child.combat_tags.has("spectral_relic") or not child.enemy_state.runtime_state.get("immediate", false):
			continue
		if child.enemy_state.intent_plan == null or child.enemy_state.intent_plan.round_locked != round_number:
			continue
		for owner in order:
			if owner.unit_id == child.enemy_state.runtime_state.owner_id:
				order.erase(child)
				var index := order.find(owner) + 1
				while index < order.size() and order[index].combat_tags.has("spectral_relic") and order[index].enemy_state.runtime_state.get("immediate", false):
					index += 1
				order.insert(index, child)
				break


static func throw_lance(c: BattleController, knight: BattleUnitState, origin: Vector2i, target: Vector2i) -> void:
	var cell := BattleForcedMovement.next_cell(target, BattleForcedMovement.direction_to(origin, target, false))
	if not c.map_data.is_valid_cell(cell) or c.get_battle_object_at_cell(cell) != null:
		return
	var slots: Array = knight.enemy_state.runtime_state.relics
	var index := slots.size()
	if slots.size() >= ROLES.size():
		var age: Array = knight.enemy_state.runtime_state.sleeping_lances
		if age.is_empty():
			return
		index = int(age.pop_front())
		c.battle_objects.erase(slots[index])
	var item := _sleep(c, knight, index, cell)
	if index == slots.size():
		slots.append(item)
	else:
		slots[index] = item


## 只有确实发起的攻击消耗唤醒，不把移动、待命或被取消的命令算成攻击。
static func after_attack(c: BattleController, unit: BattleUnitState) -> void:
	var root := c.resolution_runner.get_action_root()
	var finish := func():
		if unit.is_alive() and unit.is_deployed:
			c.lose_life(null, unit, unit.get_current_health(), "遗兵沉睡")
	if root == null:
		finish.call()
	else:
		root.collect_completion("relic:%d" % unit.unit_id, finish)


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
				if owner.is_alive() and slots[index] == unit:
					slots[index] = _sleep(c, owner, index, unit.cell)
				break


static func direction(c: BattleController, u: BattleUnitState, cell: Vector2i, landings: Array[Vector2i] = []) -> int:
	var best := -1
	var result := 0
	for dir in 6:
		var line := BattleHexLines.cells(c.map_data, cell, dir, 6)
		var score := 10 * BattleHexLines.opponents(c, u, line).size() + line.size()
		for point in landings:
			score += 100 * int(line.has(point))
		if score > best:
			result = dir
			best = score
	return result
