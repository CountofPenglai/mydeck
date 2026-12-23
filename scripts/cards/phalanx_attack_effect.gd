extends CardEffect
class_name PhalanxAttackEffect

## 响钟锁格，压舷和重槌锁人。预告与出手共用同一份几何，实际伤害按命中区域分档。
@export var base_damage := 0
const PRESS_STEPS := 2
const SHOCK_DAMAGE := 8
const INNER_DAMAGE := 6


static func rings(map: BattleMapData, center: Vector2i) -> Array[Vector2i]:
	var result := map.get_cells_in_range(center, 4)
	result.erase(center)
	return result


static func press_path(c: BattleController, u: BattleUnitState, t: BattleUnitState) -> Array[Vector2i]:
	var limit := PRESS_STEPS
	while limit > 0 and not u.permits_steps(limit, c.current_unit != u):
		limit -= 1
	return BattleApproachPath.adjacent(c, u, u.cell, t.cell, limit)


static func aimed(map: BattleMapData, origin: Vector2i, target: Vector2i, id: StringName) -> Dictionary:
	var direction := BattleHexGrid.direction_index(origin, target)
	if id == CardIds.ENEMY_PHALANX_PRESS:
		return {"area": BattleHexLines.cells(map, origin, direction, 1, 3)}
	var line := BattleHexLines.cells(map, origin, direction, 5)
	var area := line.duplicate()
	if not line.is_empty():
		for cell in map.get_cells_in_range(line.back(), 1):
			if not area.has(cell):
				area.append(cell)
	return {"area": area, "line": line}


static func forecast(c: BattleController, u: BattleUnitState, t: BattleUnitState, id: StringName) -> Dictionary:
	var origin := u.cell
	if id == CardIds.ENEMY_PHALANX_PRESS:
		var path := press_path(c, u, t)
		if path.is_empty():
			var empty: Array[Vector2i] = []
			return {"area": empty}
		origin = path.back()
	return aimed(c.map_data, origin, t.cell, id)


func validates_target_geometry(_context: Dictionary = {}) -> bool:
	return true


func are_targets_valid(context: Dictionary = {}, targets: Array = [], _write_log: bool = true) -> bool:
	var u := context.get("user") as BattleUnitState
	var c := context.get("controller") as BattleController
	var card := context.get("card") as CardData
	if c == null or u == null or card == null or targets.size() != 1:
		return false
	if card.card_id == CardIds.ENEMY_PHALANX_ECHO:
		return targets[0] == u
	var t := targets[0] as BattleUnitState
	if t == null or not t.is_alive() or not t.is_deployed or t.faction == u.faction:
		return false
	if card.card_id == CardIds.ENEMY_PHALANX_PRESS:
		var origin: Vector2i = context.get("targeting_origin", u.cell)
		var path := BattleApproachPath.adjacent(c, u, origin, t.cell, PRESS_STEPS)
		return not path.is_empty() and u.permits_steps(path.size() - 1, context.get("planning_move", false))
	# 点名后即使目标移出射程也朝其新方位落槌，可以斜向闪避。
	var plan := u.enemy_state.intent_plan
	var declaration := context.get("declaration", plan.pending_declaration) as EnemyIntentDeclaration
	if declaration != null and declaration.card_id == card.card_id and declaration.target_ids.has(t.unit_id):
		return true
	return c.map_data.get_distance(context.get("targeting_origin", u.cell), t.cell) <= card.card_range


func resolves_hostility_per_target() -> bool:
	return true


func _zones(context: Dictionary, targets: Array) -> Dictionary:
	var u := context.user as BattleUnitState
	var c := context.controller as BattleController
	var card := context.card as CardData
	if card.card_id == CardIds.ENEMY_PHALANX_ECHO:
		var d := u.enemy_state.intent_plan.pending_declaration
		if d == null:
			return {}
		return {"area": d.warning_cells, "inner": c.map_data.get_cells_in_range(d.warning_origin, 1)}
	return forecast(c, u, targets[0], card.card_id)


func _victims(context: Dictionary, zones: Dictionary) -> Array[BattleUnitState]:
	var u := context.user as BattleUnitState
	var victims: Array[BattleUnitState] = []
	for unit in context.controller.units:
		if unit == u or not unit.is_deployed or not unit.is_alive():
			continue
		if unit.faction == u.faction and not zones.has("line"):
			continue
		if _overlaps(unit, zones.get("area", [])):
			victims.append(unit)
	return victims


func _overlaps(unit: BattleUnitState, area: Array) -> bool:
	for cell in unit.get_occupied_cells():
		if area.has(cell):
			return true
	return false


func get_target_declaration(context: Dictionary = {}, targets: Array = []) -> Array[BattleUnitState]:
	if targets.size() != 1:
		return []
	return _victims(context, _zones(context, targets))


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var u := context.user as BattleUnitState
	var c := context.controller as BattleController
	var card := context.card as CardData
	if not are_targets_valid(context, targets, false):
		return
	if card.card_id != CardIds.ENEMY_PHALANX_PRESS:
		_hit(context, _zones(context, targets))
		return
	var movement := BattleCardPathMovement.execute(c, u, press_path(c, u, targets[0]), card.card_name)
	c.enqueue_effect(func():
		if movement.reached and u.is_alive() and targets[0].is_alive() and targets[0].is_deployed:
			_hit(context, aimed(c.map_data, u.cell, targets[0].cell, card.card_id)), [], 0, "压舷挥击", context)


func _hit(context: Dictionary, zones: Dictionary) -> void:
	var u := context.user as BattleUnitState
	var c := context.controller as BattleController
	var card := context.card as CardData
	c.resolution_runner.begin_attack_scope()
	for unit in _victims(context, zones):
		# 多格角色只结算一次。槌线与末端震荡重叠时按槌线计算。
		var inner := zones.has("inner") and _overlaps(unit, zones.inner)
		var damage := INNER_DAMAGE if inner else base_damage
		if zones.has("line") and not _overlaps(unit, zones.line):
			damage = SHOCK_DAMAGE
		var bonus := u.get_damage_bonus({"controller": c, "card": card, "target": unit, "resolved_damage_type": CardEnums.DamageType.STRENGTH})
		c.apply_damage(u, unit, damage + bonus, card.card_name, {"source_card": card, "attack": true})
		if (inner or card.card_id == CardIds.ENEMY_PHALANX_PRESS) and unit.is_alive() and not c.is_hostile_action_cancelled(u, unit):
			unit.add_status(StunStatus.new())
	c.resolution_runner.end_attack_scope()
