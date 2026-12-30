extends RefCounted
class_name SunkenHuntCoordination

## 循环只在双方本轮回合均已结束后推进。猎手始终在沉锚者制定完毕后再决定配合目标。
const ANCHOR := &"sunken_anchor"
const HUNTER := &"drowned_hunter"


static func declaration_order(units: Array[BattleUnitState]) -> Array[BattleUnitState]:
	var result := units.duplicate()
	result.sort_custom(func(a: BattleUnitState, b: BattleUnitState) -> bool:
		var aa := ChapterOneEnemyRules._id(a) == ANCHOR
		var ba := ChapterOneEnemyRules._id(b) == ANCHOR
		return aa if aa != ba else a.unit_id < b.unit_id)
	return result


static func partner(c: BattleController, u: BattleUnitState) -> BattleUnitState:
	var wanted := HUNTER if ChapterOneEnemyRules._id(u) == ANCHOR else ANCHOR
	for ally in c.enemy_units:
		if ally.is_alive() and ally.is_deployed and ChapterOneEnemyRules._id(ally) == wanted:
			return ally
	return null


static func lock(c: BattleController, u: BattleUnitState) -> void:
	var ally := partner(c, u)
	var state := u.enemy_state
	if ally == null:
		state.runtime_state.erase("hunt_done")
		state.intent_plan = EnemyMovePlanner.declare(c, u, c.battle_round + 1)
	elif state.intent_plan == null or state.intent_plan.move == null:
		state.intent_plan = EnemyMovePlanner.declare(c, u, c.battle_round + 1)
	else:
		state.runtime_state.hunt_done = true
		state.intent_plan.finish()
		if not ally.enemy_state.runtime_state.get("hunt_done", false):
			return
		var owner := u if ChapterOneEnemyRules._id(u) == ANCHOR else ally
		var hunter := ally if owner == u else u
		# 投锚前的接近不占组合轮次。已经点名后被玩家躲开或打断，仍正常推进。
		var next := int(owner.enemy_state.runtime_state.get("hunt_round", 0))
		if owner.enemy_state.last_move_id != &"sprint_close":
			next = (next + 1) % 3
		for member in [owner, hunter]:
			member.enemy_state.runtime_state.hunt_round = next
			member.enemy_state.runtime_state.erase("hunt_done")
			member.enemy_state.intent_plan = EnemyMovePlanner.declare(c, member, c.battle_round + 1)
	c.state_changed.emit()


static func next_id(c: BattleController, u: BattleUnitState) -> StringName:
	var state := u.enemy_state
	var stage := int(state.runtime_state.get("hunt_round", 0))
	if ChapterOneEnemyRules._id(u) == ANCHOR:
		if partner(c, u) == null:
			return &"anchor_recall" if state.runtime_state.get("solo_last", &"") == &"anchor_call" else &"anchor_call"
		return [&"anchor_throw", &"anchor_call", &"anchor_recall"][stage]
	if partner(c, u) == null:
		if skewered(c, u) != null:
			return &"hunter_extract"
		return &"hunter_stab" if state.runtime_state.get("solo_last", &"") == &"hunter_spear" else &"hunter_spear"
	if stage == 2:
		return &"hunter_extract" if skewered(c, u) != null else &"hunter_stab"
	return &"hunter_net" if stage == 0 else &"hunter_spear"


static func candidate(c: BattleController, u: BattleUnitState, costs: EnemyMovementCosts) -> EnemyDecisionNode:
	var id := next_id(c, u)
	var move := ChapterOneEnemyRules.move_for(u, id)
	var targets := EnemyMovePlanner.reachable(c, u, move, costs)
	# 点名本身不限距离。仅在制定时按真实碰撞点筛选，不能在执行时换目标。
	if id == &"anchor_throw":
		targets = targets.filter(func(t): return trajectory(c, u, t).area.has(t.cell))
	elif id == &"hunter_net":
		var owner := partner(c, u)
		if owner.enemy_state.last_move_id == &"sprint_close":
			return null
	elif id == &"anchor_call" and partner(c, u) == null:
		if BattleHexLines.opponents(c, u, c.map_data.get_cells_in_range(u.cell, 3)).is_empty():
			return null
	if targets.is_empty() and id in [&"anchor_throw", &"hunter_net", &"hunter_spear", &"hunter_stab"]:
		return null
	return EnemyDecisionNode.leaf(id, 1.0, {"move": move, "targets": targets})


