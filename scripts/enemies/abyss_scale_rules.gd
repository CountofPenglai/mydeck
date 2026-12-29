extends RefCounted
class_name AbyssScaleRules

## 转阶段只读取已完成死亡检查的场面，正在执行的招式保持原段数和目标。
const SINK_RADIUS := 2


static func active(c: BattleController) -> BattleUnitState:
	for t in c.enemy_units:
		if t.is_deployed and t.is_alive() and t.enemy_state != null and t.enemy_state.enemy_data.archetype_id == &"abyss_scale":
			return t
	return null


static func frenzy(u: BattleUnitState) -> bool:
	return u.enemy_state.runtime_state.get("frenzy", false)


static func after_settlement(c: BattleController) -> void:
	var u := active(c)
	if u == null or frenzy(u):
		return
	var victims := c.get_opposing_units(u).filter(func(t): return t.is_deployed and t.is_alive() and t.get_current_health() * 4 <= t.get_max_health() and c.surface_state.is_water(t.cell))
	if victims.is_empty():
		return
	var near := victims.filter(func(t): return u.cell_distance_to(t) <= 4)
	var selected := EnemyTargetSelectionService.select(c, u, near if not near.is_empty() else victims) as BattleUnitState
	var state := u.enemy_state
	state.runtime_state.frenzy = true
	var marker := StatusEffect.new()
	marker.status_id = "frenzy"
	marker.display_name = "血腥狂潮"
	u.add_status(marker)
	var previous := state.intent_plan
	var move := ChapterOneEnemyRules.move_for(u, &"abyss_gluttony")
	var upcoming := EnemyMovePlanner.commit(c, u, move, c.battle_round + 1, [selected])
	if c.current_unit == u and previous != null and previous.turn_started:
		state.runtime_state["next_feast"] = upcoming
	else:
		state.intent_plan = upcoming
	c._emit_log("渊鳞进入血腥狂潮，饕餮之业点名%s。" % selected.get_display_name())


static func is_deck(c: BattleController, cell: Vector2i) -> bool:
	return is_deck_tile(c.map_data, cell, c.surface_state.get_terrain(cell))


static func is_deck_tile(map: BattleMapData, cell: Vector2i, terrain: int) -> bool:
	return map.is_player_deployment_cell(cell) and terrain != BattleSurfaceState.Terrain.ABYSS


static func sink(c: BattleController, u: BattleUnitState, cells: Array[Vector2i]) -> void:
	for cell in cells:
		if is_deck(c, cell):
			c.surface_state.set_terrain(cell, BattleSurfaceState.Terrain.ABYSS, false)
			if not c.surface_state.is_water(cell):
				c.apply_base_surface_element(cell, BattleSurfaceState.Element.WATER, {"source": u})


## 六边格轴坐标旋转 120°。不取整到最近的六向，否则斜线首冲和折返会错开。
static func turn_heading(heading: Vector2i, turn: int) -> Vector2i:
	var third := -heading.x - heading.y
	return Vector2i(heading.y, third) if turn > 0 else Vector2i(third, heading.x)


static func charge_line(c: BattleController, u: BattleUnitState, origin: Vector2i, heading: Vector2i) -> Dictionary:
	var aim := BattleHexGrid.axial_to_offset(BattleHexGrid.offset_to_axial(origin) + heading)
	return BattleHexCharge.aim(c, u, aim, 6, origin, {"bonus": 4})


## 同等命中次数时取顺时针。权重按不同目标数计算，选边按总命中次数计算。
static func route(c: BattleController, u: BattleUnitState, t: BattleUnitState, count: int) -> Dictionary:
	var best := {"turn": -2, "hits": -1, "distinct": 0}
	for side in [-2, 2]:
		var origin := u.cell
		var heading := BattleHexGrid.offset_to_axial(t.cell) - BattleHexGrid.offset_to_axial(origin)
		var seen := {}
		var hits := 0
		for i in count:
			var line := charge_line(c, u, origin, heading)
			for victim in BattleHexLines.opponents(c, u, line.cells):
				seen[victim] = true
				hits += 1
			if line.reef:
				break
			origin = line.path.back()
			heading = turn_heading(heading, side)
		if hits > best.hits:
			best = {"turn": side, "hits": hits, "distinct": seen.size()}
	return best


static func lock_turn(c: BattleController, u: BattleUnitState, plan: EnemyIntentPlan, t: BattleUnitState) -> void:
	plan.abyss_turn = route(c, u, t, plan.declarations.size()).turn
	for i in range(1, plan.declarations.size()):
		var step := plan.declarations[i]
		step.target_visibility = EnemyIntentDeclaration.TargetVisibility.EXPLICIT
		step.target_kind = EnemyIntentDeclaration.TargetKind.AREA
		step.card_label = "狂澜折返·" + ("右转" if plan.abyss_turn < 0 else "左转")


