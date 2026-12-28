extends RefCounted
class_name CathedralMoves

## 只在正式声明时写入组合间隔、锁定范围与小圣杯。查询不推进随机数，也不改变棋盘。
const MIRACLES := [&"god_blades", &"god_wing", &"god_shield", &"god_cup", &"god_rain", &"god_fall", &"god_strip", &"god_thirst"]
const CARDS := [CardIds.ENEMY_GOD_BLADES, CardIds.ENEMY_GOD_WING, CardIds.ENEMY_GOD_SHIELD, CardIds.ENEMY_GOD_CUP,
	CardIds.ENEMY_GOD_RAIN, CardIds.ENEMY_GOD_FALL, CardIds.ENEMY_GOD_STRIP, CardIds.ENEMY_GOD_THIRST]
const WARNED := [CardIds.ENEMY_PALADIN_PRESS, CardIds.ENEMY_PALADIN_DOUBLE, CardIds.ENEMY_PALADIN_VERDICT,
	CardIds.ENEMY_GOD_WING, CardIds.ENEMY_GOD_BLADES, CardIds.ENEMY_GOD_RAIN, CardIds.ENEMY_GOD_FALL, CardIds.ENEMY_GOD_CUP]
const PALADIN := {
	&"": {&"paladin_press": 50, &"paladin_double": 30, &"paladin_guard": 20},
	&"paladin_press": {&"paladin_press": 10, &"paladin_double": 50, &"paladin_guard": 40},
	&"paladin_double": {&"paladin_press": 50, &"paladin_double": 10, &"paladin_guard": 40},
	&"paladin_guard": {&"paladin_verdict": 100},
	&"paladin_verdict": {&"paladin_press": 50, &"paladin_double": 50},
}
const GROUP := {&"god_blades": "sword", &"god_rain": "sword", &"god_wing": "wing", &"god_fall": "wing",
	&"god_shield": "shield", &"god_strip": "shield", &"god_cup": "cup", &"god_thirst": "cup"}


static func record(u: BattleUnitState, id: StringName) -> void:
	var state := u.enemy_state.runtime_state
	if PALADIN.has(id) and not id.is_empty():
		state.paladin_last = id
	if not GROUP.has(id):
		return
	var group: String = GROUP[id]
	state.sword_due = group == "shield"
	# 圣剑是前次圣盾的后半组，不再推进其他组的间隔。
	if group == "sword":
		return
	var ages: Dictionary = state.get("miracle_ages", {"wing": 0, "shield": 0, "cup": 0})
	for key in ages:
		ages[key] = 0 if key == group else int(ages[key]) + 1
	state.miracle_ages = ages


static func permits(u: BattleUnitState, id: StringName) -> bool:
	if not GROUP.has(id) or CathedralBattle.has_badge(u, GROUP[id]) != (id in [&"god_blades", &"god_wing", &"god_shield", &"god_cup"]):
		return false
	var state := u.enemy_state.runtime_state
	if state.get("sword_due", false) or GROUP[id] == "sword":
		return state.get("sword_due", false) and GROUP[id] == "sword"
	if not state.has("miracle_ages"):
		return GROUP[id] == "wing"
	for group in state.miracle_ages:
		if state.miracle_ages[group] >= 4:
			return GROUP[id] == group
	return state.miracle_ages[GROUP[id]] > 0


static func weight(c: BattleController, u: BattleUnitState, id: StringName, base: float) -> float:
	var state := u.enemy_state.runtime_state
	if GROUP.has(id):
		var age := int(state.get("miracle_ages", {}).get(GROUP[id], 1))
		return 10.0 * pow(2.0, maxi(0, age - 1))
	if not PALADIN.has(id):
		return base
	var result := int(PALADIN[state.get("paladin_last", &"")].get(id, 0))
	if result == 0:
		return 0.0
	if id == &"paladin_double":
		var t := select_target(c, u, false)
		if t != null and BattleHexLines.opponents(c, u, double_line(c, u, t).cells).size() >= 2:
			result += 20
	if id == &"paladin_guard" and BastionInfantry.adjacent_count(c, u, u.cell) >= 2:
		result += 20
	return result


static func positioning(c: BattleController, u: BattleUnitState, _id: StringName, cell: Vector2i) -> float:
	var covered: Array[Vector2i] = []
	add_rays(c, cell, 6, covered)
	return 100.0 * BattleHexLines.opponents(c, u, covered).size()