static func net_target(c: BattleController, hunter: BattleUnitState, targets: Array) -> BattleUnitState:
	var owner := partner(c, hunter)
	if owner != null and owner.enemy_state.intent_plan != null:
		for d in owner.enemy_state.intent_plan.declarations:
			if d.card_id == CardIds.ENEMY_ANCHOR_THROW:
				for t in targets:
					if d.target_ids.has(t.unit_id):
						return t
	return EnemyTargetSelectionService.select(c, hunter, targets) as BattleUnitState


static func mark_id(hunter: BattleUnitState) -> String:
	return "skewered_" + str(hunter.unit_id)


static func skewered(c: BattleController, hunter: BattleUnitState) -> BattleUnitState:
	for t in c.get_opposing_units(hunter):
		if t.is_deployed and t.is_alive() and t.has_status(mark_id(hunter)):
			return t
	return null


static func clear_marks(c: BattleController, hunter: BattleUnitState) -> void:
	for t in c.units:
		t.remove_status(mark_id(hunter))


static func on_death(c: BattleController, u: BattleUnitState) -> void:
	var ally := partner(c, u)
	if ChapterOneEnemyRules._id(u) == HUNTER:
		clear_marks(c, u)
		if ally != null:
			collect(c, ally)
	else:
		collect(c, u)
	if ally != null and ally.enemy_state.runtime_state.get("hunt_done", false):
		lock(c, ally)


static func anchor(c: BattleController, owner: BattleUnitState) -> BattleObjectState:
	for obj in c.battle_objects:
		if obj.owner == owner and obj.is_active() and obj.definition.kind == BattleObjectDefinition.Kind.LAKE_ANCHOR:
			return obj
	return null


static func collect(c: BattleController, owner: BattleUnitState) -> void:
	var obj := anchor(c, owner)
	if obj != null:
		obj.destroyed = true
		obj.current_health = 0
		lost_anchor(owner)
		c.state_changed.emit()


static func lost_anchor(owner: BattleUnitState) -> void:
	var plan := owner.enemy_state.intent_plan
	if plan == null or plan.declarations.is_empty():
		return
	var d := plan.declarations[0]
	if d.status != &"pending":
		return
	if d.card_id == CardIds.ENEMY_ANCHOR_CALL:
		d.warning_cells.clear()
		d.card_label = "深湖呼唤（巨锚已毁）"
	if d.card_id == CardIds.ENEMY_ANCHOR_RECALL:
		d.card_label = "绞索回收·近身横扫"
		d.warning_direction = 0
		plan.anchor_sweep = true


## 猎手移开后原格不再挡锚。只为尚未出手的点名投锚留出通道。
static func pending_throw_lane(c: BattleController, owner: BattleUnitState) -> Array[Vector2i]:
	var plan := owner.enemy_state.intent_plan
	if plan == null:
		return []
	for d in plan.declarations:
		if d.card_id != CardIds.ENEMY_ANCHOR_THROW or d.status != &"pending":
			continue
		var targets := EnemyMoveWarning.locked_units(c, d)
		if not targets.is_empty():
			return _throw_line(owner, targets[0])
	return []


static func _throw_line(u: BattleUnitState, target: BattleUnitState) -> Array[Vector2i]:
	return BattleHexGrid.line(u.cell, target.cell).slice(1, 6)


