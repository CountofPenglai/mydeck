extends CardEffect
class_name PhalanxAttackEffect

## 钟沿与直线只承诺朝向，响钟承诺整片地格。预警、受击目标及伤害共用相同范围。
@export var base_damage := 0


static func rings(map: BattleMapData, center: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for cell in map.get_cells_in_range(center, 3):
		if map.get_distance(cell, center) >= 2:
			result.append(cell)
	return result


static func aimed(map: BattleMapData, origin: Vector2i, target: Vector2i, id: StringName) -> Array[Vector2i]:
	var direction := BattleHexGrid.direction_index(origin, target)
	if id == CardIds.ENEMY_PHALANX_HAMMER:
		return BattleHexLines.cells(map, origin, direction, 5)
	return BattleHexLines.cells(map, origin, direction, 1, 3)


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
	# 点名后离开槌线仍然向其方位落槌，压舷则需要走到相邻格。
	if card.card_id == CardIds.ENEMY_PHALANX_HAMMER:
		var plan := u.enemy_state.intent_plan
		var declaration := context.get("declaration", plan.pending_declaration) as EnemyIntentDeclaration
		if declaration != null and declaration.card_id == card.card_id and declaration.target_ids.has(t.unit_id):
			return true
	return c.map_data.get_distance(context.get("targeting_origin", u.cell), t.cell) <= card.card_range


func resolves_hostility_per_target() -> bool:
	return true


func get_target_declaration(context: Dictionary = {}, targets: Array = []) -> Array[BattleUnitState]:
	var u := context.get("user") as BattleUnitState
	var c := context.get("controller") as BattleController
	var card := context.get("card") as CardData
	var victims: Array[BattleUnitState] = []
	if c == null or u == null or card == null or targets.size() != 1:
		return victims
	var area: Array[Vector2i] = []
	if card.card_id == CardIds.ENEMY_PHALANX_ECHO:
		var d := u.enemy_state.intent_plan.pending_declaration
		if d != null:
			area = d.warning_cells
	else:
		area = aimed(c.map_data, u.cell, targets[0].cell, card.card_id)
	for unit in c.units:
		if unit == u or not unit.is_deployed or not unit.is_alive():
			continue
		if unit.faction == u.faction and card.card_id != CardIds.ENEMY_PHALANX_HAMMER:
			continue
		for cell in unit.get_occupied_cells():
			if area.has(cell):
				victims.append(unit)
				break
	return victims


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var u := context.get("user") as BattleUnitState
	var c := context.get("controller") as BattleController
	var card := context.get("card") as CardData
	if not are_targets_valid(context, targets, false):
		return
	c.resolution_runner.begin_attack_scope()
	for unit in get_target_declaration(context, targets):
		var bonus := u.get_damage_bonus({"controller": c, "card": card, "target": unit, "resolved_damage_type": CardEnums.DamageType.STRENGTH})
		c.apply_damage(u, unit, base_damage + bonus, card.card_name, {"source_card": card, "attack": true})
	c.resolution_runner.end_attack_scope()