## 迫阵不疾跑。先按全部可达位置的射程并集选第一仇恨，再给该目标找最短可达路径。
static func press(c: BattleController, u: BattleUnitState, next_turn: bool) -> Dictionary:
	var costs := EnemyMovementCosts.new(c, u, true, next_turn)
	var origins: Array[Vector2i] = [u.cell]
	if u.can_start_voluntary_movement() and u.can_use_action_category(CardEnums.ActionCategory.MOVE, {"controller": c}):
		origins.append_array(costs.reachable_cells(0))
	var threat: Array[Vector2i] = []
	var reach := u.get_attack_range()
	for origin in origins:
		for cell in c.map_data.get_cells_in_range(origin, reach):
			if not threat.has(cell):
				threat.append(cell)
	var candidates := BattleHexLines.opponents(c, u, threat)
	var target := EnemyTargetSelectionService.select(c, u, candidates) as BattleUnitState
	var landing_cell := u.cell
	var best := 9999
	if target != null:
		for origin in origins:
			if BattleHexGrid.distance(origin, target.cell) > reach:
				continue
			var path := c.get_movement_path(u, origin)
			var score := 0 if origin == u.cell else c._get_path_movement_cost(u, path)
			if score < best:
				landing_cell = origin
				best = score
	return {"cells": threat, "target": target, "landing": landing_cell, "costs": costs}


static func press_target(c: BattleController, u: BattleUnitState, origin: Vector2i, executing: bool) -> BattleUnitState:
	var targets := BattleHexLines.opponents(c, u, c.map_data.get_cells_in_range(origin, u.get_attack_range()))
	if executing:
		for t in targets:
			if t.unit_id == u.enemy_state.intent_plan.press_target:
				return t
		return null
	return EnemyTargetSelectionService.select(c, u, targets) as BattleUnitState


static func sharing(c: BattleController, u: BattleUnitState, target: BattleUnitState) -> Array[BattleUnitState]:
	if target == null:
		return []
	return BattleHexLines.opponents(c, u, c.map_data.get_cells_in_range(target.cell, 1))


static func double_line(c: BattleController, u: BattleUnitState, target: BattleUnitState, after_hit := Callable()) -> Dictionary:
	return BattleHexCharge.aim(c, u, target.cell, 5, u.cell, {"bonus": -2, "after_hit": after_hit})


static func grab(c: BattleController, u: BattleUnitState) -> BattleUnitState:
	var plan := u.enemy_state.intent_plan
	var adjacent := BattleHexLines.opponents(c, u, c.map_data.get_cells_in_range(u.cell, 1))
	var marked := adjacent.filter(func(t): return plan.paladin_marks.has(t.unit_id))
	for t in marked:
		if plan.declarations[0].target_ids.has(t.unit_id):
			return t
	return EnemyTargetSelectionService.select(c, u, marked) as BattleUnitState


static func landing(c: BattleController, u: BattleUnitState, t: BattleUnitState) -> Vector2i:
	var best := BattleHexGrid.INVALID_CELL
	var score := INF
	for cell in BattleHexGrid.neighbors(t.cell):
		if cell == u.cell or not BattlePathfinder.can_land(c, u, cell):
			continue
		var value := EnemyOpeningMovementPlanner.landing_damage(c, u, cell)
		if value < score:
			best = cell
			score = value
	return best


static func select_target(c: BattleController, u: BattleUnitState, wing: bool) -> BattleUnitState:
	var candidates: Array = []
	for t in c.get_opposing_units(u):
		if t.is_deployed and not c.is_unit_concealed(t) and (not wing or u.cell_distance_to(t) <= 7):
			candidates.append(t)
	return EnemyTargetSelectionService.select(c, u, candidates) as BattleUnitState


## 剑气只被固定地形截断。重叠格去重在每柄剑内部完成。
static func add_rays(c: BattleController, origin: Vector2i, reach: int, area: Array[Vector2i]) -> void:
	for direction in 6:
		for cell in BattleHexLines.cells(c.map_data, origin, direction, reach):
			if not area.has(cell):
				area.append(cell)


static func blades(c: BattleController, origin: Vector2i) -> Array[Vector2i]:
	var area := c.map_data.get_cells_in_range(origin, 2)
	var reach := c.map_data.grid_columns + c.map_data.grid_rows
	add_rays(c, origin, reach, area)
	if c.cathedral != null:
		for pillar in c.cathedral.pillars:
			if pillar.is_active():
				add_rays(c, pillar.cell, reach, area)
	return area


static func rain(c: BattleController, center: Vector2i) -> Array[Vector2i]:
	var area := c.map_data.get_cells_in_range(center, 2)
	add_rays(c, center, 4, area)
	return area


