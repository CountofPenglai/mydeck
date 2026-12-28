extends RefCounted
class_name BattleHexCharge

## 冲锋的中心线、接触顺序和只读预警。格距按六边格计算，碰撞在边长为 1 的地图平面计算。
## steps 保留可能的冰面延长段。执行逐格重验占位和地表，不能把预报当作已发生的命中。
class Step:
	var cell: Vector2i
	var contacts: Array[Vector2i] = []


static func trace(c: BattleController, u: BattleUnitState, direction: int, length: int, origin := BattleHexGrid.INVALID_CELL, options: Dictionary = {}) -> Dictionary:
	if origin == BattleHexGrid.INVALID_CELL:
		origin = u.cell
	var toward := origin
	if direction >= 0 and direction < 6:
		toward = BattleHexGrid.axial_to_offset(BattleHexGrid.offset_to_axial(origin) + BattleHexGrid.AXIAL_DIRECTIONS[direction])
	return aim(c, u, toward, length, origin, options)


## 点名只锁人，直到出手才取实际方位。固定六向的招式通过 trace 明确传入方向。
static func towards(c: BattleController, u: BattleUnitState, target: BattleUnitState, length: int, origin := BattleHexGrid.INVALID_CELL, options: Dictionary = {}) -> Dictionary:
	if origin == BattleHexGrid.INVALID_CELL:
		origin = u.cell
	return aim(c, u, target.cell, length, origin, options)


static func aim(c: BattleController, u: BattleUnitState, toward: Vector2i, length: int, origin := BattleHexGrid.INVALID_CELL, options: Dictionary = {}) -> Dictionary:
	if origin == BattleHexGrid.INVALID_CELL:
		origin = u.cell
	var steps := sweep_steps(origin, toward, length + 2, float(options.get("width", 1)))
	# 宽冲锋的前缘可能提前接触下一格。整条中线用于判定强弱，命中范围仍取实际接触格。
	var axis: Array[Vector2i] = []
	for step in steps:
		axis.append(step.cell)
	var path: Array[Vector2i] = [origin]
	var cells: Array[Vector2i] = []
	var line := {"path": path, "cells": cells, "reef": false, "options": options, "length": length,
		"steps": steps, "axis": axis, "aim": toward, "direction": BattleHexGrid.direction_index(origin, toward), "progress": {}, "route": [origin]}
	var stop := false
	var extended := false
	var destroyed := {}
	var spent := {}
	var injuries := {}
	for index in steps.size():
		if stop or index >= length or not u.permits_steps(index + 1):
			break
		var step := steps[index]
		if options.get("ignore_terrain", false) and c.map_data.get_cell_kind(step.cell) == BattleMapData.CellKind.OUTSIDE:
			break
		var from: Vector2i = path.back()
		for guard in OpportunityStatus.sources(c, u, from, step.cell):
			if spent.has(guard):
				continue
			spent[guard] = true
			if BattleDamagePreview.intercepts(c, guard, u, injuries):
				stop = true
				break
		if stop:
			break
		for cell in step.contacts:
			var object := c.get_battle_object_at_cell(cell)
			if fixed_obstacle(c, cell, object):
				if options.get("ignore_terrain", false):
					continue
				line.reef = c.map_data.get_cell_kind(cell) == BattleMapData.CellKind.SOLID or object != null
				stop = true
				break
			cells.append(cell)
			line.progress[cell] = index + 1
			var other := occupant(c, u, cell)
			var piercing := bool(options.get("piercing", true))
			if other != null and not piercing and not options.get("ignore_units", false):
				stop = true
				break
			if object != null and object.can_be_damaged():
				if object_damage(c, u, object, options, axis.has(cell)) >= object.current_health:
					destroyed[cell] = true
				elif not crosses_objects(options):
					stop = true
					break
		if stop:
			break
		# route 保留每一步的几何位置，path 只记录可经过的地板。跨障仍要检查穿线。
		var previous: Vector2i = line.route.back()
		line.route.append(step.cell)
		var caught := c.trap_controller.crosses_hostile_tripwire(u, previous, step.cell)
		if not c.map_data.is_valid_cell(step.cell):
			if caught:
				break
			continue
		path.append(step.cell)
		if caught or BattleDamagePreview.entry_lethal(c, u, step.cell, injuries):
			break
		if not extended and extends_on_ice(c, u, step.cell):
			length += 2
			extended = true
	line.extended_length = length
	# 侧推先于落地。只改本次预判的占位，不能把已让开的末格当作仍有人。
	var shifted := {}
	line.shifted = shifted
	if int(options.get("push", 0)) > 0:
		for t in c.units:
			if t == u or not t.is_deployed or not t.is_alive() or not line.progress.has(t.cell):
				continue
			if not pushes(options, u, t, line.route.has(t.cell)):
				continue
			var next := BattleShoulderAside.projected_position(c, u, t, line)
			if next != t.cell:
				shifted[t.cell] = next
	# 回退只修正落脚点，实际经过的格子（含被占的末格）仍保留在 route 中。
	while path.size() > 1:
		var end: Vector2i = path.back()
		if not shifted.values().has(end):
			if BattlePathfinder.can_land(c, u, end):
				break
			# 仅在冲锋预期腾出该格时覆盖当前占位，不放宽地形限制。
			if destroyed.has(end) and occupant(c, u, end) == null:
				break
			if shifted.has(end):
				var obstacle := c.get_battle_object_at_cell(end)
				if obstacle == null or not obstacle.blocks_movement() or destroyed.has(end):
					break
		path.pop_back()
	return line