## 碰撞点决定震荡，落锚另沿投掷路径从末端向前查找。
static func trajectory(c: BattleController, u: BattleUnitState, target: BattleUnitState) -> Dictionary:
	var path: Array[Vector2i] = []
	var end := u.cell
	var victim: BattleUnitState
	# 投向点名者当前格，越出射程时仍沿同一条线飞满五格。途中可以替队友拦锚。
	for cell in _throw_line(u, target):
		if c.map_data.get_cell_kind(cell) == BattleMapData.CellKind.OUTSIDE:
			break
		end = cell
		if not c.map_data.is_valid_cell(cell):
			break
		victim = c.get_unit_at_cell(cell)
		if victim != null or c.get_battle_object_at_cell(cell) != null:
			break
		path.append(cell)
	return {"path": path, "impact": end, "direct": victim, "area": c.map_data.get_cells_in_range(end, 2)}


static func place(c: BattleController, u: BattleUnitState, path: Array[Vector2i], context: Dictionary) -> void:
	if not u.is_alive() or partner(c, u) == null:
		return
	for i in range(path.size() - 1, -1, -1):
		var cell := path[i]
		if not KrakenAbility.can_spawn(c, cell):
			continue
		var obj := c.spawn_battle_object(BattleObjectDefinition.Kind.LAKE_ANCHOR, cell)
		if obj != null:
			obj.owner = u
			obj.owner_faction = u.faction
			obj.combat_tags = ["enemy", "minion", "summon"]
			obj.threat_level = 0
			FishPriestTideEffect.flood(context, c.map_data.get_cells_in_range(cell, 1))
		return


static func sweep(c: BattleController, u: BattleUnitState, side: int) -> Dictionary:
	var obj := anchor(c, u)
	var radius := 1 if obj == null else c.map_data.get_distance(u.cell, obj.cell)
	var axis := Vector2.ZERO if obj == null else c.map_data.cell_to_map(obj.cell) - c.map_data.cell_to_map(u.cell)
	var area: Array[Vector2i] = []
	var outer: Array[Vector2i] = []
	for cell in c.map_data.get_cells_in_range(u.cell, radius):
		if cell == u.cell:
			continue
		if obj != null:
			var angle := side * axis.angle_to(c.map_data.cell_to_map(cell) - c.map_data.cell_to_map(u.cell))
			if angle < -0.0001 or angle > TAU / 3.0 + 0.0001:
				continue
		area.append(cell)
		if c.map_data.get_distance(u.cell, cell) == radius:
			outer.append(cell)
	return {"area": area, "outer": outer}


static func publish(c: BattleController, u: BattleUnitState, plan: EnemyIntentPlan, d: EnemyIntentDeclaration) -> void:
	var obj := anchor(c, u)
	if d.card_id == CardIds.ENEMY_ANCHOR_CALL:
		if partner(c, u) == null:
			d.partner_id = u.unit_id
			d.warning_origin = u.cell
		elif obj != null:
			d.partner_id = obj.object_id
			d.warning_origin = obj.cell
		else:
			d.card_label = "深湖呼唤（场上无锚）"
			return
		d.warning_cells = c.map_data.get_cells_in_range(d.warning_origin, 3)
	elif obj == null:
		plan.anchor_sweep = true
		d.card_label = "绞索回收·近身横扫"
	else:
		var left := BattleHexLines.opponents(c, u, sweep(c, u, -1).area)
		var right := BattleHexLines.opponents(c, u, sweep(c, u, 1).area)
		d.warning_direction = -1 if left.size() > right.size() else 1


static func position(c: BattleController, u: BattleUnitState, cell: Vector2i, id: StringName, targets: Array) -> float:
	if id == &"anchor_recall":
		return 20.0 * BattleHexLines.opponents(c, u, BattleHexGrid.neighbors(cell)).size()
	if id != &"hunter_extract" or targets.is_empty():
		return 0.0
	var owner := partner(c, u)
	if owner == null or anchor(c, owner) == null:
		return 0.0
	var d := owner.enemy_state.intent_plan.declarations[0]
	if d.card_id != CardIds.ENEMY_ANCHOR_RECALL or d.status != &"pending":
		return 0.0
	var landing := BattleForcedMovement.projected_pull(c, targets[0], cell, 2, u)
	return 100.0 if sweep(c, owner, d.warning_direction).outer.has(landing) else 0.0