static func fall_options(u: BattleUnitState) -> Dictionary:
	return {"base": 14 - CharacterAttributeRules.get_damage_bonus(u.get_strength()), "width": 3, "push": 1}


static func fall_area(c: BattleController, line: Dictionary) -> Array[Vector2i]:
	var area: Array[Vector2i] = line.cells.duplicate()
	for cell in c.map_data.get_cells_in_range(line.path.back(), 2):
		if not area.has(cell):
			area.append(cell)
	return area


static func warn(c: BattleController, u: BattleUnitState, d: EnemyIntentDeclaration, id: StringName) -> void:
	d.target_visibility = EnemyIntentDeclaration.TargetVisibility.EXPLICIT
	d.target_source = EnemyIntentDeclaration.TargetSource.DECLARATION
	d.warning_origin = u.cell
	d.target_kind = EnemyIntentDeclaration.TargetKind.AREA
	match id:
		CardIds.ENEMY_PALADIN_DOUBLE, CardIds.ENEMY_GOD_WING:
			d.target_kind = EnemyIntentDeclaration.TargetKind.UNIT
			var t := select_target(c, u, id == CardIds.ENEMY_GOD_WING)
			if t != null:
				d.target_ids = PackedInt64Array([t.unit_id])
		CardIds.ENEMY_PALADIN_VERDICT:
			add_rays(c, u.cell, 6, d.warning_cells)
		CardIds.ENEMY_GOD_CUP:
			if c.cathedral != null:
				c.cathedral.place_cups(c, u)
		CardIds.ENEMY_GOD_RAIN:
			for t in c.get_opposing_units(u):
				if t.is_deployed:
					d.target_cells.append(t.cell)
		CardIds.ENEMY_GOD_FALL:
			var best := -1
			for direction in 6:
				var line := BattleHexCharge.trace(c, u, direction, 8, u.cell, fall_options(u))
				var area := fall_area(c, line)
				var score := BattleHexLines.opponents(c, u, area).size() * 100 + area.size()
				if score > best:
					best = score
					d.warning_direction = direction
					d.warning_cells = area
					d.target_cells = [line.path.back()]
					d.warning_path = line.cells


static func warning(c: BattleController, u: BattleUnitState, d: EnemyIntentDeclaration) -> Dictionary:
	var data := {"owner": u, "center": d.warning_origin, "cells": d.warning_cells.duplicate(), "label": d.card_label, "tracking": false}
	match d.card_id:
		CardIds.ENEMY_PALADIN_PRESS:
			var forecast := press(c, u, c.current_unit != u)
			data.cells = forecast.cells
			data.tracking = true
			data.participants = sharing(c, u, forecast.target)
			# 目标站在索敌边缘时，外侧相邻队友也会参与分摊。
			for ally: BattleUnitState in data.participants:
				if not data.cells.has(ally.cell):
					data.cells.append(ally.cell)
			if forecast.target != null:
				data.target = forecast.target
				data.center = forecast.target.cell
		CardIds.ENEMY_GOD_FALL:
			# 保留锁定的起点与方向，只按当前截停、侧推和地表更新落点与坠击范围。
			if d.warning_origin != u.cell:
				return {}
			var line := BattleHexCharge.trace(c, u, d.warning_direction, 8, u.cell, fall_options(u))
			data.cells = fall_area(c, line)
			data.charge_cells = line.cells
			data.landing = line.path.back()
		CardIds.ENEMY_GOD_BLADES:
			data.cells = blades(c, d.warning_origin)
		CardIds.ENEMY_GOD_CUP:
			if c.cathedral != null:
				for cup in c.cathedral.cups:
					if cup.is_active():
						data.cells.append(cup.cell)
		CardIds.ENEMY_GOD_RAIN:
			data.counts = {}
			for center in d.target_cells:
				for cell in rain(c, center):
					if not data.cells.has(cell):
						data.cells.append(cell)
					data.counts[cell] = int(data.counts.get(cell, 0)) + 1
		CardIds.ENEMY_GOD_WING, CardIds.ENEMY_PALADIN_DOUBLE:
			var named := EnemyMoveWarning.locked_units(c, d)
			if named.is_empty():
				return {}
			var t := named[0]
			data.tracking = true
			data.target = t
			data.center = t.cell
			if d.card_id == CardIds.ENEMY_GOD_WING:
				data.cells = c.map_data.get_cells_in_range(t.cell, 2)
				data.wing_impact = true
			else:
				var line := double_line(c, u, t)
				data.cells = line.cells
				data.landing = line.path.back()
				data.grab = c.map_data.get_cells_in_range(data.landing, 1)
	return data if not data.cells.is_empty() else {}