static func sweep_steps(origin: Vector2i, toward: Vector2i, count: int, width: float) -> Array[Step]:
	var result: Array[Step] = []
	var distance := BattleHexGrid.distance(origin, toward)
	if distance == 0:
		return result
	var start := BattleHexGrid.cell_to_map(origin, 1.0, Vector2.ZERO)
	var stride := (BattleHexGrid.cell_to_map(toward, 1.0, Vector2.ZERO) - start) / distance
	var axis := stride.normalized()
	var radius := (width + 1.0) * 0.5
	var candidates := {}
	for i in count:
		var step := Step.new()
		step.cell = BattleHexGrid.map_to_cell(start + stride * (i + 1), 1.0, Vector2.ZERO)
		result.append(step)
		# 邻域只用于枚举候选，实际命中取圆与扫掠矩形/末端半圆的首次接触位置。
		var ring := ceili((radius + 1.0) / 1.5)
		var center := BattleHexGrid.offset_to_axial(step.cell)
		for q in range(-ring, ring + 1):
			for r in range(maxi(-ring, -q - ring), mini(ring, -q + ring) + 1):
				var cell := BattleHexGrid.axial_to_offset(center + Vector2i(q, r))
				if candidates.has(cell):
					continue
				var delta := BattleHexGrid.cell_to_map(cell, 1.0, Vector2.ZERO) - start
				var ahead := delta.dot(axis)
				var side := absf(delta.cross(axis))
				if ahead <= 0.00001 or side > radius + 0.00001:
					continue
				var contact := maxf(0.0, ahead - sqrt(maxf(0, radius * radius - side * side))) / stride.length()
				if contact <= count + 0.00001:
					candidates[cell] = contact
	var ordered := candidates.keys()
	ordered.sort_custom(func(a, b): return candidates[a] < candidates[b])
	for cell in ordered:
		result[maxi(0, ceili(candidates[cell] - 0.00001) - 1)].contacts.append(cell)
	return result


## 【无视地形】单独授予跨物件能力，能否穿过角色仍由【贯穿】决定。
static func crosses_objects(options: Dictionary) -> bool:
	return options.get("piercing", true) or options.get("ignore_terrain", false)


static func fixed_obstacle(c: BattleController, cell: Vector2i, obj: BattleObjectState) -> bool:
	return not c.map_data.is_valid_cell(cell) or (obj != null and obj.blocks_movement() and not obj.can_be_damaged())


static func occupant(c: BattleController, u: BattleUnitState, cell: Vector2i) -> BattleUnitState:
	for other in c.units:
		if other != u and other.is_alive() and other.is_deployed and other.get_occupied_cells().has(cell):
			return other
	return null


static func extends_on_ice(c: BattleController, u: BattleUnitState, cell: Vector2i) -> bool:
	return not u.is_flying() and not c.druid_element_rules.is_surface_protected(u) and c.surface_state.get_ground_effect(cell) == BattleSurfaceState.Element.ICE


## 预览和逐格结算使用相同的侧推限制。有些冲锋只让敌人移位。
static func pushes(options: Dictionary, u: BattleUnitState, t: BattleUnitState, center: bool) -> bool:
	return int(options.get("push", 0)) > 0 and (center or not options.get("push_center_only", false)) \
		and (t.faction != u.faction or not options.get("push_enemies_only", false))


static func center_hits(line: Dictionary) -> Array[Vector2i]:
	var axis: Array[Vector2i] = line.axis
	return axis.filter(func(cell): return line.progress.has(cell))


static func weapon_bonus(options: Dictionary, center: bool) -> int:
	return int(options.center_bonus) if center and options.has("center_bonus") else int(options.get("bonus", 0))


static func direct_damage(c: BattleController, u: BattleUnitState, target: BattleUnitState, options: Dictionary, center: bool) -> int:
	var amount := int(options.get("center_base", options.base) if center else options.base)
	if not options.get("fixed", false):
		amount += u.get_damage_bonus({"controller": c, "target": target, "card": options.get("card"),
			"resolved_damage_type": options.get("damage_type", CardEnums.DamageType.STRENGTH)})
	return maxi(0, amount)


static func object_damage(c: BattleController, u: BattleUnitState, obj: BattleObjectState, options: Dictionary, center: bool) -> int:
	if options.has("base"):
		return direct_damage(c, u, null, options, center)
	var query := {"controller": c, "user": u, "card": options.get("card"), "equipment_slot": options.get("equipment_slot", ""), "target_object": obj}
	var profile := BattleDamagePreview.profile_for(query)
	var extra := weapon_bonus(options, center)
	var total := maxi(0, profile.primary_base_damage + profile.primary_damage_bonus + extra)
	if profile.add_offhand:
		total += maxi(0, profile.offhand_base_damage + profile.offhand_damage_bonus + extra)
	return total


static func resolve(context: Dictionary, line: Dictionary, on_finish: Callable = Callable()) -> void:
	BattleChargeResolution.new().start(context, line, on_finish)


static func area_strike(context: Dictionary, targets: Array, modifier: int, label: String, options: Dictionary = {}) -> void:
	var c := context.controller as BattleController
	c.strike_resolver.perform_area_strike(context, targets, modifier, label, options)