static func charge_warning(c: BattleController, u: BattleUnitState, d: EnemyIntentDeclaration) -> Dictionary:
	var p := u.enemy_state.intent_plan
	var last := p.declarations.find(d)
	if last < p.move_step or p.followup_cancelled or p.abyss_turn == 0:
		return {}
	var origin := u.cell
	var heading := p.declarations[p.move_step].charge_heading
	if heading != Vector2i.ZERO:
		origin = p.declarations[p.move_step].warning_origin
	elif p.move_step == 0:
		var named := EnemyMoveWarning.locked_units(c, p.declarations[0])
		if named.is_empty():
			return {}
		heading = BattleHexGrid.offset_to_axial(named[0].cell) - BattleHexGrid.offset_to_axial(origin)
	else:
		var previous := p.declarations[p.move_step - 1]
		if previous.status != &"completed":
			return {}
		heading = turn_heading(previous.charge_heading, p.abyss_turn)
	for i in range(p.move_step, last + 1):
		var line := charge_line(c, u, origin, heading)
		if i == last:
			return {"owner": u, "center": origin, "cells": line.cells, "tracking": true,
				"label": d.card_label, "charge_index": i + 1, "origin": origin, "landing": line.path.back(),
				"reef": line.reef, "cancels_return": line.reef and i + 1 < p.declarations.size()}
		if line.reef:
			return {}
		origin = line.path.back()
		heading = turn_heading(heading, p.abyss_turn)
	return {}


static func maw_center(c: BattleController, u: BattleUnitState) -> Vector2i:
	var top := EnemyTargetSelectionService.select(c, u, c.get_opposing_units(u).filter(func(t): return t.is_deployed)) as BattleUnitState
	var best := u.cell
	var score := -INF
	for cell in c.map_data.get_all_cells():
		var count := BattleHexLines.opponents(c, u, c.map_data.get_cells_in_range(cell, 3)).size()
		var value := count * 100 - (c.map_data.get_distance(cell, top.cell) if top != null else 0)
		if value > score:
			best = cell
			score = value
	return best


static func maw_target(c: BattleController, u: BattleUnitState, d: EnemyIntentDeclaration) -> BattleUnitState:
	var legal: Array[BattleUnitState] = []
	for t in BattleHexLines.opponents(c, u, d.warning_cells):
		if not c.is_unit_concealed(t) and not BattleApproachPath.adjacent(c, u, u.cell, t.cell, c.map_data.grid_columns * c.map_data.grid_rows).is_empty():
			legal.append(t)
	return EnemyTargetSelectionService.select(c, u, legal) as BattleUnitState


static func sink_center(c: BattleController, u: BattleUnitState, centers: Array) -> Vector2i:
	var best := BattleHexGrid.INVALID_CELL
	var score := -1
	for cell in centers:
		var victims := BattleHexLines.opponents(c, u, c.map_data.get_cells_in_range(cell, SINK_RADIUS))
		var target := c.get_unit_at_cell(cell)
		var occupied := victims.has(target)
		var value := 2 * victims.size() + int(occupied)
		if value > score or (value == score and occupied and EnemyTargetSelectionService.precedes(c, u, target, c.get_unit_at_cell(best))):
			score = value
			best = cell
	return best


static func hide_score(c: BattleController, u: BattleUnitState, cell: Vector2i) -> float:
	return float(EnemyTendencyRules.nearest_distance(c, u, cell))


static func weight(c: BattleController, u: BattleUnitState, id: StringName, targets: Array, _base: float) -> float:
	var second := frenzy(u)
	if u.is_stealthed():
		return 10.0 if id == &"abyss_charge" or id == (&"abyss_hunt" if second else &"abyss_sink") else 0.0
	var same := u.enemy_state.last_move_id == id
	var value := 10.0
	match id:
		&"abyss_charge":
			var t := EnemyTargetSelectionService.select(c, u, targets) as BattleUnitState
			if t == null:
				return 0.0
			value += 5 * int(second) + 5 * int(route(c, u, t, 3 if second else 2).distinct >= 2)
		&"abyss_sink":
			if second:
				return 0.0
			var cell := sink_center(c, u, targets)
			value += 5 * int(BattleHexLines.opponents(c, u, c.map_data.get_cells_in_range(cell, SINK_RADIUS)).size() >= 2)
		&"abyss_maw":
			if not second or same:
				return 0.0
			return 20.0 if BattleHexLines.opponents(c, u, c.map_data.get_cells_in_range(maw_center(c, u), 3)).size() >= 3 else 10.0
		&"abyss_hunt":
			for t in targets:
				var ratio := EnemyTendencyRules.health_ratio(t)
				value = maxf(value, 20.0 if ratio <= 0.25 and second else (15.0 if ratio <= 0.5 else 10.0))
		&"abyss_hide":
			if second and same:
				return 0.0
			var close := BattleHexLines.opponents(c, u, c.map_data.get_cells_in_range(u.cell, 2)).size() >= 2
			return (5.0 if second else 10.0) * (2.0 if close else 1.0)
		_:
			return 0
	return value * (0.5 if same else 1.0)
