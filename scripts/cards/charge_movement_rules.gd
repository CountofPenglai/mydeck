extends RefCounted
class_name ChargeMovementRules

# 共享冲锋几何：目标半径与路径步数分别受限；预览只读，不搬动真实单位。
static func get_legal_landings(context: Dictionary, target: BattleUnitState, target_radius: int) -> Array[Vector2i]:
	var controller := context.get("controller") as BattleController
	if controller != null and controller.planning_queries != null:
		return controller.planning_queries.landing_cells(&"charge", context, [target], target_radius,
			func() -> Array[Vector2i]: return _collect_legal_landings(context, target, target_radius))
	return _collect_legal_landings(context, target, target_radius)


static func _collect_legal_landings(context: Dictionary, target: BattleUnitState, target_radius: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var c := context.get("controller") as BattleController
	var u := context.get("user") as BattleUnitState
	var origin: Vector2i = context.get("targeting_origin", u.cell if u != null else BattleHexGrid.INVALID_CELL)
	if not _target_allowed(context, target) or c.map_data.get_distance(origin, target.cell) > target_radius:
		return result
	for occupied in target.get_occupied_cells():
		for cell in BattleHexGrid.neighbors(occupied):
			if result.has(cell) or not can_strike_from(context, target, cell):
				continue
			var path := BattleCardPathMovement.query_path(c, u, origin, cell, target_radius + 1)
			if path.is_empty() or path.size() - 1 > target_radius + 1:
				continue
			if cell != u.cell and not u.can_start_voluntary_movement():
				continue
			result.append(cell)
	return result


static func can_strike_from(context: Dictionary, target: BattleUnitState, origin: Vector2i) -> bool:
	if not _target_allowed(context, target):
		return false
	var c := context.get("controller") as BattleController
	var u := context.get("user") as BattleUnitState
	var slot := str(context.get("equipment_slot", ""))
	if not c.map_data.is_valid_cell(origin) or not c.targeting.is_unit_cell_clear(u, origin, false):
		return false
	var strike_context := context.merged({"target": target}, true)
	if not u.can_use_attack_mode(slot, strike_context):
		return false
	if BattleTargetProjection.distance(c, u, target, origin, strike_context) > BattleTargetProjection.attack_range(c, u, target.cell, slot, origin, target):
		return false
	return u.build_strike_profile_object(slot, strike_context).primary_range_type != EquipmentData.WeaponRangeType.RANGED \
		or BattleTargetProjection.has_sight(c, u, target, origin)


static func _target_allowed(context: Dictionary, target: BattleUnitState) -> bool:
	var c := context.get("controller") as BattleController
	var u := context.get("user") as BattleUnitState
	var card := context.get("card") as CardData
	return c != null and c.phase == BattleController.Phase.BATTLE and u != null and u.is_alive() and u.is_deployed \
		and target != null and target.is_alive() and target.is_deployed and target.faction != u.faction \
		and not c.is_unit_concealed(target) and target.can_be_targeted_by_other_card(u, card, context)


static func move_to_landing(context: Dictionary, landing: Vector2i, max_steps: int, label: String) -> Dictionary:
	var c := context.get("controller") as BattleController
	var u := context.get("user") as BattleUnitState
	if c == null or u == null:
		return {"reached": false, "steps": 0}
	return BattleCardPathMovement.move_to_committed_cell(c, u, landing, max_steps, label)
